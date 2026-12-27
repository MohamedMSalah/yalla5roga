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
import subprocess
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


def atomic(path, content, *, exclusive=False):
    tmp = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    try:
        with tmp:
            tmp.write(content.encode())
            tmp.flush()
            os.fsync(tmp.fileno())
        if exclusive:
            try:
                os.link(tmp.name, path)
            except FileExistsError:
                raise Alarm("candidate_already_staged") from None
        else:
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
        if response.status == 429 or 500 <= response.status < 600:
            raise Alarm("meta_temporary")
        body = json.loads(response.read(512000))
        if response.status != 200 or "error" in body:
            code = body.get("error", {}).get("code")
            if code in (1, 2, 4, 17, 32, 613) or body.get("error", {}).get("is_transient") is True:
                raise Alarm("meta_temporary")
            if code == 10 or (isinstance(code, int) and 200 <= code < 300):
                raise Alarm("meta_permission_denied")
            if code == 190:
                raise Alarm("meta_auth_rejected")
            if code == 100:
                raise Alarm("meta_invalid_request_or_asset")
            raise Alarm("meta_request_failed")
        return body
    except (OSError, http.client.HTTPException, ValueError):
        raise Alarm("meta_temporary") from None
    finally:
        conn.close()


def diagnose_rejection(config, token, pins, error):
    """Classify a failed staging attempt without ever overriding debug_token."""
    proof = hmac.new(config["WHATSAPP_APP_SECRET"].encode(), token.encode(), hashlib.sha256).hexdigest()
    try:
        identity = graph(config["WHATSAPP_GRAPH_API_VERSION"], "me", token,
                         {"fields": "id", "appsecret_proof": proof})
    except Alarm as exc:
        if str(exc) != "meta_auth_rejected":
            return "identity_inconclusive"
    except Exception:
        return "identity_inconclusive"
    else:
        if str(identity.get("id")) == pins["app_scoped_user"]:
            return "identity_matches_metadata_invalid"
        return "identity_mismatch"
    # Neither endpoint accepted the token. Never print any provider text.
    message = str(error.get("message", "")).lower()
    if "cannot parse" in message or "could not be decrypted" in message or "malformed" in message:
        return "both_rejected_unreadable"
    if "expired" in message:
        return "both_rejected_expired"
    if "revoked" in message or "invalidated" in message:
        return "both_rejected_invalidated"
    return "both_rejected"


def validate(config, token, pins, progress=None):
    require(token, "token_missing")
    require(re.fullmatch(r"[a-zA-Z0-9._~-]{32,4096}", token), "token_format")
    version = config["WHATSAPP_GRAPH_API_VERSION"]
    secret = config["WHATSAPP_APP_SECRET"]
    phone = config["WHATSAPP_PHONE_NUMBER_ID"]
    account = config["WHATSAPP_BUSINESS_ACCOUNT_ID"]
    # The Business Settings ID is canonical. Graph user_id is scoped to the app.
    app, user = pins["app"], pins.get("app_scoped_user", "")
    require(user and pins.get("user", "").isdecimal(), "missing_identity_mapping")
    require(account == pins.get("waba") and phone == pins.get("phone"), "wrong_asset_config")
    require(all(x.isdecimal() for x in (app, user, phone, account)) and secret
            and re.fullmatch(r"v[0-9]+\.0", version), "invalid_settings")
    if progress:
        progress("metadata")
    data = graph(version, "debug_token", app + "|" + secret, {"input_token": token})["data"]
    if data.get("is_valid") is not True:
        # Only emit known Meta categories. Error messages may contain the submitted token.
        error = data.get("error") or {}
        category = {
            458: "app_not_installed", 459: "account_checkpoint",
            460: "password_changed", 463: "token_expired", 464: "unconfirmed_user",
            467: "token_invalid_or_revoked", 492: "role_required",
        }.get(error.get("subcode", error.get("error_subcode")))
        if not category and error.get("code") == 190:
            category = "token_rejected_190"
        if progress and category == "token_rejected_190":
            progress("identity_cross_check")
            category = diagnose_rejection(config, token, pins, error)
        raise Alarm(category or "token_invalid")
    require(str(data.get("app_id")) == app, "wrong_app")
    require(str(data.get("user_id")) == user, "wrong_user")
    require(data.get("type") == "SYSTEM_USER", "wrong_token_type")
    expires = str(data.get("expires_at"))
    if expires.isdecimal() and int(expires):
        remaining = int(expires) - time.time()
        require(remaining > 0, "token_expired")
        require(remaining > 15 * 86400, "token_expiring_soon")
    require(expires == "0", "token_not_permanent")
    require(str(data.get("data_access_expires_at", 0)) == "0", "data_access_expires")
    require(set(data.get("scopes", [])) - {"public_profile"} == REQUIRED, "unexpected_scopes")
    if progress:
        progress("app_assignment")
    roles = graph(version, app + "/roles", app + "|" + secret, {})
    require(any(str(row.get("user")) == user and row.get("role") == "testers"
                for row in roles["data"]), "app_assignment_missing")
    if progress:
        progress("phone_membership")
    proof = hmac.new(secret.encode(), token.encode(), hashlib.sha256).hexdigest()
    numbers = graph(version, account + "/phone_numbers", token,
                    {"fields": "id", "appsecret_proof": proof})["data"]
    require(any(str(row.get("id")) == phone for row in numbers), "phone_not_in_account")
    if progress:
        progress("phone_access")
    result = graph(version, phone, token, {"fields": "id", "appsecret_proof": proof})
    require(str(result.get("id")) == phone, "phone_access_missing")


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
        if name == "meta" and previous.get("retry_after", 0) > time.time():
            status["retry_after"] = previous["retry_after"]
            status["failures"] = previous["failures"]
            status["alarms"].append("meta_retry_pending")
            continue
        try:
            check()
            if name == "meta":
                status["meta_validated"] = True
        except Alarm as exc:
            if str(exc) == "meta_temporary":
                failures = min(4, previous.get("failures", 0) + 1)
                status.update(failures=failures, retry_after=int(time.time()) + 300 * 2**failures)
            status["alarms"].append(str(exc))
        except Exception:
            status["alarms"].append(name + "_check_error")
    atomic(STATE, json.dumps(status) + "\n")
    if status["alarms"]:
        raise Alarm(",".join(status["alarms"]))
    print("<6>WhatsApp health OK")


