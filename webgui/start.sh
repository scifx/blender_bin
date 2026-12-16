#!/usr/bin/env bash
# Optional browser GUI: Xvfb -> Blender -> loopback VNC -> noVNC/websockify.
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GUI_RUNTIME_DIR="${BLENDER_GUI_RUNTIME_DIR:-$ROOT_DIR/.blender-gui-runtime}"
WEBGUI_RUNTIME_DIR="${BLENDER_WEBGUI_RUNTIME_DIR:-$ROOT_DIR/.blender-webgui-runtime}"
NOVNC_DIR="$WEBGUI_RUNTIME_DIR/novnc"
DISP="${DISPLAY_TARGET:-${DISPLAY:-:99}}"
GEOMETRY="${GEOMETRY:-1280x720}"
VNC_PORT="${VNC_PORT:-5900}"
WEB_PORT="${WEB_PORT:-6080}"
WEB_BIND="${WEB_BIND:-0.0.0.0}"
SCENE="${SCENE:-}"
LOGDIR="${LOGDIR:-$WEBGUI_RUNTIME_DIR/logs}"
PIDFILE="$WEBGUI_RUNTIME_DIR/pids"
mkdir -p "$LOGDIR"

fail() { echo "webgui: $*" >&2; exit 1; }
[[ "$DISP" =~ ^:[0-9]{1,3}$ ]] || fail 'DISPLAY_TARGET must look like :99'
[[ "$VNC_PORT" =~ ^[0-9]+$ && "$VNC_PORT" -ge 1 && "$VNC_PORT" -le 65535 ]] || fail 'VNC_PORT must be 1..65535'
[[ "$WEB_PORT" =~ ^[0-9]+$ && "$WEB_PORT" -ge 1 && "$WEB_PORT" -le 65535 ]] || fail 'WEB_PORT must be 1..65535'
[[ "$GEOMETRY" =~ ^[0-9]+x[0-9]+$ ]] || fail 'GEOMETRY must look like 1280x720'

command -v python3 >/dev/null 2>&1 || fail 'missing python3'
[[ -x "$WEBGUI_RUNTIME_DIR/usr/bin/xdotool" ]] || fail 'xdotool runtime missing; run ./webgui/setup.sh first'
[[ -x "$WEBGUI_RUNTIME_DIR/usr/bin/x11vnc" ]] || fail 'x11vnc runtime missing; run ./webgui/setup.sh first'
[[ -x "$GUI_RUNTIME_DIR/binxxx/Xvfb" ]] || fail 'GUI runtime missing; run ./setup.sh --gui-smoke first'
[[ -f "$NOVNC_DIR/vnc.html" ]] || fail 'noVNC missing; run ./webgui/setup.sh first'
[[ -x "$ROOT_DIR/run-blender.sh" ]] || fail 'run-blender.sh is missing or not executable'

process_starttime() {
  local pid="$1" stat_line remainder
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat_line="$(<"/proc/$pid/stat")"
  remainder="${stat_line##*) }"
  set -- $remainder
  printf '%s\n' "${20}"
}

if [[ -s "$PIDFILE" ]]; then
  active=0
  while read -r name pid starttime; do
    [[ "$pid" =~ ^[1-9][0-9]*$ && "$starttime" =~ ^[0-9]+$ ]] || continue
    current="$(process_starttime "$pid" 2>/dev/null || true)"
    [[ "$current" == "$starttime" ]] && active=1
  done < "$PIDFILE"
  (( active == 0 )) || fail "a webgui session is already recorded; stop it with ./webgui/stop.sh"
  rm -f -- "$PIDFILE"
fi

mkdir -p "$WEBGUI_RUNTIME_DIR"
chmod 700 "$WEBGUI_RUNTIME_DIR" "$LOGDIR"
export DISPLAY="$DISP"
EXTRA_LD_LIBRARY_PATH="${BLENDER_WEBGUI_EXTRA_LD_LIBRARY_PATH:-${LD_LIBRARY_PATH:-}}"
export LD_LIBRARY_PATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$GUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$WEBGUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$WEBGUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
[[ -z "$EXTRA_LD_LIBRARY_PATH" ]] || export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$EXTRA_LD_LIBRARY_PATH"
export PATH="$GUI_RUNTIME_DIR/binxxx:$GUI_RUNTIME_DIR/usr/bin:$WEBGUI_RUNTIME_DIR/usr/bin:$PATH"
export PYTHONPATH="$WEBGUI_RUNTIME_DIR/usr/lib/python3/dist-packages${PYTHONPATH:+:$PYTHONPATH}"
export LIBGL_DRIVERS_PATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu/dri"
export __EGL_VENDOR_LIBRARY_FILENAMES="$GUI_RUNTIME_DIR/usr/share/glvnd/egl_vendor.d/50_mesa.json"
export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$WEBGUI_RUNTIME_DIR/xdg-runtime}"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

