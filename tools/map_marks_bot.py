#!/usr/bin/env python3
"""T367: Mitspieler fuer tools/map_marks_check.gd: steht bei (x, z), teilt eine Markierung bei (x+20, z) und schreibt jede empfangene "marks"-Nachricht ins Protokoll.
Aufruf: map_marks_bot.py PORT PROTOKOLL X Z [SERVER_REPO]"""
import json
import sys
import time
from pathlib import Path

port, log, x, z = int(sys.argv[1]), Path(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
sys.path.insert(0, str(Path(sys.argv[5]) / "tools"))
from hub_test import C  # noqa: E402

c = C("127.0.0.1", port)
c.send(t="join", name="Ben", pid="bbbb2222", welt="testwelt", passwort="test", seg=[0, 0])
w = c.of("welcome", 8.0)
log.write_text(json.dumps({"welcome": bool(w), "marks": (w or {}).get("marks")}) + "\n")
t0, sent = time.time(), False
while time.time() - t0 < 300:
    c.send(t="pos", x=x, y=20.0, z=z, yaw=0.0, pitch=0.0, st="walk", lr=0.0, sh=False, sl=0, fs=False, seg=[0, 0])
    if not sent and time.time() - t0 > 1.0:
        c.send(t="marks", list=[[0, 0, x + 20.0, z, 3, "Bens Stern"]])
        sent = True
    for _, m in c.drain("marks"):
        with log.open("a") as f:
            f.write(json.dumps(m) + "\n")
    time.sleep(0.1)
