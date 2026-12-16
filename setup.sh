#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DIST_NAME='blender-5.3.1-candidate+v53.4b8eadc69428-linux.x86_64-release'
BLENDER_DIR="${BLENDER_DIR:-$ROOT_DIR/.blender}"
BLENDER_BIN="$BLENDER_DIR/$DIST_NAME/blender"
RUNTIME_DIR="${BLENDER_RUNTIME_DIR:-$ROOT_DIR/.blender-runtime}"
GUI_RUNTIME_DIR="${BLENDER_GUI_RUNTIME_DIR:-$ROOT_DIR/.blender-gui-runtime}"
INSTALL_DEPS=0
GUI_SMOKE=0
FORCE=0

usage() {
  cat <<'EOF'
Usage: ./setup.sh [--install-apt] [--gui-smoke] [--force]

Reconstructs the Blender archive, uses checksum-verified, vendored Debian 12
x86_64 runtime packages when needed, and runs background smoke tests. No APT,
root access, or additional download is needed for headless use. --gui-smoke also
extracts the bundled Xvfb/Mesa software-GL stack locally (no root/apt required).

Options:
  --install-apt  Also install requirements-apt.txt on Debian/Ubuntu (GUI stack).
  --gui-smoke    After setup, test a real GUI window under DISPLAY/Xvfb and EEVEE.
  --skip-deps    Alias for the default no-APT setup.
  --force        Re-extract Blender even when the existing executable is present.
  -h, --help     Show this help.

Overrides: BLENDER_DIR=/some/path, BLENDER_RUNTIME_DIR=/some/path,
           BLENDER_GUI_RUNTIME_DIR=/some/path
EOF
}

while (($#)); do
  case "$1" in
    --skip-deps) INSTALL_DEPS=0 ;;
    --install-apt) INSTALL_DEPS=1 ;;
    --gui-smoke) GUI_SMOKE=1 ;;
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

prepare_gui_runtime() {
  (( GUI_SMOKE )) || return 0
  if [[ "$(uname -m)" != x86_64 ]]; then
    echo 'The bundled Xvfb/Mesa runtime targets Debian 12 amd64 only.' >&2
    exit 1
  fi
  for tool in dpkg-deb python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "Missing required command for --gui-smoke: $tool" >&2
      exit 1
    fi
  done

  echo 'Verifying bundled Debian 12 Xvfb/Mesa software-rendering packages...'
  (
    cd "$ROOT_DIR/vendor/debian12-gui-amd64"
    sha256sum --check SHA256SUMS
  )
  if [[ ! -x "$GUI_RUNTIME_DIR/usr/bin/xvfb-run" || ! -x "$GUI_RUNTIME_DIR/usr/bin/xkbcomp" ]]; then
    echo "Extracting local GUI runtime into $GUI_RUNTIME_DIR (no APT/root required)..."
    mkdir -p "$GUI_RUNTIME_DIR"
    (
      cd "$ROOT_DIR/vendor/debian12-gui-amd64"
      for package in ./*.deb; do
        dpkg-deb -x "$package" "$GUI_RUNTIME_DIR"
      done
    )
  fi
  if [[ ! -x "$GUI_RUNTIME_DIR/usr/bin/Xvfb" ]]; then
    echo 'The extracted GUI bundle does not contain Xvfb.' >&2
    exit 1
  fi

  # Debian's Xvfb hardcodes /usr/bin/xkbcomp and /usr/share/X11/xkb.
  # Patch only those equal-length path strings in a private executable copy;
  # stable /tmp symlinks let Xvfb also work when called from another project cwd.
  mkdir -p "$GUI_RUNTIME_DIR/binxxx"
  if [[ -e /tmp/xkb && ( ! -d /tmp/xkb || -L /tmp/xkb ) ]]; then
    echo '/tmp/xkb exists but is not a private directory; refusing to use it.' >&2
    exit 1
  fi
  mkdir -p /tmp/xkb
  if [[ "$(stat -c '%u' /tmp/xkb)" != "$EUID" ]]; then
    echo '/tmp/xkb is not owned by the current user; refusing to use it.' >&2
    exit 1
  fi
  chmod 700 /tmp/xkb
  python3 - "$GUI_RUNTIME_DIR/usr/bin/Xvfb" "$GUI_RUNTIME_DIR/binxxx/Xvfb" <<'PY'
import pathlib
import sys
source, target = map(pathlib.Path, sys.argv[1:])
data = source.read_bytes()
for old, new in ((b"/usr/bin\0", b"/tmp/xkb\0"),
                 (b"/usr/share/X11/xkb\0", b"/tmp/xkbfilesabcde\0")):
    if len(old) != len(new) or data.count(old) != 1:
        raise SystemExit(f"Unexpected Xvfb binary path layout for {old!r}; refusing to patch")
    data = data.replace(old, new)
target.write_bytes(data)
target.chmod(0o755)
PY
  if [[ -e /tmp/xkbfilesabcde && ! -L /tmp/xkbfilesabcde ]]; then
    echo '/tmp/xkbfilesabcde exists and is not a symlink; cannot configure private XKB files.' >&2
    exit 1
  fi
  ln -sfn "$GUI_RUNTIME_DIR/usr/share/X11/xkb" /tmp/xkbfilesabcde
  ln -sfn "$GUI_RUNTIME_DIR/usr/bin/xkbcomp" /tmp/xkb/xkbcomp
}

install_system_deps
prepare_gui_runtime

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
BLENDER_BIN="$BLENDER_BIN" BLENDER_RUNTIME_DIR="$RUNTIME_DIR" \
  "$ROOT_DIR/run-blender.sh" --background --factory-startup \
  --python "$ROOT_DIR/tests/video_smoke.py"
if (( GUI_SMOKE )); then
  echo 'Running GUI window + Mesa llvmpipe EEVEE smoke tests...'
  BLENDER_BIN="$BLENDER_BIN" BLENDER_RUNTIME_DIR="$RUNTIME_DIR" \
    "$ROOT_DIR/tests/run-gui-smoke.sh"
fi
echo "Setup complete. Start Blender with: $ROOT_DIR/run-blender.sh"
