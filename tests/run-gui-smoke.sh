#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GUI_RUNTIME_DIR="${BLENDER_GUI_RUNTIME_DIR:-$ROOT_DIR/.blender-gui-runtime}"

for tool in timeout; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "Missing required command: $tool" >&2
    exit 1
  }
done

LOCAL_XVFB=0
if [[ -x "$GUI_RUNTIME_DIR/usr/bin/xvfb-run" ]]; then
  LOCAL_XVFB=1
  export PATH="$GUI_RUNTIME_DIR/binxxx:$GUI_RUNTIME_DIR/usr/bin:$GUI_RUNTIME_DIR/usr/sbin:$PATH"
  export LD_LIBRARY_PATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu:$GUI_RUNTIME_DIR/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export LIBGL_DRIVERS_PATH="$GUI_RUNTIME_DIR/usr/lib/x86_64-linux-gnu/dri"
  export __EGL_VENDOR_LIBRARY_FILENAMES="$GUI_RUNTIME_DIR/usr/share/glvnd/egl_vendor.d/50_mesa.json"
  export GALLIUM_DRIVER=llvmpipe
  # The Debian Xvfb copy is patched at setup time to use the local xkbcomp/XKB
  # data through the private same-length /tmp paths prepared by setup.sh.
  cd "$GUI_RUNTIME_DIR"
elif [[ -z "${DISPLAY:-}" ]] && ! command -v xvfb-run >/dev/null 2>&1; then
  echo 'No DISPLAY and xvfb-run is unavailable. Run ./setup.sh --gui-smoke to extract the bundled Xvfb/Mesa runtime.' >&2
  exit 1
fi

# Exercise the software EGL path deliberately; no physical GPU is required.
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
export GALLIUM_DRIVER="${GALLIUM_DRIVER:-llvmpipe}"
export EGL_PLATFORM="${EGL_PLATFORM:-surfaceless}"
if (( ! LOCAL_XVFB )); then
  for driver_dir in /usr/lib/x86_64-linux-gnu/dri /usr/lib/dri; do
    if [[ -f "$driver_dir/swrast_dri.so" ]]; then
      export LIBGL_DRIVERS_PATH="${LIBGL_DRIVERS_PATH:-$driver_dir}"
      break
    fi
  done
  for vendor_json in /usr/share/glvnd/egl_vendor.d/50_mesa.json /usr/share/egl/egl_external_platform.d/50_mesa.json; do
    if [[ -f "$vendor_json" ]]; then
      export __EGL_VENDOR_LIBRARY_FILENAMES="${__EGL_VENDOR_LIBRARY_FILENAMES:-$vendor_json}"
      break
    fi
  done
fi

run_gui() {
  timeout 180 "$ROOT_DIR/run-blender.sh" --factory-startup -noaudio \
    --python "$ROOT_DIR/tests/gui_smoke.py"
}

if [[ -n "${DISPLAY:-}" ]]; then
  run_gui
elif (( LOCAL_XVFB )); then
  xvfb-run -a -s '-screen 0 1600x1000x24 -xkbdir ./usr/share/X11/xkb' \
    timeout 180 "$ROOT_DIR/run-blender.sh" --factory-startup -noaudio \
      --python "$ROOT_DIR/tests/gui_smoke.py"
else
  xvfb-run -a -s '-screen 0 1600x1000x24' \
    timeout 180 "$ROOT_DIR/run-blender.sh" --factory-startup -noaudio \
      --python "$ROOT_DIR/tests/gui_smoke.py"
fi

"$ROOT_DIR/run-blender.sh" --background --factory-startup \
  --python "$ROOT_DIR/tests/eevee_smoke.py"
