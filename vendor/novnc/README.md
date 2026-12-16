# noVNC 1.5.0 (vendored, unmodified)

`novnc-1.5.0.tar.gz` is the upstream release archive from
`https://github.com/novnc/noVNC/archive/refs/tags/v1.5.0.tar.gz`, kept byte-for-byte
and pinned by `SHA256SUMS`. License: MPL-2.0 (see `LICENSE.txt` inside the archive).

`./webgui/setup.sh` verifies the hash and extracts it into the ignored
`.blender-webgui-runtime/novnc/`, then writes a small `index.html` that redirects
to `vnc.html?autoconnect=1&reconnect=1&resize=scale&path=websockify`.

noVNC is only the browser front-end; the RFB side is `x11vnc` from
`vendor/debian12-webgui-amd64/` and the websocket bridge is
`python3-websockify`.
