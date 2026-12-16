#!/usr/bin/env bash
# Optional browser-GUI add-on: prepare x11vnc + xdotool + websockify + noVNC.
#
# Prerequisite: the repository's own GUI runtime, i.e. run once
#     ./setup.sh --gui-smoke
# which extracts the pinned Xvfb/Mesa bundle to .blender-gui-runtime/.
# This script only adds what that bundle does not contain.
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GUI_RUNTIME_DIR="${BLENDER_GUI_RUNTIME_DIR:-$ROOT_DIR/.blender-gui-runtime}"
WEBGUI_RUNTIME_DIR="${BLENDER_WEBGUI_RUNTIME_DIR:-$ROOT_DIR/.blender-webgui-runtime}"
VENDOR_DIR="$ROOT_DIR/vendor/debian12-webgui-amd64"
NOVNC_TARBALL="$ROOT_DIR/vendor/novnc/novnc-1.5.0.tar.gz"
NOVNC_DIR="$WEBGUI_RUNTIME_DIR/novnc"

for tool in sha256sum tar dpkg-deb python3; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing required command: $tool" >&2; exit 1; }
done

if [[ "$(uname -m)" != x86_64 ]]; then
  echo 'The bundled web-GUI packages target Debian 12 amd64 only.' >&2
  exit 1
fi

if [[ ! -x "$GUI_RUNTIME_DIR/binxxx/Xvfb" || ! -d "$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu/dri" ]]; then
  cat >&2 <<'EOF'
The repository GUI runtime is missing.

This add-on reuses the pinned Xvfb + Mesa bundle instead of shipping a second
one. Prepare it first:

    ./setup.sh --gui-smoke

then run ./webgui/setup.sh again.
EOF
  exit 1
fi

echo 'Verifying bundled x11vnc/xdotool/websockify packages...'
(
  cd "$VENDOR_DIR"
  sha256sum --check --quiet SHA256SUMS
)

if [[ ! -x "$WEBGUI_RUNTIME_DIR/usr/bin/x11vnc" || ! -x "$WEBGUI_RUNTIME_DIR/usr/bin/xdotool" ]]; then
  echo "Extracting local web-GUI runtime into $WEBGUI_RUNTIME_DIR (no APT/root required)..."
  mkdir -p "$WEBGUI_RUNTIME_DIR"
  (
    cd "$VENDOR_DIR"
    for package in ./*.deb; do
      dpkg-deb -x "$package" "$WEBGUI_RUNTIME_DIR"
    done
  )
fi

(
  cd "$(dirname "$NOVNC_TARBALL")"
  sha256sum --check --quiet SHA256SUMS
)
if [[ ! -f "$NOVNC_DIR/vnc.html" ]]; then
  echo 'Extracting the bundled noVNC client...'
  mkdir -p "$NOVNC_DIR"
  tar -xzf "$NOVNC_TARBALL" -C "$NOVNC_DIR" --strip-components=1
fi
[[ -s "$NOVNC_DIR/core/rfb.js" ]] || { echo 'noVNC extraction is incomplete (missing core/rfb.js).' >&2; exit 1; }

# The host provides Python 3; the vendored websockify module otherwise uses
# only the standard library. NumPy is an optional masking accelerator.
PYTHONPATH="$WEBGUI_RUNTIME_DIR/usr/lib/python3/dist-packages${PYTHONPATH:+:$PYTHONPATH}" \
  python3 -W ignore::UserWarning -c 'import websockify.websocketproxy' >/dev/null || {
    echo 'Cannot import the vendored websockify module with host python3.' >&2
    exit 1
  }

cat > "$NOVNC_DIR/index.html" <<'HTML'
<!DOCTYPE html><meta charset="utf-8"><title>Blender</title>
<meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=1&reconnect=1&resize=scale&path=websockify">
<a href="vnc.html?autoconnect=1&reconnect=1&resize=scale&path=websockify">open Blender</a>
HTML

# The patched Xvfb copy in binxxx/ resolves xkbcomp and XKB data through these
# stable /tmp paths; ./setup.sh --gui-smoke creates them. Re-create if absent.
if [[ ! -d /tmp/xkb ]]; then
  mkdir -p /tmp/xkb
  chmod 700 /tmp/xkb
fi
[[ -L /tmp/xkb/xkbcomp ]] || ln -sfn "$GUI_RUNTIME_DIR/usr/bin/xkbcomp" /tmp/xkb/xkbcomp
[[ -L /tmp/xkbfilesabcde ]] || ln -sfn "$GUI_RUNTIME_DIR/usr/share/X11/xkb" /tmp/xkbfilesabcde

echo 'Checking that the added binaries resolve against the local runtimes...'
LIBPATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$GUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
LIBPATH="$LIBPATH:$WEBGUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$WEBGUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
EXTRA_LIBPATH="${BLENDER_WEBGUI_EXTRA_LD_LIBRARY_PATH:-${LD_LIBRARY_PATH:-}}"
[[ -z "$EXTRA_LIBPATH" ]] || LIBPATH="$LIBPATH:$EXTRA_LIBPATH"
missing="$(LD_LIBRARY_PATH="$LIBPATH" ldd "$WEBGUI_RUNTIME_DIR/usr/bin/x11vnc" "$WEBGUI_RUNTIME_DIR/usr/bin/xdotool" |
           awk '/not found/ {print $1}' | sort -u)"
if [[ -n "$missing" ]]; then
  echo 'Unresolved shared libraries for the web-GUI binaries:' >&2
  printf '  %s\n' $missing >&2
  echo 'Install the matching Debian 12 package(s), or add them to vendor/debian12-webgui-amd64/.' >&2
  exit 1
fi

echo
echo 'Web-GUI runtime ready.'
echo "  runtime : $WEBGUI_RUNTIME_DIR"
echo "  Xvfb    : $GUI_RUNTIME_DIR/binxxx/Xvfb (patched copy from --gui-smoke)"
echo "  x11vnc  : $WEBGUI_RUNTIME_DIR/usr/bin/x11vnc"
echo "  xdotool : $WEBGUI_RUNTIME_DIR/usr/bin/xdotool"
echo "  noVNC   : $NOVNC_DIR"
echo
echo 'next: ./webgui/start.sh   then   ./webgui/verify.sh'
