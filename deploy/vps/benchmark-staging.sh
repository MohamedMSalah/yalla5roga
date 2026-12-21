#!/usr/bin/env bash
# Read-only workload for an already running, isolated staging deployment.
set -euo pipefail
umask 077
[[ ${1:-} == isolated-staging && $(uname -m) == aarch64 ]]
[[ $(docker info --format '{{.Architecture}}') =~ ^(arm64|aarch64)$ ]]
[[ $(nproc) == 2 ]] || { echo "Expected the two-core staging host" >&2; exit 1; }
cd "$(dirname "$0")"
dc() { docker compose -f ../compose.production.yaml --profile '*' "$@"; }
router=$(dc ps -q valhalla)
api=$(dc ps -q backend-blue backend-green)
[[ $api =~ ^[a-f0-9]{64}$ && $router =~ ^[a-f0-9]{64}$ ]]
for id in "$api" "$router"; do
  [[ $(docker inspect -f '{{.State.Health.Status}}' "$id") == healthy ]]
  [[ $(docker image inspect -f '{{.Architecture}}' "$(docker inspect -f '{{.Image}}' "$id")") == arm64 ]]
done
state() { docker inspect -f '{{.State.StartedAt}} {{.RestartCount}} {{.State.Health.Status}}' "$api" "$router"; }
initial=$(state)
[[ -z $(docker port "$router") ]]
[[ $(docker network inspect -f '{{.Internal}}' yalla5roga-routing-private) == true ]]
addr=$(docker inspect -f '{{(index .NetworkSettings.Networks "yalla5roga-routing-private").IPAddress}}' "$router")
out=$(mktemp -d /var/tmp/yalla-staging.XXXXXXXX)
echo "Evidence $out"
{
  date -u
  uname -m
  nproc
  free -h
  df -h / /var/lib/docker
  docker system df
  docker inspect -f '{{.Image}} {{.HostConfig.NanoCpus}} {{.HostConfig.Memory}} {{.RestartCount}}' "$api" "$router"
} > "$out/context"
docker exec "$router" sha256sum -c /opt/yalla/egypt.sha256 > "$out/checksums"
ticks=${TICKS:-180}
[[ $ticks =~ ^[1-9][0-9]{1,3}$ ]]
docker exec -i "$api" sh -s -- "$ticks" < sample.sh > "$out/api.txt" &
api_pid=$!
docker exec -i "$router" sh -s -- "$ticks" < sample.sh > "$out/router.txt" &
router_pid=$!
# A service that has passed readiness may already be warm.
python3 benchmark.py --label native-arm64 --ip "$addr" --suite all --samples "${SAMPLES:-10}" | tee "$out/requests.jsonl"
failed=0
docker exec -i "$api" node --input-type=module < check-concurrency.mjs > "$out/mixed.log" || failed=1
if ! kill -0 "$api_pid" 2>/dev/null || ! kill -0 "$router_pid" 2>/dev/null; then
  echo 'Sampling ended before load completed. Repeat with a larger TICKS value.' >&2
  failed=1
fi
wait "$api_pid"
wait "$router_pid"
python3 summarize.py "$out/api.txt" "$out/router.txt" | tee "$out/usage.jsonl"
docker inspect -f '{{.Image}} {{.RestartCount}} {{.State.Health.Status}}' "$api" "$router" >> "$out/context"
[[ $api == "$(dc ps -q backend-blue backend-green)" && $router == "$(dc ps -q valhalla)" ]]
[[ $(state) == "$initial" ]]
python3 - "$out/requests.jsonl" <<'PY'
import sys,json
rows = [json.loads(line) for line in open(sys.argv[1])]
if len(rows) != 44 or any(row.get("errors") for row in rows):
    sys.exit("Failures recorded. Investigate before promotion.")
PY
exit "$failed"
