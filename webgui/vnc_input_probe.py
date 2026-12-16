#!/usr/bin/env python3
"""Exercise the browser-WebSocket -> RFB -> X11 keyboard path (F3).

Uses only Python's standard library. This is a smoke probe, not a general-purpose
VNC client: it negotiates RFB 3.8 with no authentication and requests Raw pixels.
"""
from __future__ import annotations

import base64
import hashlib
import os
import socket
import struct
import sys
import time
from urllib.parse import urlparse

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


class ProbeError(RuntimeError):
    pass


class WebSocketRFB:
    def __init__(self, url: str) -> None:
        parsed = urlparse(url)
        if parsed.scheme != "http" or not parsed.hostname:
            raise ProbeError("expected a local http://host:port URL")
        self.host = parsed.hostname
        self.port = parsed.port or 80
        self.path = parsed.path.rstrip("/") + "/websockify"
        self.rx = bytearray()
        self.sock = socket.create_connection((self.host, self.port), timeout=5)
        self.sock.settimeout(8)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        request = (
            f"GET {self.path} HTTP/1.1\r\nHost: {self.host}:{self.port}\r\n"
            "Origin: http://localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n"
            "Sec-WebSocket-Protocol: binary\r\n\r\n"
        )
        self.sock.sendall(request.encode("ascii"))
        header = bytearray()
        while b"\r\n\r\n" not in header:
            chunk = self.sock.recv(1)
            if not chunk:
                raise ProbeError("closed before WebSocket upgrade")
            header += chunk
            if len(header) > 16384:
                raise ProbeError("oversized WebSocket response headers")
        lines = bytes(header).split(b"\r\n\r\n", 1)[0].decode("latin1").split("\r\n")
        if not lines or " 101 " not in f" {lines[0]} ":
            raise ProbeError(f"expected WebSocket 101, got {lines[0] if lines else 'empty'}")
        fields = {line.partition(":")[0].lower(): line.partition(":")[2].strip() for line in lines[1:]}
        expected = base64.b64encode(hashlib.sha1((key + WS_GUID).encode()).digest()).decode()
        if fields.get("sec-websocket-accept") != expected:
            raise ProbeError("invalid Sec-WebSocket-Accept")

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass

    def _send_frame(self, opcode: int, payload: bytes) -> None:
        mask = os.urandom(4)
        length = len(payload)
        first = 0x80 | opcode
        if length < 126:
            head = bytes((first, 0x80 | length))
        elif length <= 65535:
            head = bytes((first, 0x80 | 126)) + struct.pack("!H", length)
        else:
            head = bytes((first, 0x80 | 127)) + struct.pack("!Q", length)
        masked = bytes(value ^ mask[i & 3] for i, value in enumerate(payload))
        self.sock.sendall(head + mask + masked)

    def send_rfb(self, payload: bytes) -> None:
        self._send_frame(2, payload)

    def _read_exact(self, n: int) -> bytes:
        chunks = bytearray()
        while len(chunks) < n:
            data = self.sock.recv(n - len(chunks))
            if not data:
                raise ProbeError("WebSocket closed during RFB exchange")
            chunks.extend(data)
        return bytes(chunks)

    def _read_frame(self) -> tuple[int, bytes]:
        first, second = self._read_exact(2)
        fin = bool(first & 0x80)
        opcode = first & 0x0F
        masked = bool(second & 0x80)
        length = second & 0x7F
        if length == 126:
            length = struct.unpack("!H", self._read_exact(2))[0]
        elif length == 127:
            length = struct.unpack("!Q", self._read_exact(8))[0]
        if length > 16 * 1024 * 1024:
            raise ProbeError("oversized WebSocket frame")
        mask = self._read_exact(4) if masked else b""
        payload = bytearray(self._read_exact(length))
        if masked:
            payload = bytearray(value ^ mask[i & 3] for i, value in enumerate(payload))
        if opcode == 9:
            self._send_frame(10, bytes(payload))
            return self._read_frame()
        if opcode == 8:
            raise ProbeError("server closed WebSocket")
        if not fin:
            parts = bytearray(payload)
            while True:
                next_first, next_second = self._read_exact(2)
                next_opcode = next_first & 0x0F
                next_len = next_second & 0x7F
                if next_len == 126:
                    next_len = struct.unpack("!H", self._read_exact(2))[0]
                elif next_len == 127:
                    next_len = struct.unpack("!Q", self._read_exact(8))[0]
                next_mask = self._read_exact(4) if next_second & 0x80 else b""
                part = bytearray(self._read_exact(next_len))
                if next_mask:
                    part = bytearray(v ^ next_mask[i & 3] for i, v in enumerate(part))
                parts.extend(part)
                if next_first & 0x80:
                    opcode = next_opcode or opcode
                    payload = parts
                    break
        return opcode, bytes(payload)

    def read_rfb(self, n: int) -> bytes:
        while len(self.rx) < n:
            opcode, payload = self._read_frame()
            if opcode not in (0, 2):
                continue
            self.rx.extend(payload)
        result = bytes(self.rx[:n])
        del self.rx[:n]
        return result

    def _skip_rfb_message(self, msg: int) -> None:
        if msg == 1:  # SetColourMapEntries
            header = self.read_rfb(5)
            count = struct.unpack("!H", header[3:5])[0]
            self.read_rfb(count * 6)
        elif msg == 2:  # Bell
            return
        elif msg == 3:  # ServerCutText
            header = self.read_rfb(7)
            length = struct.unpack("!I", header[3:7])[0]
            self.read_rfb(length)
        else:
            raise ProbeError(f"unexpected RFB server message type {msg}")

    def framebuffer(self, width: int, height: int, bytes_per_pixel: int) -> bytes:
        self.send_rfb(struct.pack("!BBHHHH", 3, 0, 0, 0, width, height))
        canvas = bytearray(width * height * bytes_per_pixel)
        while True:
            msg_type = self.read_rfb(1)[0]
            if msg_type in (1, 2, 3):
                self._skip_rfb_message(msg_type)
                continue
            if msg_type != 0:
                raise ProbeError(f"unexpected RFB update type {msg_type}")
            _, count = struct.unpack("!BH", self.read_rfb(3))
            for _ in range(count):
                x, y, w, h, encoding = struct.unpack("!HHHHi", self.read_rfb(12))
                if encoding != 0:
                    raise ProbeError(f"server ignored Raw-only request (encoding {encoding})")
                if x + w > width or y + h > height:
                    raise ProbeError("framebuffer rectangle outside advertised dimensions")
                row_size = w * bytes_per_pixel
                pixels = self.read_rfb(row_size * h)
                for row in range(h):
                    dst = ((y + row) * width + x) * bytes_per_pixel
                    src = row * row_size
                    canvas[dst:dst + row_size] = pixels[src:src + row_size]
            return bytes(canvas)


