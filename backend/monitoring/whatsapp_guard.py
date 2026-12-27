#!/usr/bin/python3 -I
"""Check WhatsApp verification delivery and validate a replacement before rollout."""
import getpass
import hashlib
import hmac
import http.client
import json
import os
from pathlib import Path
import re
import resource
import sys
import tempfile
import time
from urllib.parse import urlencode
import warnings

ENV = Path("/etc/yalla5roga/selfhosted/backend.env")
PINS = ENV.with_name("whatsapp-identity.json")
CANDIDATE = Path("/run/yalla-whatsapp-candidate")
STATE = Path("/var/lib/yalla-whatsapp/status.json")
UPSTREAM = Path("/etc/nginx/yalla-upstream.inc")
REQUIRED = {"whatsapp_business_management", "whatsapp_business_messaging"}
COUNTERS = {"contact_permission_denied", "contact_request_failed", "reply_failed",
            "reply_unconfigured", "invitation_failed"}
TOKEN = "WHATSAPP_ACCESS_TOKEN"


class Alarm(Exception):
    """Only static, safe status codes may be used here."""


def require(condition, code):
    if not condition:
        raise Alarm(code)


def settings():
    info = ENV.stat()
    require(not ENV.is_symlink() and (info.st_uid, info.st_gid, info.st_mode & 0o777) ==
            (0, 1000, 0o440), "unsafe_config")
    config = {}
    for line in ENV.read_text().splitlines():
        key, sep, value = line.partition("=")
        if sep and (key.startswith("WHATSAPP_") or key == "MONITORING_TOKEN"):
            require(key not in config, "duplicate_key")
            config[key] = value.strip().strip('"').strip("'")
    return config


def atomic(path, content):
    tmp = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    try:
        with tmp:
            tmp.write(content.encode())
            tmp.flush()
            os.fsync(tmp.fileno())
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def graph(version, edge, auth, params):
    # Direct TLS only. Never follow redirects, log request URLs or surface response bodies.
    conn = http.client.HTTPSConnection("graph.facebook.com", timeout=8)
    try:
        conn.request("GET", f"/{version}/{edge}?" + urlencode(params),
                     headers={"Authorization": "Bearer " + auth})
        response = conn.getresponse()
        body = json.loads(response.read(512000))
        if response.status != 200 or "error" in body:
            code = body.get("error", {}).get("code")
            if code in (10, 200):
                raise Alarm("meta_permission_denied")
            if code == 190:
                raise Alarm("meta_auth_rejected")
            raise Alarm("meta_request_failed")
        return body
    finally:
        conn.close()


def validate(config, token, pins):
    require(token, "token_missing")
    require(re.fullmatch(r"[a-zA-Z0-9._~-]{32,4096}", token), "token_format")
    version = config["WHATSAPP_GRAPH_API_VERSION"]
    secret = config["WHATSAPP_APP_SECRET"]
    phone = config["WHATSAPP_PHONE_NUMBER_ID"]
    account = config["WHATSAPP_BUSINESS_ACCOUNT_ID"]
    app, user = pins["app"], pins["user"]
    require(all(x.isdecimal() for x in (app, user, phone, account)) and secret
            and re.fullmatch(r"v[0-9]+\.0", version), "invalid_settings")
    data = graph(version, "debug_token", app + "|" + secret, {"input_token": token})["data"]
    require(data.get("is_valid") is True, "token_invalid")
    require(str(data.get("app_id")) == app and str(data.get("user_id")) == user
            and data.get("type") == "SYSTEM_USER", "wrong_identity")
    require(str(data.get("expires_at")) == "0", "token_not_permanent")
    require(str(data.get("data_access_expires_at", 0)) == "0", "data_access_expires")
    require(set(data.get("scopes", [])) - {"public_profile"} == REQUIRED, "unexpected_scopes")
    proof = hmac.new(secret.encode(), token.encode(), hashlib.sha256).hexdigest()
    numbers = graph(version, account + "/phone_numbers", token,
                    {"fields": "id", "appsecret_proof": proof})["data"]
    require(any(str(row.get("id")) == phone for row in numbers), "phone_not_in_account")


