#!/usr/bin/env python3
"""T552: Mitspieler fuer tools/smoke_signal_check.gd: steht bei (x, z), zuendet nach 1 s ein Rauchzeichen bei (x+6, y, z) und schreibt jede empfangene
"smoke"-Nachricht ins Protokoll. Aufruf: smoke_signal_bot.py PORT PROTOKOLL X Y Z SERVER_REPO"""
import json
import sys
import time
from pathlib import Path

port, log = int(sys.argv[1]), Path(sys.argv[2])
x, y, z = (float(v) for v in sys.argv[3:6])
sys.path.insert(0, str(Path(sys.argv[6]) / "tools"))
from hub_test import C  # noqa: E402

c = C("127.0.0.1", port)
c.send(t="join", name="Ben", pid="bbbb2222", welt="testwelt", passwort="test", seg=[0, 0])
log.write_text(json.dumps({"welcome": bool(c.of("welcome", 8.0))}) + "\n")
t0, sent = time.time(), False
while time.time() - t0 < 240:
    c.send(t="pos", x=x, y=y, z=z, yaw=0.0, pitch=0.0, st="walk", lr=0.0, sh=False, sl=0, fs=False, seg=[0, 0])
    if not sent and time.time() - t0 > 1.0:
        c.send(t="smoke", seg=[0, 0], x=x + 6.0, y=y, z=z, s=100.0)
        sent = True
    for _, m in c.drain("smoke"):
        with log.open("a") as f:
            f.write(json.dumps(m) + "\n")
    time.sleep(0.1)
