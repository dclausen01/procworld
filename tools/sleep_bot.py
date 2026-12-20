#!/usr/bin/env python3
"""T368: Mitspieler fuer tools/sleep_check.gd. Schreibt die zuletzt empfangene Weltzeit (Spielstunden) in DATEI; liegt DATEI.vote da, beantragt er
einmal, die Weltzeit auf Tag 50, 22:00 zu stellen. Aufruf: sleep_bot.py PORT SERVER_REPO DATEI"""
import os
import sys
import time
from pathlib import Path

port, out = int(sys.argv[1]), Path(sys.argv[3])
sys.path.insert(0, str(Path(sys.argv[2]) / "tools"))
from hub_test import C  # noqa: E402

c = C("127.0.0.1", port)
c.send(t="join", name="Ben", pid="bbbb2222", welt="testwelt", passwort="test", seg=[0, 0])
w = c.of("welcome", 8.0)
last = w["time"] if w else None
asked = False
end = time.time() + 300
while time.time() < end:
    m = c.of("time", 0.4)
    if m:
        last = m
    v = c.of("world_vote", 0.01)
    if v:
        c.send(t="world_answer", vid=v["vid"], yes=True)   # der Antrag des Spielers (Nacht stellen) gilt erst mit Zustimmung
    if last:
        tmp = out.with_suffix(".tmp")
        tmp.write_text("%f" % (last["day"] * 24.0 + last["hour"]))
        os.replace(tmp, out)
    if not asked and Path(str(out) + ".vote").exists():
        asked = True
        c.send(t="world_request", what="time", day=50, hour=22.0)
