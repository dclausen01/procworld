#!/usr/bin/env python3
"""T146-Pruefstand: Mitspieler fuer world_vote_check. Aufruf: world_vote_bot.py host:port <A|B> <go-datei> <yes|no|silent>
Tritt erst bei, wenn die go-Datei existiert (der Godot-Client prueft vorher das Alleinspiel). Antwortet je nach Modus auf Abstimmungen;
der Godot-Client stellt die Modi per Chat um ("A=yes B=silent"). Chat "go" -> Bot A stellt selbst einen Antrag (Wetter Regen)."""
import json, os, socket, sys, time
host, port = sys.argv[1].rsplit(":", 1)
tag, gofile, mode = sys.argv[2], sys.argv[3], sys.argv[4]
while not os.path.exists(gofile):
    time.sleep(0.2)
while True:   # die Welt entsteht erst durch den Godot-Client: bis dahin wiederholen
    s = socket.create_connection((host, int(port)), timeout=5)
    s.sendall((json.dumps({"t": "join", "name": "Bot" + tag, "welt": "testwelt", "passwort": "test", "protocol": 1, "pid": "bbbb000" + tag.lower()}) + "\n").encode())
    f = s.makefile("rb")
    first = json.loads(f.readline() or "{}")
    if first.get("t") == "welcome":
        break
    s.close(); time.sleep(1)
s.settimeout(None)
t0 = time.time()
for line in f:
    m = json.loads(line)
    t = m.get("t")
    if t == "world_vote":
        if mode in ("yes", "no"):
            s.sendall((json.dumps({"t": "world_answer", "vid": m["vid"], "yes": mode == "yes"}) + "\n").encode())
        print("BOT", tag, mode, m["text"], flush=True)
    elif t == "chat":
        txt = str(m.get("text", ""))
        for tok in txt.split():
            if tok.startswith(tag + "="):
                mode = tok.split("=", 1)[1]
        if txt == "go" and tag == "A":
            s.sendall((json.dumps({"t": "world_request", "what": "weather", "kind": "rain"}) + "\n").encode())
    if time.time() - t0 > 900:
        break
