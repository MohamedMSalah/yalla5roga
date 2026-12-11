#!/bin/sh
. "$(dirname -- "$0")/common.sh"

case "${1:-}" in
  status) ;;
  deploy)
    [ "${2:-}" = --execute-approved-migrations ] && [ -n "${NEON_RECOVERY_POINT:-}" ] || {
      printf 'Provide NEON_RECOVERY_POINT and --execute-approved-migrations\n' >&2
      exit 2
    }
    ;;
  *) printf 'Usage: migrate.sh status | migrate.sh deploy --execute-approved-migrations\n' >&2; exit 2 ;;
esac

verify
compose run --rm --no-deps --entrypoint node \
  -v "$package/scripts/check-migration.mjs:/opt/yalla/check-migration.mjs:ro" \
  migration /opt/yalla/check-migration.mjs
compose run --rm --no-deps migration migrate status && current=0 || current=$?
if [ "$1" = status ]; then
  exit "$current"
fi
compose run --rm --no-deps migration migrate deploy
compose run --rm --no-deps migration migrate status
