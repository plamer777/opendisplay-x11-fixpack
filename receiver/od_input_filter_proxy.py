#!/usr/bin/env python3
"""OpenDisplay control-channel proxy that strips receiver->sender input frames.

OpenDisplay control protocol (PROTOCOL §3): one TCP connection, frames are
[4-byte big-endian length][JSON payload] in both directions. The receiver's
gtk sink reports the local pointer as touch/scroll input (§6.1) which pins
the sender's cursor (upstream issue peetzweg/opendisplay#284). This proxy
forwards everything verbatim except frames whose JSON "type" is an input
type in the receiver->sender direction.

Usage: od_input_filter_proxy.py [listen_port] [target_port]
  listens on 0.0.0.0:listen_port, forwards to 127.0.0.1:target_port.
"""

import json
import socket
import struct
import sys
import threading

INPUT_TYPES = {"touch", "scroll", "pencil", "proximity"}
CURSOR_UDP_EXTERNAL = 9001  # exposed cursor port (PROTOCOL §6.3 side channel)
CURSOR_UDP_INTERNAL = 9101  # receiver's real cursor port (listen 9100 + 1)
MAX_FRAME = (1 << 20) - 1  # §3 receiver-to-sender hard limit


def recv_exact(conn, n):
    buf = b""
    while len(buf) < n:
        chunk = conn.recv(n - len(buf))
        if not chunk:
            return None
        buf += chunk
    return buf


def pipe_verbatim(src, dst):
    """Copy bytes src -> dst until EOF."""
    try:
        while True:
            data = src.recv(65536)
            if not data:
                break
            dst.sendall(data)
    except OSError:
        pass
    finally:
        for c in (src, dst):
            try:
                c.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def pipe_stripping_input(src, dst, stats):
    """Copy frames src -> dst, dropping receiver input frames.

    Frames are length-prefixed, so partial frames are reassembled; anything
    unparseable as a framed JSON message is passed through unchanged to
    avoid corrupting the stream (fail-open only applies to framing itself,
    never to a frame that positively parses as input).
    """
    buf = b""
    try:
        while True:
            data = src.recv(65536)
            if not data:
                break
            buf += data
            while True:
                if len(buf) < 4:
                    break
                (length,) = struct.unpack(">I", buf[:4])
                if length == 0 or length > MAX_FRAME:
                    # Out of sync with the framing; nothing sensible to do but
                    # forward raw bytes verbatim for the rest of the connection.
                    dst.sendall(buf)
                    buf = b""
                    while True:
                        chunk = src.recv(65536)
                        if not chunk:
                            return
                        dst.sendall(chunk)
                if len(buf) < 4 + length:
                    break
                frame = buf[4 : 4 + length]
                buf = buf[4 + length :]
                drop = False
                try:
                    msg = json.loads(frame)
                    kind = msg.get("type")
                    drop = kind in INPUT_TYPES
                    if kind == "hello" and msg.get("cursorPort"):
                        # The sender dials cursor UDP at this port; point it at
                        # our external UDP forward instead of the receiver's
                        # internal listen-port+1.
                        msg["cursorPort"] = CURSOR_UDP_EXTERNAL
                        frame = json.dumps(msg).encode()
                except (ValueError, AttributeError):
                    pass
                if drop:
                    stats["dropped"] += 1
                else:
                    dst.sendall(struct.pack(">I", len(frame)) + frame)
    except OSError:
        pass
    finally:
        for c in (src, dst):
            try:
                c.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def handle(client, target_port, stats):
    try:
        upstream = socket.create_connection(("127.0.0.1", target_port), timeout=5)
    except OSError:
        client.close()
        return
    threading.Thread(
        target=pipe_verbatim, args=(client, upstream), daemon=True
    ).start()
    pipe_stripping_input(upstream, client, stats)
    upstream.close()
    client.close()


def udp_forward_cursor():
    """Forward cursor datagrams 0.0.0.0:9001 -> 127.0.0.1:9101 and replies back.

    The cursor side channel is one-way in practice (sender -> receiver), but
    anything the receiver sends back to the last sender address is relayed.
    """
    ext = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    ext.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    ext.bind(("0.0.0.0", CURSOR_UDP_EXTERNAL))
    up = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    up.settimeout(0.05)
    last_client = [None]

    def replies():
        while True:
            try:
                data, _ = up.recvfrom(8192)
            except OSError:
                continue
            if last_client[0]:
                try:
                    ext.sendto(data, last_client[0])
                except OSError:
                    pass

    threading.Thread(target=replies, daemon=True).start()
    print(f"od-input-filter: cursor UDP :{CURSOR_UDP_EXTERNAL} -> "
          f"127.0.0.1:{CURSOR_UDP_INTERNAL}", flush=True)
    while True:
        try:
            data, addr = ext.recvfrom(8192)
        except OSError:
            continue
        last_client[0] = addr
        up.sendto(data, ("127.0.0.1", CURSOR_UDP_INTERNAL))


def main():
    listen_port = int(sys.argv[1]) if len(sys.argv) > 1 else 9000
    target_port = int(sys.argv[2]) if len(sys.argv) > 2 else 9100
    stats = {"dropped": 0}

    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", listen_port))
    srv.listen(4)
    print(f"od-input-filter: listening on :{listen_port}, forwarding to "
          f"127.0.0.1:{target_port}, stripping {sorted(INPUT_TYPES)}", flush=True)

    def report():
        import time
        while True:
            time.sleep(30)
            print(f"od-input-filter: dropped {stats['dropped']} input frames",
                  flush=True)

    threading.Thread(target=report, daemon=True).start()
    threading.Thread(target=udp_forward_cursor, daemon=True).start()
    while True:
        client, addr = srv.accept()
        print(f"od-input-filter: connection from {addr[0]}", flush=True)
        threading.Thread(
            target=handle, args=(client, target_port, stats), daemon=True
        ).start()


if __name__ == "__main__":
    main()
