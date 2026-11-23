#!/usr/bin/env python3
"""T129 Pruefstand: TLS-Terminator wie der Tailscale-Funnel. tls_proxy.py listen_port ziel_port cert key"""
import socket, ssl, sys, threading

lp, tp, cert, key = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], sys.argv[4]
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, key)
srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("127.0.0.1", lp))
srv.listen(8)

def pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except Exception:
        pass
    for x in (a, b):
        try:
            x.shutdown(socket.SHUT_RDWR)
        except Exception:
            pass

while True:
    c, _ = srv.accept()
    try:
        tc = ctx.wrap_socket(c, server_side=True)
        up = socket.create_connection(("127.0.0.1", tp))
    except Exception:
        c.close()
        continue
    threading.Thread(target=pipe, args=(tc, up), daemon=True).start()
    threading.Thread(target=pipe, args=(up, tc), daemon=True).start()
