#!/usr/bin/env python3
"""T146-Pruefstand: Mitspieler fuer world_vote_check. Antwortet auf jede Abstimmung mit Ja; stellt nach "go" selbst einen Antrag (Wetter Regen)."""
import json, socket, sys, time
host, port = sys.argv[1].rsplit(":", 1)
while True:   # die Welt entsteht erst, wenn der Godot-Client beitritt: bis dahin wiederholen
    s = socket.create_connection((host, int(port)), timeout=5)
    s.sendall((json.dumps({"t": "join", "name": "Bot", "welt": "testwelt", "passwort": "test", "protocol": 1, "pid": "bbbb0001"}) + "\n").encode())
    f = s.makefile("rb")
    first = json.loads(f.readline() or "{}")
    if first.get("t") == "welcome":
        break
    s.close(); time.sleep(1)
s.settimeout(None)
sent = False
t0 = time.time()
for line in f:
    m = json.loads(line)
    if m.get("t") == "world_vote":
        s.sendall((json.dumps({"t": "world_answer", "vid": m["vid"], "yes": True}) + "\n").encode())
        print("BOT stimmt Ja:", m["text"], flush=True)
    elif m.get("t") == "chat" and m.get("text") == "go" and not sent:
        sent = True
        s.sendall((json.dumps({"t": "world_request", "what": "weather", "kind": "rain"}) + "\n").encode())
    elif m.get("t") in ("world_result", "world_set"):
        print("BOT", m.get("t"), json.dumps(m), flush=True)
    if time.time() - t0 > 80:
        break
