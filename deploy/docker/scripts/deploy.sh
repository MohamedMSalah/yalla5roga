#!/bin/sh
. "$(dirname -- "$0")/common.sh"

[ "${1:-}" = --start ] || { printf 'Usage: deploy.sh --start\n' >&2; exit 2; }
verify
compose config --quiet
compose up -d --no-build --pull never --wait --wait-timeout 180 valhalla backend
ready
compose up -d --no-deps --pull never --wait --wait-timeout 90 proxy
compose ps
