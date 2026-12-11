#!/bin/sh
. "$(dirname -- "$0")/common.sh"

verify
ledger="$package/images/linux-$architecture.fingerprints"
format='{{.Os}}/{{.Architecture}} {{json .RootFS.Layers}} {{json .Config.Env}} {{json .Config.Entrypoint}} {{json .Config.Cmd}} {{.Config.User}} {{.Config.WorkingDir}}'
fingerprint() {
  details=$(docker image inspect "$1" --format "$format" 2>/dev/null) || return 1
  printf '%s\n' "$details" | sha256sum | cut -d ' ' -f 1
}
while read -r image expected; do
  installed=$(fingerprint "$image") || installed=
  if [ -n "$installed" ] && [ "$installed" != "$expected" ]; then
    printf 'Tag already points to a different image: %s\n' "$image" >&2
    exit 1
  fi
done < "$ledger"
docker image load --platform "linux/$architecture" --input "$package/images/linux-$architecture.tar"
while read -r image expected; do
  actual=$(fingerprint "$image")
  [ "$actual" = "$expected" ] || {
    printf 'Loaded image identity or architecture differs: %s\n' "$image" >&2
    exit 1
  }
done < "$ledger"
