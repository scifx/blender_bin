# Optional Debian 12 amd64 packages for the browser GUI add-on

Thirty-four packages in two groups. Together they form a **closed** dependency set:
`ldd` over the add-on binaries resolves every soname inside this directory plus the
repository GUI runtime, leaving only glibc (`libc`, `libm`, `ld-linux`) to the host —
the same baseline the rest of the repository already requires.

## Group A — the VNC / automation tools (nothing in the repo provides these)

| Package | Why |
| --- | --- |
| `x11vnc`, `libvncserver1`, `libvncclient1` | export the X display over RFB |
| `liblzo2-2`, `libxdamage1` | `x11vnc` link-time dependencies |
| `xdotool`, `libxdo3`, `libxtst6` | inject real keyboard/mouse events for the acceptance check |
| `python3-websockify` | RFB to websocket bridge (pure Python; numpy is optional) |

## Group B — the tools' own runtime closure

Debian's `x11vnc` links TLS (for `-ssl`), SASL, JPEG, Avahi/mDNS discovery and libsystemd.
A minimal sandbox that only unpacks Group A fails with errors such as
`libavahi-client.so.3: cannot open shared object file`. These packages close that gap:

`libavahi-client3`, `libavahi-common3`, `libdbus-1-3`, `libssl3`, `libcrypto` (in `libssl3`),
`libgnutls30`, `libp11-kit0`, `libtasn1-6`, `libnettle8`, `libhogweed6`, `libgmp10`,
`libidn2-0`, `libunistring2`, `libgcrypt20`, `libgpg-error0`, `libsasl2-2`,
`libjpeg62-turbo`, `libsystemd0`, `libcap2`, `liblzma5`, `libzstd1`, `liblz4-1`,
`libmd0`, `libcrypt1`, `libffi8`, `zlib1g`

`SHA256SUMS` covers every `.deb`. `./webgui/setup.sh` verifies the hashes and extracts
them with `dpkg-deb -x` into the ignored `.blender-webgui-runtime/`; nothing is installed
into `/usr`, no root or APT access is required.

The host supplies Python 3 for websockify. Its protocol code uses the standard library;
NumPy is an optional masking accelerator and is intentionally not bundled. Running
without NumPy is functional (websockify emits a performance warning); the live WebSocket/RFB
input acceptance has been tested on that path. `webgui/setup.sh` explicitly imports the
vendored websockify module so a missing/incompatible host Python is reported during setup.

The X server, XKB compiler/data and the Mesa llvmpipe stack are intentionally **not**
duplicated here: they come from `./setup.sh --gui-smoke`. The add-on requires that
runtime and reuses its patched `Xvfb` copy in `.blender-gui-runtime/binxxx/`.
