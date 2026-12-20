#!/usr/bin/env python3
"""T323: Mitspieler fuer tools/landmark_check.gd: baut auf der Insel (1, 0) einen Leuchtturm und reisst ihn 30 s spaeter ab.
Aufruf: landmark_bot.py PORT SERVER_REPO"""
import sys
import time
from pathlib import Path

port = int(sys.argv[1])
sys.path.insert(0, str(Path(sys.argv[2]) / "tools"))
from hub_test import C  # noqa: E402

c = C("127.0.0.1", port)
c.send(t="join", name="Ben", pid="bbbb2222", welt="testwelt", passwort="test", seg=[1, 0])
c.of("welcome", 8.0)
c.send(t="module", op="place", id="lighthouse", pos=[12.0, 5.0, -7.0], rot=0, rid=1, seg=[1, 0])
r = c.of("module", 5.0)
print("place", r, flush=True)
time.sleep(30.0)
if r and r.get("piece"):
    c.send(t="module", op="remove", uid=r["piece"]["uid"], rid=2, seg=[1, 0])
time.sleep(60.0)