def credential(operation, payload):
    # No shell, no plaintext path, no inherited debug settings, no subprocess diagnostics.
    command = ["/usr/bin/systemd-creds", "--name=yalla-whatsapp"]
    if operation == "encrypt":
        command.extend(["--with-key=host", "--not-after=+2h"])
    result = subprocess.run(command + [operation, "-", "-"], input=payload, capture_output=True,
                            timeout=10, env={"PATH": "/usr/bin:/bin"})
    require(result.returncode == 0 and result.stdout, "credential_storage_error")
    return result.stdout


def seal(token):
    require(re.fullmatch(r"[a-zA-Z0-9._~-]{32,4096}", token), "token_format")
    encrypted = credential("encrypt", token.encode())
    atomic(CANDIDATE, encrypted.decode("ascii"), exclusive=True)


def receive():
    require(not sys.stdin.isatty() and os.geteuid() == 0, "private_pipe_required")
    require(not CANDIDATE.exists(), "candidate_already_staged")
    raw = sys.stdin.buffer.read(4097)
    require(32 <= len(raw) <= 4096 and raw.isascii(), "token_format")
    seal(raw.decode("ascii"))
    atomic(CANDIDATE.with_suffix(".status"), json.dumps({
        "checked": int(time.time()), "step": "encrypted", "result": "awaiting_validation",
    }) + "\n")


def unseal():
    info = CANDIDATE.lstat()
    require(not CANDIDATE.is_symlink() and CANDIDATE.is_file() and info.st_uid == 0
            and info.st_mode & 0o777 == 0o600 and info.st_nlink == 1, "unsafe_candidate")
    return credential("decrypt", CANDIDATE.read_bytes()).decode("ascii")


def stage(config, *, encrypted=False):
    if not encrypted:
        require(sys.stdin.isatty() and sys.stderr.isatty(), "private_tty_required")
        require(not CANDIDATE.exists(), "candidate_already_staged")
    warnings.simplefilter("error", getpass.GetPassWarning)
    step = "decryption" if encrypted else "prompt"

    def record(current, result="pending"):
        nonlocal step
        step = current
        atomic(CANDIDATE.with_suffix(".status"), json.dumps({
            "checked": int(time.time()), "step": step, "result": result,
        }) + "\n")

    record(step)
    try:
        token = unseal() if encrypted else getpass.getpass("New Meta system user token (hidden): ").strip()
        record("input")
        validate(config, token, json.loads(PINS.read_text()), record)
        record("staging")
        if not encrypted:
            seal(token)
    except Alarm as exc:
        record(step, str(exc))
        raise
    except (EOFError, KeyboardInterrupt):
        record(step, "cancelled")
        raise Alarm("cancelled") from None
    except Exception:
        record(step, "check_unavailable")
        raise Alarm("check_unavailable") from None
    record("staging", "validated")
    print("Validated and staged in private volatile storage. No live changes.")


def main():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    os.umask(0o077)
    config = settings()
    if sys.argv[1:] == ["receive"]:
        receive()
    elif sys.argv[1:] == ["validate-pending"]:
        stage(config, encrypted=True)
    elif sys.argv[1:] == ["stage"]:
        stage(config)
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
