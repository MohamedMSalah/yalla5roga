#!/bin/sh
. "$(dirname -- "$0")/common.sh"

if [ "$#" -ne 3 ] || [ "$3" != --schema-compatible ]; then
  printf 'Usage: rollback.sh PREVIOUS_PACKAGE PREVIOUS_CONFIG --schema-compatible\n' >&2
  exit 2
fi
previous=$(CDPATH= cd -- "$1" && pwd)
export YALLA_CONFIG_FILE=$2
sh "$previous/scripts/load-images.sh"
exec sh "$previous/scripts/deploy.sh" --start
