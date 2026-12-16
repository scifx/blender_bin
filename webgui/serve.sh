#!/usr/bin/env bash
# Foreground supervisor for Arena previews; stops the exact session on exit.
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${BLENDER_WEBGUI_RUNTIME_DIR:-$ROOT_DIR/.blender-webgui-runtime}"
PIDFILE="$STATE_DIR/pids"

stop_session() {
  "$ROOT_DIR/webgui/stop.sh" || true
}
trap 'stop_session; exit 130' INT
trap 'stop_session; exit 143' TERM HUP

"$ROOT_DIR/webgui/start.sh"
echo 'Web GUI is running; stop this process to close the session.'

process_starttime() {
  local pid="$1" stat_line remainder
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat_line="$(<"/proc/$pid/stat")"
  remainder="${stat_line##*) }"
  set -- $remainder
  printf '%s\n' "${20}"
}

while [[ -s "$PIDFILE" ]]; do
  sleep 1
  while read -r name pid starttime; do
    [[ "$pid" =~ ^[1-9][0-9]*$ && "$starttime" =~ ^[0-9]+$ ]] || continue
    current="$(process_starttime "$pid" 2>/dev/null || true)"
    if [[ "$current" != "$starttime" ]]; then
      echo "webgui: $name process $pid exited; see $STATE_DIR/logs/" >&2
      stop_session
      exit 1
    fi
  done < "$PIDFILE"
done
echo 'Web GUI session was stopped.'
