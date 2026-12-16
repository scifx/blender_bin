# Instructions for AI agents: Blender environment

This repository ships a pinned Blender 5.3.1 Release Candidate Linux x86_64 archive in `part00`–`part11`, plus checksum-verified Debian 12 amd64 runtime `.deb` files under `vendor/debian12-amd64/`. The intended default is **headless Blender with CPU rendering**, with no APT network access, root, Conda, or extra Blender download required.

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

`./setup.sh` checks every split-archive checksum, verifies the combined archive hash, extracts Blender to ignored `.blender/`, checks runtime links, validates and extracts the bundled Debian packages to ignored `.blender-runtime/` when the host is missing libraries, then executes `tests/headless_smoke.py` with Blender. The `.deb` files are extracted locally, never installed into `/usr`.

## Required success checks

The setup is successful only when all of the following are true:

1. `./setup.sh` exits with status 0.
2. Output contains `BLENDER_SMOKE_OK 5.3.1 Release Candidate`.
3. Output contains `BLENDER_CYCLES_RENDER_OK` with a nonzero PNG byte count.
4. The Blender command exits normally (the log ends with `Blender quit`).

The small smoke test uses the factory scene and renders one 32×32 image with CPU Cycles. It writes to the system temporary directory and removes the image afterward.

## APT / GUI

The default setup intentionally does not access APT. For GUI work or Xvfb/Mesa software-display testing on Debian/Ubuntu, optionally run:

```bash
./setup.sh --install-apt
```

This requires a reachable APT source and sudo/root. GUI use also requires a display server and compatible host GPU/Mesa drivers; the vendored bundle is validated for headless startup and CPU Cycles, not GUI rendering. `./setup.sh --skip-deps` is an alias for the default no-APT path.

## Do not

- Do not use `blender`'s raw executable path unless you have separately arranged its loader path; use `./run-blender.sh`.
- Do not assume `pip install bpy` or a Conda package replaces the native runtime libraries. PyPI `bpy` is a Python module, not the standalone executable, and retains system-library requirements.
- Do not commit `.blender/`, `.blender-runtime/`, temporary renders, or reconstructed tarballs. They are generated and ignored.
- Do not silently replace the Debian `.deb` files. If changing them, update `vendor/debian12-amd64/SHA256SUMS`, verify hashes against Debian's Bookworm package pages, and rerun a clean setup plus the CPU Cycles smoke test.

## When updating Blender

Update the pinned directory/version and archive hash in `setup.sh` and `run-blender.sh`, the split and archive checksums, the dependency bundle if the new binary changes its ELF requirements, and these instructions. Then remove only generated `.blender/` and `.blender-runtime/` directories and validate from a clean state with `./setup.sh`.
