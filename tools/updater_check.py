#!/usr/bin/env python3
"""T252: Abnahme Auto-Updater (Stufe 1+2). Lokaler HTTP-Server + Attrappen, Godot kopflos, Vordergrund mit Timeout.
Aufruf: tools/updater_check.py [--master PFAD_ALTER_STAND]   (Exit 1 bei FAIL)
Gegenproben: falsche Pruefsumme (Spiel UND Starter), Hub zu neu/zu alt, alter Stand ohne Netzaufrufe."""
import hashlib, json, os, re, shutil, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1
def sha(b): return hashlib.sha256(b).hexdigest()

FILES = {}          # Pfad -> Bytes
LOG = []            # (Zeit, Pfad)
SLOW = set()        # Pfade, die langsam kommen (Abbruchprobe)
HANG = set()        # Pfade, die nie antworten (Zeitgrenze)
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        LOG.append((time.time(), self.path))
        if self.path in HANG:
            time.sleep(6); return
        b = FILES.get(self.path)
        if b is None:
            self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers()
        try:
            if self.path in SLOW:
                for i in range(0, len(b), 65536):
                    self.wfile.write(b[i:i+65536]); self.wfile.flush(); time.sleep(0.25)
            else:
                self.wfile.write(b)
        except Exception: pass
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); PORT = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{PORT}"

def godot(args, env=None, tree=ROOT, timeout=90):
    e = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", **(env or {}))
    p = subprocess.run(["godot", "--headless", "--path", tree, "--audio-driver", "Dummy"] + args, capture_output=True, text=True, timeout=timeout, env=e)
    out = p.stdout + p.stderr
    return {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}, out

def serve_release(build, files_by_plat, notes="Neue Wege", min_protocol=1, bad_sha=False):
    j = {"build": build, "version": "0.2.0", "notes": notes, "min_protocol": min_protocol, "files": {}}
    for plat, data in files_by_plat.items():
        name = f"/dl/{plat}.bin"; FILES[name] = data
        j["files"][plat] = {"url": BASE + name, "sha256": ("0" * 64) if bad_sha else sha(data), "size": len(data)}
    FILES["/latest.json"] = json.dumps(j).encode(); return j

tmp = tempfile.mkdtemp(prefix="pw252_")
godot(["--import"], timeout=120)

# --- 1. release.sh Trockenlauf und --no-gh ---------------------------------
exp = os.path.join(tmp, "export"); outd = os.path.join(tmp, "rel")
fake = {"linux/ProcWorld.x86_64": os.urandom(5000), "windows/ProcWorld.exe": os.urandom(7000), "mac/ProcWorld.zip": os.urandom(3000),
        "linux/start.sh": b"#!/bin/sh\n", "windows/ProcWorld-Start.bat": b"@echo off\r\n", "windows/ProcWorld-OpenGL.bat": b"@echo off\r\n"}   # T253: Starter gehoeren ins Paket
for k, v in fake.items():
    os.makedirs(os.path.dirname(os.path.join(exp, k)), exist_ok=True); open(os.path.join(exp, k), "wb").write(v)
proj = os.path.join(tmp, "project.godot"); shutil.copy(os.path.join(ROOT, "project.godot"), proj)
before = open(proj).read()
# Zahlen aus project.godot statt fest (vorher 2920/2921 eingetragen: seit dem Release-Commit b2921 stand die Pruefung mit 5 FAIL rot)
CUR = int(re.search(r"^config/build=(\d+)", before, re.M).group(1)); NEXT = CUR + 1
_v = re.search(r'^config/version="(\d+)\.(\d+)\.(\d+)"', before, re.M); NEXT_V = f"{_v.group(1)}.{_v.group(2)}.{int(_v.group(3)) + 1}"
renv = dict(os.environ, PW_PROJECT=proj, PW_EXPORT_DIR=exp)
r = subprocess.run([os.path.join(ROOT, "tools/release.sh"), "--dry-run", "--no-export", "--notes", "Probe", "--out", outd], env=renv, capture_output=True, text=True, timeout=60)
lj = json.load(open(os.path.join(outd, "latest.json")))
check("release.sh Trockenlauf rc=0, latest.json mit Build, Version, Notizen, min_protocol", r.returncode == 0 and lj["build"] == NEXT and lj["version"] == NEXT_V and lj["notes"] == "Probe" and lj["min_protocol"] == 1, f"rc={r.returncode} build={lj.get('build')} v={lj.get('version')}")
ok = set(lj["files"]) == {"windows", "linux", "mac"}
for p, f in lj["files"].items():
    path = os.path.join(outd, f["url"].rsplit("/", 1)[1])
    real = subprocess.run(["sha256sum", path], capture_output=True, text=True).stdout.split()[0]
    ok &= f["sha256"] == real and f["size"] == os.path.getsize(path) and f["url"].startswith("https://github.com/dclausen01/procworld/releases/download/b%d/" % NEXT)
