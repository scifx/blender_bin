# Optional Debian 12 amd64 GUI / software-GL runtime

This directory contains the checksum-pinned Debian 12 package closure used for
an actual Blender GUI smoke test under Xvfb and Mesa llvmpipe, including the
X server, `xvfb-run`/`xauth`, XKB keymap tools/data, EGL/GLVND, and the Mesa DRI
software drivers (including llvmpipe). It is 73 `.deb` files, about 59 MB
compressed. `SHA256SUMS` covers every package file.

`./setup.sh --gui-smoke` verifies the package hashes and extracts them to the
ignored `.blender-gui-runtime/` directory with `dpkg-deb -x`; it does not run
`dpkg -i`, write to `/usr`, require root, or contact APT. Debian's Xvfb hardcodes
`/usr/bin/xkbcomp` and `/usr/share/X11/xkb`; simply unpacking the packages leaves
a non-root machine unable to start Xvfb. Setup copies Xvfb and patches only those
equal-length path strings in the generated copy, then points the copy at the
bundled compiler/data through `/tmp/xkb` and `/tmp/xkbfilesabcde`. It refuses an
unsafe non-directory at `/tmp/xkb`, locks that directory to the current user,
and the original package archives remain unchanged.

This is specifically a Debian 12 amd64 CPU/software-rendering test stack, not a
replacement for a host's physical GPU driver, desktop session, or GPU-specific
runtime. For a normal desktop GUI session, launch with `./run-blender.sh` under
the host's display server. See `requirements-apt.txt` for the optional system
package list when a machine administrator prefers APT-managed dependencies.