def backend(port, path, bearer):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        conn.request("GET", path, headers={"Authorization": "Bearer " + bearer})
        res = conn.getresponse()
        require(res.status == 200, "backend_probe_failed")
        return res.read(4_000_000).decode()
    finally:
        conn.close()


def runtime(config, previous, status):
    target = re.fullmatch(r"server 127\.0\.0\.1:(300[01]);", UPSTREAM.read_text().strip())
    require(target, "invalid_upstream")
    port = int(target[1])
    bearer = config["MONITORING_TOKEN"]
    require(bearer, "probe_auth_missing")
    flags = json.loads(backend(port, "/monitoring/whatsapp", bearer))["data"]
    for field, alarm in (("verificationConfigured", "verification_off"),
                         ("contactRequestsConfigured", "requests_off"),
                         ("verificationRepliesConfigured", "replies_off")):
        if flags.get(field) is not True:
            status["alarms"].append(alarm)
    metrics = backend(port, "/metrics", bearer)
    counts = dict.fromkeys(COUNTERS, 0)
    for event, value in re.findall(
            r'^yalla_whatsapp_events_total\{environment="production",event="([a-z_]+)"\} (\d+)$',
            metrics, re.M):
        if event in counts:
            counts[event] = int(value)
    # The backend only creates the WhatsApp family after its first event.
    uptime = re.search(r'^yalla_process_uptime_seconds\{environment="production"\} ([\d.]+)$',
                       metrics, re.M)
    require(uptime, "metrics_missing")
    started = time.time() - float(uptime[1])
    same = previous.get("slot") == port and abs(previous.get("started", 0) - started) < 5
    baseline = previous.get("counts", {}) if same else {}
    for event, count in counts.items():
        if count and count != baseline.get(event, 0):
            status["alarms"].append(event)
    status.update(slot=port, started=started, counts=counts)


def monitor(config):
    previous = json.loads(STATE.read_text()) if STATE.exists() else {}
    status = {"checked": int(time.time()), "alarms": [], "slot": previous.get("slot"),
              "counts": previous.get("counts", {}), "started": previous.get("started", 0),
              "meta_validated": False}
    for name, check in (("backend", lambda: runtime(config, previous, status)),
                        ("meta", lambda: validate(config, config.get(TOKEN), json.loads(PINS.read_text())))):
        try:
            check()
            if name == "meta":
                status["meta_validated"] = True
        except Alarm as exc:
            status["alarms"].append(str(exc))
        except Exception:
            status["alarms"].append(name + "_check_error")
    atomic(STATE, json.dumps(status) + "\n")
    if status["alarms"]:
        raise Alarm(",".join(status["alarms"]))
    print("<6>WhatsApp health OK")


def main():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    os.umask(0o077)
    config = settings()
    if sys.argv[1:] == ["stage"]:
        require(sys.stdin.isatty() and sys.stderr.isatty(), "private_tty_required")
        require(not CANDIDATE.exists(), "candidate_already_staged")
        warnings.simplefilter("error", getpass.GetPassWarning)
        token = getpass.getpass("New Meta system user token (hidden): ")
        validate(config, token, json.loads(PINS.read_text()))
        atomic(CANDIDATE, token)
        print("Validated and staged in private volatile storage. No live changes.")
    else:
        require(len(sys.argv) == 1, "invalid_arguments")
        monitor(config)


if __name__ == "__main__":
    try:
        main()
    except Alarm as alarm:
        print("<3>WhatsApp alert", alarm, file=sys.stderr)
        sys.exit(1)
    except Exception:
        print("<3>WhatsApp alert check_unavailable", file=sys.stderr)
        sys.exit(1)
