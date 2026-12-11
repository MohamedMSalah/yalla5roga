#!/bin/sh
. "$(dirname -- "$0")/common.sh"

[ "${1:-}" = --schema-compatible ] || {
  printf 'Usage: update.sh --schema-compatible\n' >&2
  exit 2
}
sh "$package/scripts/load-images.sh"
sh "$package/scripts/restore-graph.sh"
exec sh "$package/scripts/deploy.sh" --start
