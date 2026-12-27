#!/usr/bin/env python3
"""T512: Vermittler zwischen Spiel und echtem Hub (nur 127.0.0.1). Aufruf: rejoin_proxy.py PORT HUBPORT ORDNER
Datei ORDNER/hold  -> Leitung zum Spiel kappen, die zum Hub offen halten, solange die Datei da ist (WLAN-Aussetzer: der Hub haelt den Spieler noch).
Datei ORDNER/badpw -> Leitung ganz kappen und in jedem neuen Beitritt ein falsches Passwort einsetzen.
ORDNER/joins: je Beitritt eine Zeile (Sekunden)."""
import json, os, socket, sys, threading, time

port, hub, d = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
T0 = time.time()
flag = lambda n: os.path.exists(os.path.join(d, n))


def down(src, dst):
    try:
        while True:
            b = src.recv(65536)
            if not b:
                break
            try:
                dst.sendall(b)
            except OSError:
                pass            # das Spiel ist weg, der Hub merkt nichts
    except OSError:
        pass
    try:
        dst.close()
    except OSError:
        pass


def serve(c):
    f = c.makefile("rb")
    line = f.readline()
    with open(os.path.join(d, "joins"), "a") as j:
        j.write("%.2f\n" % (time.time() - T0))
    if flag("badpw"):
        m = json.loads(line)
        m["passwort"] = "falsch"
        line = (json.dumps(m) + "\n").encode()
    h = socket.create_connection(("127.0.0.1", hub))
    h.sendall(line)
    threading.Thread(target=down, args=(h, c), daemon=True).start()
    first = not flag("hold") and not flag("badpw")   # Verbindungen, die waehrend der Stoerung entstehen, laufen normal bis zur Antwort

    def watch():
        while first:
            if flag("badpw") or flag("hold"):
                try:
                    c.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass
                while flag("hold"):
                    time.sleep(0.05)
                h.close()
                return
            time.sleep(0.05)
    threading.Thread(target=watch, daemon=True).start()
    try:
        while True:
            line = f.readline()
            if not line:
                break
            h.sendall(line)
    except OSError:
        pass
    while flag("hold") and first:
        time.sleep(0.05)
    try:
        h.shutdown(socket.SHUT_RDWR)
    except OSError:
        pass


s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port))
s.listen(16)
while True:
    c, _ = s.accept()
    threading.Thread(target=serve, args=(c,), daemon=True).start()
