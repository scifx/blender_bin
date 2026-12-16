#!/usr/bin/env bash
# Acceptance check for the optional web GUI: X display -> x11vnc -> websockify -> noVNC.
# Exit status 0 only when every required check passes.
#
#   ./webgui/verify.sh
set -uo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GUI_RUNTIME_DIR="${BLENDER_GUI_RUNTIME_DIR:-$ROOT_DIR/.blender-gui-runtime}"
WEBGUI_RUNTIME_DIR="${BLENDER_WEBGUI_RUNTIME_DIR:-$ROOT_DIR/.blender-webgui-runtime}"
LOGDIR="${LOGDIR:-$WEBGUI_RUNTIME_DIR/logs}"
DISP="${DISPLAY_TARGET:-${DISPLAY:-:99}}"
VNC_PORT="${VNC_PORT:-5900}"
WEB_PORT="${WEB_PORT:-6080}"
mkdir -p "$LOGDIR"

export DISPLAY="$DISP"
EXTRA_LD_LIBRARY_PATH="${BLENDER_WEBGUI_EXTRA_LD_LIBRARY_PATH:-${LD_LIBRARY_PATH:-}}"
export LD_LIBRARY_PATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$GUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$WEBGUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$WEBGUI_RUNTIME_DIR/lib/x86_64-linux-gnu"
[[ -z "$EXTRA_LD_LIBRARY_PATH" ]] || export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$EXTRA_LD_LIBRARY_PATH"
export PATH="$GUI_RUNTIME_DIR/binxxx:$GUI_RUNTIME_DIR/usr/bin:$WEBGUI_RUNTIME_DIR/usr/bin:$PATH"

fails=0; warns=0
ok()   { printf 'PASS  %s\n' "$*"; }
bad()  { printf 'FAIL  %s\n' "$*"; fails=$((fails+1)); }
warn() { printf 'WARN  %s\n' "$*"; warns=$((warns+1)); }

echo "== chain: X $DISP -> x11vnc :$VNC_PORT -> websockify :$WEB_PORT -> noVNC"

geo="$(xdotool getdisplaygeometry 2>/dev/null || true)"
if [[ "$geo" =~ ^[0-9]+\ [0-9]+$ ]]; then ok "X display up ($geo)"; else bad "no X display on $DISP"; fi

wid="$(xdotool search --name 'Blender' 2>/dev/null | tail -1)"
if [[ -n "$wid" ]]; then
  ok "Blender window 0x$wid: $(xdotool getwindowname "$wid" 2>/dev/null)"
else
  bad "no Blender window on $DISP (see $LOGDIR/blender.log)"
fi

net="$(python3 - "$VNC_PORT" "$WEB_PORT" <<'PY'
import socket, sys, base64, os

vnc_port, web_port = int(sys.argv[1]), int(sys.argv[2])

def rfb():
    try:
        with socket.create_connection(("127.0.0.1", vnc_port), 5) as s:
            return s.recv(12).decode(errors="replace").strip()
    except Exception as exc:
        return f"ERR({exc})"

def http(path="/vnc.html"):
    try:
        with socket.create_connection(("127.0.0.1", web_port), 5) as s:
            s.sendall(f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n".encode())
            head = s.recv(200).decode(errors="replace")
        return head.split("\r\n")[0].split()[1]
    except Exception as exc:
        return f"ERR({exc})"

def ws():
    key = base64.b64encode(os.urandom(16)).decode()
    req = (f"GET /websockify HTTP/1.1\r\nHost: 127.0.0.1:{web_port}\r\n"
           "Upgrade: websocket\r\nConnection: Upgrade\r\n"
           f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n")
    try:
        with socket.create_connection(("127.0.0.1", web_port), 5) as s:
            s.settimeout(5)
            s.sendall(req.encode())
            buf = b""
            while b"\r\n\r\n" not in buf:
                chunk = s.recv(4096)
                if not chunk:
                    break
                buf += chunk
            head, _, rest = buf.partition(b"\r\n\r\n")
            status = head.split(b"\r\n")[0].split()[1].decode() if head else "?"
            try:
                rest += s.recv(4096)
            except Exception:
                pass
            return f"{status}|{'RFB' if b'RFB' in rest else 'noRFB'}"
    except Exception as exc:
        return f"ERR({exc})"

print(f"RFB={rfb()}")
print(f"HTTP={http()}")
print(f"WS={ws()}")
PY
)"

rfb="$(sed -n 's/^RFB=//p' <<<"$net")"
code="$(sed -n 's/^HTTP=//p' <<<"$net")"
wsr="$(sed -n 's/^WS=//p' <<<"$net")"

if [[ "$rfb" == RFB* ]]; then ok "VNC server speaks RFB ($rfb)"; else bad "no RFB banner on :$VNC_PORT ($rfb)"; fi
if [[ "$code" == 200 ]]; then ok "noVNC page served (HTTP 200 /vnc.html)"; else bad "noVNC page not served on :$WEB_PORT (HTTP $code)"; fi
if [[ "$wsr" == 101\|*RFB ]]; then ok "websocket upgrade 101 and RFB payload arrives"; else bad "websocket tunnel broken on :$WEB_PORT ($wsr)"; fi

input_result="$(python3 "$ROOT_DIR/webgui/vnc_input_probe.py" "http://127.0.0.1:$WEB_PORT/" 2>&1)"
if [[ $? -eq 0 ]]; then ok "$input_result"; else bad "$input_result"; fi

if command -v ffmpeg >/dev/null 2>&1 && [[ "$geo" =~ ^[0-9]+\ [0-9]+$ ]]; then
  shot="$LOGDIR/verify_shot.png"
  if timeout 60 ffmpeg -y -loglevel error -f x11grab -video_size "$geo" -i "$DISP" -frames:v 1 "$shot" 2>/dev/null; then
    size=$(stat -c%s "$shot")
    if (( size > 50000 )); then ok "X11 screenshot has real pixels ($size B, $shot)"; else warn "X11 screenshot looks blank ($size B)"; fi
  else
    warn "ffmpeg could not capture X11 screenshot; RFB input test already ran"
  fi
else
  warn 'ffmpeg unavailable; skipped optional X11 screenshot-size check'
fi

echo
echo "== result: $fails failure(s), $warns warning(s)"
(( fails == 0 )) || exit 1
echo "ACCEPTANCE: PASS  (open port $WEB_PORT in a browser to operate Blender)"
