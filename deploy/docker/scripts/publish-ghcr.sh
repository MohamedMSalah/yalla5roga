#!/bin/sh
. "$(dirname -- "$0")/common.sh"

[ "$#" -eq 2 ] && [ "$2" = --publish-private ] || {
  printf 'Usage: publish-ghcr.sh OWNER --publish-private\n' >&2
  exit 2
}
case "$1" in
  ''|*[!a-z0-9-]*) printf 'Invalid GHCR owner\n' >&2; exit 2 ;;
esac
owner=$1
verify
for kind in backend migration; do
  for platform in amd64 arm64; do
    local_image="yalla5roga/$kind:$release-$platform"
    remote="ghcr.io/$owner/yalla5roga-$kind:$release-$platform"
    docker image inspect "$local_image" >/dev/null
    docker tag "$local_image" "$remote"
    docker push "$remote"
  done
  destination="ghcr.io/$owner/yalla5roga-$kind:$release"
  docker buildx imagetools create --tag "$destination" "$destination-amd64" "$destination-arm64"
done
