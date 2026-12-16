# Vendored Blender runtime libraries (Debian 12, amd64)

These are unmodified Debian Bookworm runtime `.deb` packages, stored here so a minimal/headless Blender setup does not depend on reaching an APT mirror or having root access. `setup.sh` verifies `SHA256SUMS` and extracts them under the ignored `.blender-runtime/` directory; nothing is installed into `/usr`.

The nine packages provide the missing X11/XKB/OpenGL loader SONAMEs and their GLVND dispatch dependencies. The package files are each verified against the SHA-256 shown by Debian's Bookworm package download pages (for example, `https://packages.debian.org/bookworm/amd64/libxrender1/download`).

Package versions:

- `libxrender1` 1:0.9.10-1.1
- `libxfixes3` 1:6.0.0-2
- `libxi6` 2:1.8-1+b1
- `libxkbcommon0` 1.5.0-1
- `libsm6` 2:1.2.3-1
- `libice6` 2:1.0.10-1
- `libgl1`, `libglvnd0`, `libglx0` 1.6.0-1

The bundle is for x86_64 Linux and is tested on Debian 12 / glibc 2.36. It provides the shared libraries needed to start Blender in background mode; an actual GUI session additionally needs a working display server and host Mesa/GPU drivers.
