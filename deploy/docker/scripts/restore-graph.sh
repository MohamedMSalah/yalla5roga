#!/bin/sh
. "$(dirname -- "$0")/common.sh"

verify
case "$graph_volume" in
  ''|*[!a-zA-Z0-9_.-]*) printf 'Invalid graph volume name\n' >&2; exit 1 ;;
esac
if ! docker volume inspect "$graph_volume" >/dev/null 2>&1; then
  docker volume create --label "io.yalla5roga.release=$release" "$graph_volume"
fi
if docker run --rm --network none --read-only --cap-drop ALL --workdir /graphs \
  --mount "type=volume,source=$graph_volume,target=/graphs,readonly" \
  --mount "type=bind,source=$package/graph,target=/backup,readonly" \
  --entrypoint sha256sum "$VALHALLA_IMAGE" -c /backup/GRAPH-CONTENTS.sha256; then
  printf 'Graph volume already contains the verified release\n'
  exit 0
fi
docker run --rm --network none --read-only --cap-drop ALL \
  --mount "type=volume,source=$graph_volume,target=/graphs" \
  --mount "type=bind,source=$package/graph,target=/backup,readonly" \
  --entrypoint python3 "$VALHALLA_IMAGE" /backup/restore_release.py \
  /backup/egypt-phase53-verification.tar /backup/GRAPH-CONTENTS.sha256
