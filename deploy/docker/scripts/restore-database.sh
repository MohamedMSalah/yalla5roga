#!/usr/bin/env bash
set -euo pipefail

[ "$#" -eq 2 ] && [ "$2" = --restore-disposable ] || {
  printf 'Usage: restore-database.sh BACKUP_DIRECTORY --restore-disposable\n' >&2
  exit 2
}
: "${PGSERVICE:?Set a private, TLS-verified pg_service entry for the disposable restore target}"
: "${AGE_IDENTITY_FILE:?Set the path to the private age identity}"
: "${EXPECTED_RESTORE_DATABASE:?Set the empty disposable database name}"
[[ "$EXPECTED_RESTORE_DATABASE" =~ ^yalla_test[a-z0-9_]*$ ]] || exit 2
test "$(psql -X -Atqc 'SELECT current_database()')" = "$EXPECTED_RESTORE_DATABASE"
test "$(psql -X -Atqc "SELECT count(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = 0
backup=$(CDPATH= cd -- "$1" && pwd -P)
(cd "$backup" && sha256sum --strict -c SHA256SUMS)
age --decrypt -i "$AGE_IDENTITY_FILE" "$backup/database.dump.age" | \
  pg_restore --exit-on-error --single-transaction --no-owner --no-acl --dbname="$EXPECTED_RESTORE_DATABASE"
