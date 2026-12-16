#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DIST_NAME='blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release'
BLENDER_BIN="${BLENDER_BIN:-$ROOT_DIR/.blender/$DIST_NAME/blender}"
RUNTIME_DIR="${BLENDER_RUNTIME_DIR:-$ROOT_DIR/.blender-runtime}"

if [[ ! -x "$BLENDER_BIN" ]]; then
  echo "Blender not found: $BLENDER_BIN" >&2
  echo 'Run ./setup.sh first.' >&2
  exit 127
fi

vendor_libs="$RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$RUNTIME_DIR/lib/x86_64-linux-gnu"
if [[ -d "$RUNTIME_DIR/usr/lib/x86_64-linux-gnu" ]]; then
  export LD_LIBRARY_PATH="$vendor_libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

exec "$BLENDER_BIN" "$@"
