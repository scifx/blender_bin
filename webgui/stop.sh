#!/usr/bin/env bash
# Stop only the processes recorded by ./webgui/start.sh; never use broad pkill patterns.
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
WEBGUI_RUNTIME_DIR="${BLENDER_WEBGUI_RUNTIME_DIR:-$ROOT_DIR/.blender-webgui-runtime}"
PIDFILE="$WEBGUI_RUNTIME_DIR/pids"

if [[ ! -s "$PIDFILE" ]]; then
  echo 'No recorded web-GUI session.'
  exit 0
fi

process_starttime() {
  local pid="$1" stat_line remainder
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat_line="$(<"/proc/$pid/stat")"
  remainder="${stat_line##*) }"
  set -- $remainder
  printf '%s\n' "${20}"
}

names=() pids=() starts=()
while read -r name pid starttime; do
  [[ "$name" =~ ^(xvfb|blender|x11vnc|websockify)$ && "$pid" =~ ^[1-9][0-9]*$ && "$starttime" =~ ^[0-9]+$ ]] || {
    echo "Invalid process identity in $PIDFILE; refusing to signal it." >&2
    exit 1
  }
  names+=("$name") pids+=("$pid") starts+=("$starttime")
done < "$PIDFILE"

same_process() {
  local i="$1" current
  current="$(process_starttime "${pids[i]}" 2>/dev/null || true)"
  [[ -n "$current" && "$current" == "${starts[i]}" ]]
}

# Stop in reverse startup order. Check Linux /proc start time before each signal
# so a recycled PID can never terminate an unrelated process.
for ((i=${#pids[@]}-1; i>=0; i--)); do
  if same_process "$i"; then
    kill "${pids[i]}" 2>/dev/null && echo "stopping ${names[i]} (${pids[i]})" || true
  fi
done
for _ in {1..50}; do
  alive=0
  for ((i=0; i<${#pids[@]}; i++)); do same_process "$i" && alive=1 || true; done
  (( alive == 0 )) && break
  sleep 0.1
done
for ((i=0; i<${#pids[@]}; i++)); do
  if same_process "$i"; then
    kill -KILL "${pids[i]}" 2>/dev/null && echo "killed ${names[i]} (${pids[i]})" || true
  fi
done
rm -f -- "$PIDFILE"
echo 'Web GUI session stopped.'
echo "Logs remain in $WEBGUI_RUNTIME_DIR/logs/"
