# Instructions for AI agents: Blender environment

This repository ships a pinned Blender 5.3.1 Release Candidate Linux x86_64 archive in `part00`–`part11`, plus checksum-verified Debian 12 amd64 runtime `.deb` files under `vendor/debian12-amd64/` and an optional Xvfb/Mesa software-GL bundle under `vendor/debian12-gui-amd64/`. The intended default is **headless Blender with CPU rendering**, with no APT network access, root, Conda, or extra Blender download required; `./setup.sh --gui-smoke` also validates a real GUI window and EEVEE via the local GUI bundle.

## First-time setup

From the repository root run:

```bash
./setup.sh
```

Do not start the raw executable directly. Run Blender through the wrapper so the vendored shared-library directory is on `LD_LIBRARY_PATH`:

```bash
./run-blender.sh --background --factory-startup \
  --python-expr "import bpy; print(bpy.app.version_string)"
```

`./setup.sh` checks every split-archive checksum, verifies the combined archive hash, extracts Blender to ignored `.blender/`, checks runtime links, validates and extracts the bundled Debian packages to ignored `.blender-runtime/` when the host is missing libraries, then executes `tests/headless_smoke.py` and `tests/video_smoke.py` with Blender. The `.deb` files are extracted locally, never installed into `/usr`.

## Required success checks

The setup is successful only when all of the following are true:

1. `./setup.sh` exits with status 0.
2. Output contains `BLENDER_SMOKE_OK 5.3.1 Release Candidate`.
3. Output contains `BLENDER_CYCLES_RENDER_OK` with a nonzero PNG byte count.
4. Output contains `BLENDER_FFMPEG_SMOKE_OK` with a nonzero MP4 byte count.
5. The Blender commands exit normally (each log ends with `Blender quit`).

The CPU Cycles smoke test renders one 32×32 image. The video smoke test encodes a two-frame, 32×32 MPEG-4/H.264 animation using Blender's bundled FFmpeg support. Both use temporary output and remove it afterward. These headless tests do not validate a GUI or EEVEE. The opt-in GUI check `tests/run-gui-smoke.sh` validates Blender's non-background event loop under a real `DISPLAY` or Xvfb, then renders a small EEVEE image with Mesa llvmpipe. It does not validate a physical GPU.

## APT / GUI

The default setup intentionally does not access APT. For a real-window and software-GL EEVEE validation, run:

```bash
./setup.sh --gui-smoke
```

This verifies and extracts the checksum-pinned Debian 12 amd64 Xvfb/Mesa closure from `vendor/debian12-gui-amd64/` to ignored `.blender-gui-runtime/`; no APT, root, or download is needed. The GUI test uses the bundled Xvfb when `$DISPLAY` is unset. Debian Xvfb hardcodes system paths for `xkbcomp` and XKB data; setup patches a private executable copy to use the vendored compiler and keymap instead of requiring `/usr` access. See `vendor/debian12-gui-amd64/README.md` for details. `./setup.sh --install-apt` requires a reachable APT source plus sudo/root. `./setup.sh --skip-deps` is an alias for the default headless no-APT path.

Browser VNC is an **optional add-on**, not part of the default acceptance path. It reuses `.blender-gui-runtime/` and unpacks the checksum-pinned x11vnc/websockify/noVNC closure to `.blender-webgui-runtime/` without APT or root. Run `./webgui/setup.sh`, then `./webgui/serve.sh` for an Arena preview, and `./webgui/verify.sh`; the verifier's `VNC_INPUT_OK` proves F3 reaches Blender through WebSocket/RFB. VNC has no password and the web port has no authentication: only expose it through a private authenticated preview, never publicly. Stop with Ctrl+C on the supervisor or `./webgui/stop.sh`.

## Do not

- Do not use `blender`'s raw executable path unless you have separately arranged its loader path; use `./run-blender.sh`.
- Do not assume `pip install bpy` or a Conda package replaces the native runtime libraries. PyPI `bpy` is a Python module, not the standalone executable, and retains system-library requirements.
- Do not commit `.blender/`, `.blender-runtime/`, `.blender-gui-runtime/`, `.blender-webgui-runtime/`, temporary renders, or reconstructed tarballs. They are generated and ignored.
- Do not silently replace the Debian `.deb` files. If changing them, update the corresponding `SHA256SUMS`, verify package provenance, and rerun a clean `./setup.sh` plus `./setup.sh --gui-smoke`; if touching `webgui/` or `vendor/debian12-webgui-amd64/`, also run `./webgui/setup.sh`, start the optional session, and require `./webgui/verify.sh` to report `VNC_INPUT_OK`.

## When updating Blender

Update the pinned directory/version and archive hash in `setup.sh` and `run-blender.sh`, the split and archive checksums, the dependency bundle if the new binary changes its ELF requirements, and these instructions. Then remove only generated `.blender/`, `.blender-runtime/`, `.blender-gui-runtime/`, and `.blender-webgui-runtime/` directories and validate with `./setup.sh` plus `./setup.sh --gui-smoke` on Debian 12 amd64; if the browser add-on is affected, repeat its setup and VNC input test too.