check("drei Dateien, je SHA-256 gleich sha256sum, Groesse gleich, https-Adresse des eigenen Repos", ok, str({p: f["size"] for p, f in lj["files"].items()}))
check("Trockenlauf laesst project.godot unveraendert", open(proj).read() == before)
r = subprocess.run([os.path.join(ROOT, "tools/release.sh"), "--no-gh", "--no-export", "--out", outd, "--notes", "x"], env=renv, capture_output=True, text=True, timeout=60)
pg = open(proj).read()
check("ohne Trockenlauf: Version und Buildnummer in project.godot", f'config/version="{NEXT_V}"' in pg and f"config/build={NEXT}" in pg, f"rc={r.returncode}")

# --- 2. Hinweis, Knopf, Download -------------------------------------------
target = os.path.join(tmp, "game", "ProcWorld.exe"); os.makedirs(os.path.dirname(target))
open(target, "wb").write(b"alt")
payload = os.urandom(300_000)
genv = {"PW_UPDATE_URL": BASE + "/latest.json", "PW_UPDATE_TARGET": target, "PW_UPDATE_PLATFORM": "windows"}
NEWB = NEXT + 1   # T445: aus project.godot abgeleitet (fest 2925 stand seit Build 2925 in der Vergangenheit: "Aktuell" statt Hinweis)
serve_release(NEWB, {"windows": payload}, notes="Boote segeln jetzt")
LOG.clear(); res, out = godot(["--script", "res://tools/updater_check.gd", "--", "download"], genv)
check(f"Build {CUR} gegen latest.json {NEWB}: Hinweis mit Notizen", res.get("state") == "available" and f"{CUR} -> {NEWB}" in res.get("msg", "") and "Boote segeln jetzt" in res.get("update_text", ""), res.get("update_text"))
newf = target + ".new"
check("Knopf laedt ProcWorld.exe.new, Groesse = Angabe +-0, Zustand bereit", res.get("button_visible") == "true" and res.get("dl_state") == "ready" and os.path.getsize(newf) == len(payload), f"{os.path.getsize(newf) if os.path.exists(newf) else -1} / {len(payload)}")
check("Sidecar .new.sha256 passt, Programm selbst unberuehrt", open(newf + ".sha256").read().strip() == sha(payload) and open(target, "rb").read() == b"alt")
check("kein SCRIPT ERROR im Lauf", "SCRIPT ERROR" not in out and "Parse Error" not in out)
os.remove(newf); os.remove(newf + ".sha256")

# Abbruch
big = os.urandom(2_000_000); serve_release(NEWB, {"windows": big}); SLOW.add("/dl/windows.bin")
res, out = godot(["--script", "res://tools/updater_check.gd", "--", "cancel"], genv)
SLOW.clear()
check("Abbruch bricht ab: 0 Bytes Rest (.new und .sha256 weg)", res.get("cancel_visible") == "true" and not os.path.exists(newf) and not os.path.exists(newf + ".sha256") and res.get("dl_state") == "available", f"Fortschritt {res.get('progress_before_cancel')}, Zustand {res.get('dl_state')}")

# falsche Pruefsumme im Spiel
serve_release(NEWB, {"windows": payload}, bad_sha=True)
res, out = godot(["--script", "res://tools/updater_check.gd", "--", "download"], genv)
check("falsche SHA in latest.json: Spiel meldet Pruefsumme, kein Sidecar (wird nicht ersetzt)", res.get("dl_state") == "error" and "Pruefsumme" in res.get("dl_msg", "") and not os.path.exists(newf + ".sha256"), res.get("dl_msg"))
for p in (newf,):
    if os.path.exists(p): os.remove(p)

