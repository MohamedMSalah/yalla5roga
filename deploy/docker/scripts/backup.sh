#!/usr/bin/env bash
set -euo pipefail
. "$(dirname -- "$0")/common.sh"
umask 077

operation=${1:-}
destination=${2:-}
if [[ -z "$destination" || "$destination" != /* || -e "$destination" ]]; then
  printf 'Provide a new absolute backup destination outside the deployment package\n' >&2
  exit 2
fi
parent=$(CDPATH= cd -- "$(dirname -- "$destination")" && pwd -P)
case "$parent/" in
  "$package/"*) printf 'Use an external backup directory\n' >&2; exit 2 ;;
esac
case "$operation" in
  graph)
    docker volume inspect "$graph_volume" >/dev/null
    docker run --rm --network none --read-only --cap-drop ALL --workdir /graphs \
      --mount "type=volume,source=$graph_volume,target=/graphs,readonly" \
      --mount "type=bind,source=$package/graph,target=/backup,readonly" \
      --entrypoint sha256sum "$VALHALLA_IMAGE" -c /backup/GRAPH-CONTENTS.sha256
    mkdir -- "$destination"
    docker run --rm --network none --read-only --cap-drop ALL \
      --mount "type=volume,source=$graph_volume,target=/graphs,readonly" \
      --entrypoint tar "$VALHALLA_IMAGE" -C /graphs -cf - \
      active.json releases/egypt-phase53-verification >"$destination/egypt-phase53-verification.tar"
    cp "$package/graph/GRAPH-CONTENTS.sha256" "$destination/"
    (cd "$destination" && sha256sum egypt-phase53-verification.tar GRAPH-CONTENTS.sha256 > SHA256SUMS)
    ;;
  database)
    : "${PGSERVICE:?Set a private, TLS-verified pg_service entry for the backup connection}"
    : "${EXPECTED_BACKUP_DATABASE:?Set the database name for this backup}"
    : "${AGE_RECIPIENT:?Set the public age encryption recipient}"
    [ "$(psql -X -Atqc 'SELECT current_database()')" = "$EXPECTED_BACKUP_DATABASE" ] || {
      printf 'Database does not match the approved backup target\n' >&2
      exit 1
    }
    mkdir -- "$destination"
    pg_dump --format=custom --no-owner --no-acl | age --encrypt -r "$AGE_RECIPIENT" -o "$destination/database.dump.age"
    (cd "$destination" && sha256sum database.dump.age > SHA256SUMS)
    ;;
  *) printf 'Usage: backup.sh graph|database /new/private/backup-directory\n' >&2; exit 2 ;;
esac
