#!/bin/sh
set -eu

package=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
release=$(cat "$package/VERSION")
case "$release" in
  ''|*[!a-zA-Z0-9_.-]*) printf 'Invalid release version\n' >&2; exit 1 ;;
esac
case "$(uname -m)" in
  x86_64) architecture=amd64 ;;
  aarch64|arm64) architecture=arm64 ;;
  *) printf 'Unsupported host architecture\n' >&2; exit 1 ;;
esac
architecture=${YALLA_ARCHITECTURE:-$architecture}
case "$architecture" in
  amd64|arm64) ;;
  *) printf 'Unsupported deployment architecture\n' >&2; exit 1 ;;
esac

BACKEND_IMAGE="yalla5roga/backend:$release-$architecture"
MIGRATION_IMAGE="yalla5roga/migration:$release-$architecture"
VALHALLA_IMAGE="yalla5roga/valhalla:$release-$architecture"
PROXY_IMAGE="yalla5roga/proxy:$release-$architecture"
PROMETHEUS_IMAGE="yalla5roga/prometheus-3.13.7:$release-$architecture"
GRAFANA_IMAGE="yalla5roga/grafana-13.4.0:$release-$architecture"
export BACKEND_IMAGE MIGRATION_IMAGE VALHALLA_IMAGE PROXY_IMAGE PROMETHEUS_IMAGE GRAFANA_IMAGE

config=${YALLA_CONFIG_FILE:-/etc/yalla5roga/config.env}
project=${YALLA_PROJECT_NAME:-yalla5roga}
graph_volume=${YALLA_GRAPH_VOLUME:-yalla5roga-egypt-phase53-verification}

compose() {
  docker compose --project-name "$project" --env-file "$config" -f "$package/compose.yaml" "$@"
}

verify() {
  (cd "$package" && sha256sum --strict -c SHA256SUMS)
}

ready() {
  for attempt in $(seq 1 24); do
    if compose exec -T backend node -e 'fetch("http://127.0.0.1:3000/health/ready",{signal:AbortSignal.timeout(4000)}).then(r=>{process.exitCode=r.ok?0:1},()=>{process.exitCode=1});'; then
      return 0
    fi
    sleep 5
  done
  compose ps
  printf 'Backend readiness timed out\n' >&2
  return 1
}