# aktuell / nicht neuer
serve_release(CUR, {"windows": payload})
res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "check"], genv)
check("gleicher Build: kein Hinweis (Zustand current)", res.get("state") == "current", res.get("msg"))

# fremde Adresse
j = json.loads(FILES["/latest.json"]); j["build"] = NEWB + 5; j["files"]["windows"]["url"] = "http://evil.example/x.exe"; FILES["/latest.json"] = json.dumps(j).encode()
res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "download"], genv)
check("Download-Adresse ausserhalb der Release-Adresse wird abgelehnt", res.get("dl_state") == "error" and not os.path.exists(newf), res.get("dl_msg"))

# --- 3. offline und Zeitgrenze ---------------------------------------------
t0 = time.time(); res, out = godot(["--script", "res://tools/updater_check.gd", "--", "check"], dict(genv, PW_UPDATE_URL="http://127.0.0.1:9/latest.json"))
check("Kein Netz: still (offline), 'keine Update-Pruefung moeglich', 0 ERROR/SCRIPT ERROR", res.get("state") == "offline" and "keine Update-Pruefung moeglich" in res.get("msg", "") and not re.search(r"^(ERROR|SCRIPT ERROR)", out, re.M), res.get("msg"))
check("Kein Netz: Aufruf blockiert nicht (check() <= 200 ms)", int(res.get("check_call_ms", "999")) <= 200, f"{res.get('check_call_ms')} ms")
HANG.add("/latest.json"); res, out = godot(["--script", "res://tools/updater_check.gd", "--", "check"], genv); HANG.clear()
w = int(res.get("wait_ms", "0"))
check("Server antwortet nie: nach 2 s (Zeitgrenze) offline, nicht nach 6 s", res.get("state") == "offline" and 1900 <= w <= 3500, f"{w} ms")

# --- 4. Starter -------------------------------------------------------------
def starter(new_content, sidecar):
    d = tempfile.mkdtemp(prefix="st_", dir=tmp)
    user = os.path.join(d, "user"); os.makedirs(user); open(os.path.join(user, "savegame.json"), "w").write('{"x":3.25}')
    def prog(n): return f"#!/bin/sh\necho BUILD {n}\n".encode()
    open(os.path.join(d, "ProcWorld.fake"), "wb").write(prog(2920)); os.chmod(os.path.join(d, "ProcWorld.fake"), 0o755)
    open(os.path.join(d, "ProcWorld.fake.bak"), "wb").write(b"altes-bak")
    open(os.path.join(d, "ProcWorld.fake.new"), "wb").write(new_content)
    open(os.path.join(d, "ProcWorld.fake.new.sha256"), "w").write(sidecar(new_content) + "\n")
    shutil.copy(os.path.join(ROOT, "tools/start/start.sh"), os.path.join(d, "start.sh"))
    h0 = sha(open(os.path.join(user, "savegame.json"), "rb").read())
    r = subprocess.run([os.path.join(d, "start.sh")], env=dict(os.environ, PW_BIN="ProcWorld.fake"), capture_output=True, text=True, timeout=20)
    return d, r.stdout + r.stderr, h0 == sha(open(os.path.join(user, "savegame.json"), "rb").read())
d, o, same = starter(b"#!/bin/sh\necho BUILD 2925\n", sha)
check("Ersetzen: nach start.sh ist die neue Datei aktiv (BUILD 2925), alte als .bak", "BUILD 2925" in o and b"BUILD 2920" in open(os.path.join(d, "ProcWorld.fake.bak"), "rb").read() and not os.path.exists(os.path.join(d, "ProcWorld.fake.new")), o.strip().replace("\n", " / "))
check("Spielstand im user-Ordner unveraendert (Hash gleich)", same)
d, o, same = starter(b"#!/bin/sh\necho BUILD 6666\n", lambda b: sha(b"anderes"))
check("falsche Pruefsumme im Starter: abgelehnt, BUILD 2920 laeuft, .new bleibt, .bak unveraendert, Meldung nennt Pruefsumme",
      "BUILD 2920" in o and "Pruefsumme" in o and os.path.exists(os.path.join(d, "ProcWorld.fake.new")) and open(os.path.join(d, "ProcWorld.fake.bak"), "rb").read() == b"altes-bak" and "BUILD 6666" not in o, o.strip().replace("\n", " / ")[:120])
