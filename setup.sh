#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DIST_NAME='blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release'
BLENDER_DIR="${BLENDER_DIR:-$ROOT_DIR/.blender}"
BLENDER_BIN="$BLENDER_DIR/$DIST_NAME/blender"
RUNTIME_DIR="${BLENDER_RUNTIME_DIR:-$ROOT_DIR/.blender-runtime}"
INSTALL_DEPS=0
FORCE=0

usage() {
  cat <<'EOF'
Usage: ./setup.sh [--install-apt] [--force]

Reconstructs the Blender archive, uses checksum-verified, vendored Debian 12
x86_64 runtime packages when needed, and runs a background smoke test. No APT,
root access, or additional download is needed for headless use.

Options:
  --install-apt  Also install requirements-apt.txt on Debian/Ubuntu (GUI stack).
  --skip-deps    Alias for the default no-APT setup.
  --force        Re-extract Blender even when the existing executable is present.
  -h, --help     Show this help.

Overrides: BLENDER_DIR=/some/path, BLENDER_RUNTIME_DIR=/some/path
EOF
}

while (($#)); do
  case "$1" in
    --skip-deps) INSTALL_DEPS=0 ;;
    --install-apt) INSTALL_DEPS=1 ;;
    --force) FORCE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

for tool in sha256sum tar ldd; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "Missing required command: $tool" >&2
    exit 1
  fi
done

cd "$ROOT_DIR"
echo 'Checking split archive checksums...'
sha256sum --check checksums.sha256

install_system_deps() {
  (( INSTALL_DEPS )) || return 0
  [[ -r /etc/os-release ]] || return 0
  # shellcheck disable=SC1091
  . /etc/os-release
  case "${ID:-} ${ID_LIKE:-}" in
    *debian*|*ubuntu*) ;;
    *)
      echo 'Automatic APT setup only supports Debian/Ubuntu; local runtime fallback remains available.'
      return 0
      ;;
  esac

  local missing=() package status
  while IFS= read -r package; do
    [[ -z "$package" || "$package" == \#* ]] && continue
    status="$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)"
    [[ "$status" == installed ]] || missing+=("$package")
  done < "$ROOT_DIR/requirements-apt.txt"

  if ((${#missing[@]} == 0)); then
    echo 'All declared Debian/Ubuntu runtime packages are already installed.'
    return 0
  fi
  if ! command -v apt-get >/dev/null 2>&1; then
    echo 'apt-get is unavailable; will use the vendored local runtime if required.'
    return 0
  fi

  local -a privilege=()
  if (( EUID != 0 )); then
    if ! command -v sudo >/dev/null 2>&1; then
      echo 'No sudo/root access; will use the vendored local runtime if required.'
      return 0
    fi
    privilege=(sudo -n)
  fi
  echo "Trying to install missing OS packages: ${missing[*]}"
  if ! "${privilege[@]}" apt-get update; then
    echo 'APT source is unreachable; continuing with verified local runtime packages.' >&2
    return 0
  fi
  if ! "${privilege[@]}" apt-get install -y --no-install-recommends "${missing[@]}"; then
    echo 'APT package installation failed; continuing with verified local runtime packages.' >&2
  fi
}

install_system_deps

if [[ ! -x "$BLENDER_BIN" || $FORCE -eq 1 ]]; then
  archive="$(mktemp "${TMPDIR:-/tmp}/blender-archive.XXXXXX.tar.xz")"
  trap 'rm -f -- "$archive"' EXIT
  echo 'Joining archive parts...'
  cat part{00..11} > "$archive"
  expected='7cca8092cb8beeabc8e02d185cadeaa3baefd20c4d0b1f697d174e958c9fb598'
  actual="$(sha256sum "$archive" | awk '{print $1}')"
  if [[ "$actual" != "$expected" ]]; then
    echo 'Reassembled archive checksum does not match the expected SHA-256.' >&2
    exit 1
  fi
  mkdir -p "$BLENDER_DIR"
  echo "Extracting Blender into $BLENDER_DIR ..."
  tar -xJf "$archive" -C "$BLENDER_DIR"
else
  echo "Found existing Blender: $BLENDER_BIN"
fi

if [[ ! -x "$BLENDER_BIN" ]]; then
  echo "Blender executable not found at $BLENDER_BIN" >&2
  exit 1
fi

missing_libs="$(ldd "$BLENDER_BIN" | awk '/not found/ {print $1}')"
if [[ -n "$missing_libs" ]]; then
  if [[ "$(uname -m)" != x86_64 ]]; then
    echo 'Vendored runtime packages target Debian 12 amd64; unsupported architecture.' >&2
    printf '  %s\n' $missing_libs >&2
    exit 1
  fi
  if ! command -v dpkg-deb >/dev/null 2>&1; then
    echo 'dpkg-deb is required to unpack the vendored runtime packages.' >&2
    printf '  %s\n' $missing_libs >&2
    exit 1
  fi
  echo 'Extracting checksum-verified Debian 12 runtime libraries locally (no root/apt required)...'
  (
    cd "$ROOT_DIR/vendor/debian12-amd64"
    sha256sum --check SHA256SUMS
    mkdir -p "$RUNTIME_DIR"
    for package in ./*.deb; do
      dpkg-deb -x "$package" "$RUNTIME_DIR"
    done
  )
fi

runtime_library_path="$RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$RUNTIME_DIR/lib/x86_64-linux-gnu"
if [[ -d "$RUNTIME_DIR/usr/lib/x86_64-linux-gnu" ]]; then
  export LD_LIBRARY_PATH="$runtime_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

missing_libs="$(ldd "$BLENDER_BIN" | awk '/not found/ {print $1}')"
if [[ -n "$missing_libs" ]]; then
  echo 'Blender still has unresolved shared libraries:' >&2
  printf '  %s\n' $missing_libs >&2
  echo 'The local bundle covers the Debian 12 amd64 headless runtime; GUI use also needs a display and Mesa/GPU stack.' >&2
  exit 1
fi

echo 'Running Blender background + CPU Cycles smoke test...'
BLENDER_BIN="$BLENDER_BIN" BLENDER_RUNTIME_DIR="$RUNTIME_DIR" \
  "$ROOT_DIR/run-blender.sh" --background --factory-startup \
  --python "$ROOT_DIR/tests/headless_smoke.py"
echo "Setup complete. Start Blender with: $ROOT_DIR/run-blender.sh"
