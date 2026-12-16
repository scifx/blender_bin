# Optional Debian 12 amd64 GUI / software-GL runtime

This directory contains the checksum-pinned Debian 12 package closure used for
an actual Blender GUI smoke test under Xvfb and Mesa llvmpipe, including the
X server, `xvfb-run`/`xauth`, XKB keymap tools/data, EGL/GLVND, and the Mesa DRI
software drivers (including llvmpipe). It is 73 `.deb` files, about 59 MB
compressed. `SHA256SUMS` covers every package file.

`./setup.sh --gui-smoke` verifies the package hashes and extracts them to the
ignored `.blender-gui-runtime/` directory with `dpkg-deb -x`; it does not run
`dpkg -i`, write to `/usr`, require root, or contact APT. The Xvfb executable
is copied and patched at runtime to use private, same-length `/tmp/xkb` and
`/tmp/xkbfilesabcde` links for the bundled `xkbcomp` and XKB data. The setup
checks ownership of the executable link directory; the package archives
themselves remain unchanged.

This is specifically a Debian 12 amd64 CPU/software-rendering test stack, not a
replacement for a host's physical GPU driver, desktop session, or GPU-specific
runtime. For a normal desktop GUI session, launch with `./run-blender.sh` under
the host's display server. See `requirements-apt.txt` for the optional system
package list when a machine administrator prefers APT-managed dependencies.