d, o, _ = starter(b"#!/bin/sh\necho BUILD 7777\n", lambda b: "")
check("Sidecar leer: nicht ersetzt", "BUILD 2920" in o and "NICHT" in o)

# --- 5. min_protocol / Hub ---------------------------------------------------
hub = os.environ.get("PW_HUB_PY", "/root/Projekte/procworld-server/hub.py")
if not os.path.exists(hub): hub = "/root/pw-t234-srv/hub.py"
hp = 18795; hd = tempfile.mkdtemp(prefix="hub_", dir=tmp); os.makedirs(hd + "/data")
hubp = subprocess.Popen(["python3", hub], env=dict(os.environ, PW_BIND="127.0.0.1", PW_HUB_PORT=str(hp), PW_DATA=hd + "/data", WORLD_testwelt="test"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    time.sleep(1.0)
    res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "hub", str(hp)], {"PW_PROTOCOL": "1"})
    check("Hub-Protokoll 1, Spiel 1: Anmeldung klappt (Gegenprobe zur Abweisung)", res.get("joined") == "true", res.get("reason"))
    res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "hub", str(hp)], {"PW_PROTOCOL": "2"})
    check("Spiel Protokoll 2 gegen Hub 1: Meldung 'Spiel zu neu fuer diesen Hub', keine Anmeldung", res.get("joined") == "false" and "Spiel zu neu fuer diesen Hub" in res.get("hint", ""), res.get("hint"))
    res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "hub", str(hp)], {"PW_PROTOCOL": "0"})
    check("Spiel Protokoll 0 gegen Hub 1: Meldung 'Spiel zu alt', Hinweis auf Update", res.get("joined") == "false" and "Spiel zu alt" in res.get("hint", "") and "Update" in res.get("hint", ""), res.get("hint"))
finally:
    hubp.terminate()
serve_release(NEWB, {"windows": payload}, min_protocol=2)
res, _ = godot(["--script", "res://tools/updater_check.gd", "--", "check"], genv)
check("latest.json min_protocol 2 > Spiel 1: Hinweis nennt Hub ab Protokoll 2", "Hub ab Protokoll 2" in res.get("msg", ""), res.get("msg"))

# --- 6. Gegenprobe: alter Stand macht keine Netzaufrufe ----------------------
serve_release(NEWB, {"windows": payload}); LOG.clear()
godot(["--quit-after", "180"], dict(genv, PW_UPDATE_URL=BASE + "/latest.json"), timeout=120)
n_new = sum(1 for _, p in LOG if p == "/latest.json")
check("neuer Stand: Spiel fragt beim Start nach latest.json", n_new >= 1, f"{n_new} Aufruf(e)")
master = None
for a, b in zip(sys.argv, sys.argv[1:]):
    if a == "--master": master = b
if master is None:
    master = os.path.join(tmp, "master"); os.makedirs(master)
    # Stand VOR T252 (master hat den Updater inzwischen selbst): Elternteil des Commits, der scripts/updater.gd anlegte
    ref = subprocess.run(["git", "-C", ROOT, "log", "--format=%H", "--diff-filter=A", "--", "scripts/updater.gd"], capture_output=True, text=True).stdout.split()[-1] + "^"
    subprocess.run(f"git -C {ROOT} archive {ref} | tar -x -C {master}", shell=True, check=True)
godot(["--import"], tree=master, timeout=120)
LOG.clear()
godot(["--quit-after", "180"], dict(genv), tree=master, timeout=120)
check("alter Stand (vor T252): 0 Netzaufrufe, kein Updater im Quelltext", len(LOG) == 0 and not os.path.exists(os.path.join(master, "scripts/updater.gd")), f"{len(LOG)} Aufrufe")
LOG.clear(); godot(["--quit-after", "120"], dict(genv, PW_NO_UPDATE="1"), timeout=120)
check("PW_NO_UPDATE und Editor-Lauf ohne PW_UPDATE_URL: 0 Netzaufrufe", len(LOG) == 0)

shutil.rmtree(tmp, ignore_errors=True)
print("UPDATER-CHECK OK" if fails == 0 else f"UPDATER-CHECK ROT ({fails} FAIL)")
sys.exit(0 if fails == 0 else 1)