started_pids=()
process_names=()
cleanup_started() {
  local i pid
  for ((i=${#started_pids[@]}-1; i>=0; i--)); do kill "${started_pids[i]}" 2>/dev/null || true; done
  for ((i=${#started_pids[@]}-1; i>=0; i--)); do
    pid="${started_pids[i]}"
    for _ in {1..30}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    kill -KILL "$pid" 2>/dev/null || true
  done
  rm -f -- "$PIDFILE"
}
fail_cleanup() { cleanup_started; }
trap fail_cleanup ERR
trap 'cleanup_started; exit 130' INT
trap 'cleanup_started; exit 143' TERM HUP

record_process() {
  local name="$1" pid="$2" starttime
  starttime="$(process_starttime "$pid")" || fail "$name exited before startup could be recorded"
  started_pids+=("$pid")
  process_names+=("$name")
  printf '%s %s %s\n' "$name" "$pid" "$starttime" >> "$PIDFILE"
  chmod 600 "$PIDFILE"
}

port_available() {
  python3 - "$1" "$2" <<'PY'
import socket, sys
host, port = sys.argv[1], int(sys.argv[2])
if host in ("0.0.0.0", "::"):
    host = "127.0.0.1" if host == "0.0.0.0" else "::1"
try:
    with socket.create_connection((host, port), timeout=.25):
        raise SystemExit(1)
except OSError:
    pass
PY
}
wait_for_port() {
  local port="$1" pid="$2" label="$3" log="$4"
  for _ in {1..100}; do
    if python3 - "$port" <<'PY' >/dev/null 2>&1
import socket, sys
with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=.2): pass
PY
    then return 0; fi
    kill -0 "$pid" 2>/dev/null || { tail -50 "$log" >&2; fail "$label exited during startup"; }
    sleep 0.1
  done
  tail -50 "$log" >&2
  fail "timed out waiting for $label on port $port"
}

port_available 127.0.0.1 "$VNC_PORT" || fail "VNC port $VNC_PORT is already in use"
port_available "$WEB_BIND" "$WEB_PORT" || fail "web port $WEB_PORT is already in use"

if xdotool getdisplaygeometry >/dev/null 2>&1; then
  echo "[1/4] display $DISP already up"
else
  echo "[1/4] Xvfb $DISP ($GEOMETRY, Mesa llvmpipe)"
  nohup "$GUI_RUNTIME_DIR/binxxx/Xvfb" "$DISP" -screen 0 "${GEOMETRY}x24" \
      -nolisten tcp -ac +extension GLX +render -noreset >"$LOGDIR/xvfb.log" 2>&1 &
  record_process xvfb "$!"
  for _ in {1..100}; do xdotool getdisplaygeometry >/dev/null 2>&1 && break; sleep 0.1; done
  xdotool getdisplaygeometry >/dev/null 2>&1 || { tail -50 "$LOGDIR/xvfb.log" >&2; fail "Xvfb failed to start on $DISP"; }
fi

if xdotool search --name 'Blender' >/dev/null 2>&1; then
  echo "[2/4] Blender window already present on $DISP"
else
  echo "[2/4] Blender GUI (OpenGL backend, llvmpipe)"
  blender_args=(--factory-startup --gpu-backend opengl --window-geometry 0 0 "${GEOMETRY%x*}" "${GEOMETRY#*x}")
  [[ -z "$SCENE" ]] || blender_args+=("$SCENE")
  nohup "$ROOT_DIR/run-blender.sh" "${blender_args[@]}" >"$LOGDIR/blender.log" 2>&1 &
  record_process blender "$!"
fi

if xdotool getdisplaygeometry >/dev/null 2>&1; then :; else fail "display $DISP is unavailable"; fi
sleep 0.5
if xdotool search --name 'Blender' >/dev/null 2>&1; then
  :
else
  for _ in {1..100}; do xdotool search --name 'Blender' >/dev/null 2>&1 && break; sleep 0.2; done
  xdotool search --name 'Blender' >/dev/null 2>&1 || { tail -50 "$LOGDIR/blender.log" >&2; fail 'Blender window did not appear'; }
fi
wid="$(xdotool search --name 'Blender' | tail -1)"
xdotool windowfocus --sync "$wid" || fail 'could not focus the Blender window for keyboard input'
# Clear Blender's first-run setup/splash so the remote keyboard begins in the
# 3D viewport. Without a window manager the X focus is explicit, not click-to-focus.
for _ in 1 2; do xdotool key --clearmodifiers Escape; sleep 0.2; done
xdotool windowfocus --sync "$wid" || fail 'could not restore Blender keyboard focus after startup dialogs'

echo "[3/4] x11vnc 127.0.0.1:$VNC_PORT (no password)"
nohup "$WEBGUI_RUNTIME_DIR/usr/bin/x11vnc" -display "$DISP" -forever -shared -nopw -localhost \
    -rfbport "$VNC_PORT" -desktop 'Blender web GUI' -quiet -noxrecord \
    >"$LOGDIR/x11vnc.log" 2>&1 &
record_process x11vnc "$!"
wait_for_port "$VNC_PORT" "${started_pids[-1]}" x11vnc "$LOGDIR/x11vnc.log"

echo "[4/4] websockify + noVNC on $WEB_BIND:$WEB_PORT"
nohup python3 -m websockify --web "$NOVNC_DIR" "$WEB_BIND:$WEB_PORT" "127.0.0.1:$VNC_PORT" \
    >"$LOGDIR/websockify.log" 2>&1 &
record_process websockify "$!"
wait_for_port "$WEB_PORT" "${started_pids[-1]}" websockify "$LOGDIR/websockify.log"

python3 - "$WEB_PORT" <<'PY'
import socket, sys
with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=3) as sock:
    sock.sendall(b"GET /vnc.html HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
    response=sock.recv(4096)
if b" 200 " not in response.split(b"\r\n",1)[0]:
    raise SystemExit("noVNC /vnc.html did not return HTTP 200")
PY

trap - ERR INT TERM HUP
printf '\nBlender browser GUI is ready.\n'
printf '  browser : http://%s:%s/ (open/expose port %s)\n' "$WEB_BIND" "$WEB_PORT" "$WEB_PORT"
printf '  VNC     : 127.0.0.1:%s (loopback only; proxied through websockify)\n' "$VNC_PORT"
printf '  logs    : %s\n' "$LOGDIR"
printf '  stop    : ./webgui/stop.sh\n'
printf 'Security: web port has no authentication; do not expose publicly.\n'