def connect_rfb(url: str) -> tuple[WebSocketRFB, int, int, int, str]:
    ws = WebSocketRFB(url)
    try:
        version = ws.read_rfb(12)
        if not version.startswith(b"RFB 003."):
            raise ProbeError(f"unexpected RFB version {version!r}")
        ws.send_rfb(version)
        count = ws.read_rfb(1)[0]
        if count == 0:
            size = struct.unpack("!I", ws.read_rfb(4))[0]
            raise ProbeError("RFB rejected connection: " + ws.read_rfb(size).decode("utf-8", "replace"))
        security = ws.read_rfb(count)
        if 1 not in security:
            raise ProbeError(f"server does not offer no-auth RFB: {list(security)}")
        ws.send_rfb(b"\x01")
        if struct.unpack("!I", ws.read_rfb(4))[0] != 0:
            raise ProbeError("RFB security negotiation failed")
        ws.send_rfb(b"\x01")
        init = ws.read_rfb(24)
        width, height = struct.unpack("!HH", init[:4])
        bpp = init[4]
        if not width or not height or bpp not in (8, 16, 32):
            raise ProbeError(f"unsupported framebuffer {width}x{height}, {bpp} bpp")
        name_len = struct.unpack("!I", init[20:24])[0]
        name = ws.read_rfb(name_len).decode("utf-8", "replace")
        ws.send_rfb(struct.pack("!BBH", 2, 0, 1) + struct.pack("!i", 0))
        return ws, width, height, bpp // 8, name
    except BaseException:
        ws.close()
        raise


def key(ws: WebSocketRFB, keysym: int) -> None:
    ws.send_rfb(struct.pack("!BBHI", 4, 1, 0, keysym))
    ws.send_rfb(struct.pack("!BBHI", 4, 0, 0, keysym))


def main() -> int:
    if len(sys.argv) != 2:
        raise ProbeError(f"usage: {sys.argv[0]} http://127.0.0.1:6080/")
    url = sys.argv[1]

    # start.sh dismisses first-run dialogs and focuses the viewport. Clear any
    # stale popup/search menu so repeated verification starts from a known state.
    ws, width, height, bpp, server = connect_rfb(url)
    key(ws, 0xFF1B)  # Escape
    time.sleep(0.3)
    ws.close()
    time.sleep(0.3)

    # Capture, then send F3 through RFB (not xdotool), and reconnect for a fresh frame.
    ws, width, height, bpp, server = connect_rfb(url)
    before = ws.framebuffer(width, height, bpp)
    key(ws, 0xFFC0)  # F3
    time.sleep(0.5)  # allow the WS proxy and XTest queue to flush both key edges
    ws.close()
    time.sleep(0.5)

    after_ws, aw, ah, abpp, _ = connect_rfb(url)
    try:
        if (aw, ah, abpp) != (width, height, bpp):
            raise ProbeError("framebuffer geometry changed during input test")
        after = after_ws.framebuffer(width, height, bpp)
        changed = sum(a != b for a, b in zip(before, after))
        if changed < 100:
            raise ProbeError(f"F3 did not visibly change the framebuffer ({changed} bytes changed)")
        key(after_ws, 0xFF1B)  # leave Blender at the normal viewport
        time.sleep(0.3)  # flush Escape through the WebSocket proxy before closing
        print(f"VNC_INPUT_OK {width}x{height} bpp={bpp * 8} server={server!r} changed={changed}")
        return 0
    finally:
        after_ws.close()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ProbeError, struct.error) as exc:
        print(f"VNC_INPUT_FAIL {exc}", file=sys.stderr)
        raise SystemExit(1)
