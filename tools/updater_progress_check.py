#!/usr/bin/env python3
"""T445: Abnahme Mac-Updater (Fortschritt ohne Content-Length, Download nach user://updates/, ehrlicher Abbruch, SHA-256).
Lokaler HTTP-Server (127.0.0.1) und PW_UPDATE_URL; jedes Szenario ist ein eigener Godot-Lauf mit eigenem user:// (XDG_DATA_HOME).
Aufruf: tools/updater_progress_check.py [--tree PFAD]   (--tree = anderer Stand, z. B. Vorstand fuer die Gegenprobe; Exit 1 bei FAIL)
Die Bildmessung (Zeile im F1-Menue) laeuft unter xvfb mit Render-Sperre, der Rest kopflos."""
import fcntl, hashlib, json, os, re, shutil, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TREE = sys.argv[sys.argv.index("--tree") + 1] if "--tree" in sys.argv else ROOT
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1
def sha(b): return hashlib.sha256(b).hexdigest()

MODE = {"m": "chunked"}   # chunked | close | stall5 | silent
DATA = {"b": b""}
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path == "/latest.json":
            b = LATEST["j"]; self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
        if self.path != "/pkg.bin":
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        m, b = MODE["m"], DATA["b"]
        try:
            self.send_response(200)
            if m == "close":   # Ende durch Schliessen der Verbindung, keine Laenge
                self.send_header("Connection", "close"); self.end_headers(); self.close_connection = True
            else:              # wie die GitHub-Weiterleitung: Transfer-Encoding chunked, keine Content-Length
                self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
            if m == "silent":
                time.sleep(60); return
            step = 256 * 1024
            limit = 5 * 1024 * 1024 if m == "stall5" else len(b)
            for i in range(0, limit, step):
                part = b[i:min(i + step, limit)]
                if m == "close": self.wfile.write(part)
                else: self.wfile.write(b"%x\r\n" % len(part) + part + b"\r\n")
                self.wfile.flush(); time.sleep(0.04)
            if m == "stall5":
                time.sleep(60); return
            if m != "close": self.wfile.write(b"0\r\n\r\n")
        except Exception: pass
LATEST = {"j": b""}
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); PORT = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{PORT}"

def release(plat, data, with_size=True, bad_sha=False):
    cur = int(re.search(r"^config/build=(\d+)", open(os.path.join(TREE, "project.godot")).read(), re.M).group(1))
    f = {"url": BASE + "/pkg.bin", "sha256": ("0" * 64) if bad_sha else sha(data)}
    if with_size: f["size"] = len(data)
    LATEST["j"] = json.dumps({"build": cur + 1, "version": "9.9.9", "notes": "Probe", "min_protocol": 1, "files": {plat: f}}).encode()
    DATA["b"] = data

def run(plat, target, render=False, timeout=60, res_wh="1280x720"):
    xdg = tempfile.mkdtemp(prefix="pw445_xdg_")
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=xdg, PW_UPDATE_URL=BASE + "/latest.json", PW_UPDATE_PLATFORM=plat)
    if target: env["PW_UPDATE_TARGET"] = target
    cmd = ["godot", "--path", TREE, "--audio-driver", "Dummy"]
    if render:
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 %sx24" % res_wh] + cmd + ["--rendering-driver", "vulkan", "--resolution", res_wh]
    else:
        cmd.insert(1, "--headless")
    cmd += ["--script", "res://tools/updater_progress_check.gd", "--", "render" if render else "plain"]
    lock = None
    if render:
        lock = open(os.environ.get("PW_RENDER_LOCK", os.path.join(os.environ.get("TMPDIR", "/tmp"), "procworld-render.lock")), "w"); fcntl.flock(lock, fcntl.LOCK_EX)
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=env)
    finally:
        if lock: fcntl.flock(lock, fcntl.LOCK_UN); lock.close()
    out = p.stdout + p.stderr
    res = {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}
    ud = [os.path.join(dp, f) for dp, _, fs in os.walk(xdg) for f in fs if "updates" in dp]
    shutil.rmtree(xdg, ignore_errors=True)
    return res, out

subprocess.run(["godot", "--headless", "--path", TREE, "--import"], capture_output=True, env=dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1"), timeout=180)
tmp = tempfile.mkdtemp(prefix="pw445_")
game = os.path.join(tmp, "game"); os.makedirs(game)
target = os.path.join(game, "ProcWorld.exe"); open(target, "wb").write(b"alt")
pkg = os.urandom(20 * 1024 * 1024)

# --- 1. 20 MB ohne Content-Length (chunked wie bei GitHub), Mac: Balken bis 100 %, Datei in user://updates/ ------------------------
MODE["m"] = "chunked"; release("mac", pkg)
res, out = run("mac", target)
check("20 MB ohne Content-Length: Fortschritt erreicht 100 % (aus size in latest.json)", res.get("state") == "ready" and float(res.get("progress", "0")) >= 0.999, f"Zustand {res.get('state')}, Fortschritt {res.get('progress')}, Meldung {res.get('msg', '')[:70]}")
check("waehrend Bytes fliessen steht die Anzeige nie auf 0 % (Bildmessung je Bild)", int(res.get("flow_frames", "0")) > 5 and int(res.get("zero_frames", "99")) <= 2 and float(res.get("max_progress", "0")) >= 0.99, f"{res.get('flow_frames')} Bilder mit Bytes, davon {res.get('zero_frames')} mit 0 % (<= 2: Bild, in dem die ersten Bytes ankommen, bevor der Updater sie gesehen hat), hoechster Wert {res.get('max_progress')}")
check("Datei liegt in user://updates/ (20 MB), nichts neben dem Programm", f"pkg.bin:{len(pkg)}" in res.get("updates", "") and res.get("target_dir", "") == "ProcWorld.exe:3", f"updates={res.get('updates')} Programmordner={res.get('target_dir')}")
check("kein SCRIPT ERROR im Lauf", "SCRIPT ERROR" not in out and "Parse Error" not in out)

# --- 2. ohne size in latest.json: geladene MB statt 0 % (Zeile im Bild) -------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg, with_size=False)
for wh in ("1280x720", "640x480"):   # wie gespielt und der enge Fall
    res, out = run("mac", target, render=True, timeout=120, res_wh=wh)
    check("ohne size, %s: Zeile nennt geladene MB statt 0 %%" % wh, "MB geladen" in res.get("text_mid", "") and "0 %" not in res.get("text_mid", ""), res.get("text_mid"))
    check("ohne size, %s: Zeile im Bild sichtbar (>= 60 Schriftpixel, ganz im Fenster)" % wh, int(res.get("text_px", "-1")) >= 60 and res.get("text_in_window") == "true" and res.get("window") == "(%s, %s)" % tuple(wh.split("x")), f"{res.get('text_px')} Pixel, Rechteck {res.get('text_rect')}, im Fenster {res.get('text_in_window')}, Fenster {res.get('window')}")
check("ohne size: Download endet trotzdem bereit, Datei vollstaendig", res.get("state") == "ready" and f"pkg.bin:{len(pkg)}" in res.get("updates", ""), f"{res.get('state')} / {res.get('updates')}")

# --- 3. Ziel nicht beschreibbar: Grund in <= 2 s ------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("windows", pkg)
res, out = run("windows", "/proc/pw445_nicht_beschreibbar/ProcWorld.exe")
click = int(res.get("click_ms", "99999")) / 1000.0
check("Ziel nicht beschreibbar: Meldung nennt den Grund in <= 2 s, kein haengender Balken", res.get("state_after_click") == "error" and "nicht beschreibbar" in res.get("msg_after_click", "") and click <= 2.0, f"{click:.2f} s: {res.get('msg_after_click')}")

# --- 4. Server bleibt nach 5 MB stehen: Abbruch nach <= 15 s, halbe Datei weg -----------------------------------------------------------
MODE["m"] = "stall5"; release("mac", pkg)
res, out = run("mac", target, timeout=90)
secs = float(res.get("secs", "99"))
stall = float(res.get("stall_s", "99"))
check("Server stoppt nach 5 MB: Abbruch 'Download haengt' nach <= 15 s Stillstand (ab dem letzten Byte)", "haengt" in res.get("msg", "") and res.get("state") != "downloading" and 14.0 <= stall <= 15.3, f"{stall:.2f} s Stillstand, {secs:.1f} s gesamt: {res.get('msg')}")
check("Server stoppt nach 5 MB: halbe Datei weg (0 Bytes Rest in user://updates/ und neben dem Programm)", res.get("updates") in ("leer", "-") and res.get("target_dir") == "ProcWorld.exe:3", f"updates={res.get('updates')} Programmordner={res.get('target_dir')}")

# --- 5. Server schweigt komplett: 0 Bytes nach 10 s ---------------------------------------------------------------------------------------
MODE["m"] = "silent"; release("mac", pkg)
res, out = run("mac", target, timeout=90)
secs = float(res.get("secs", "99"))
check("keine Daten: Abbruch nach 10 s mit 'Download haengt' (nicht ewig 0 %)", "haengt" in res.get("msg", "") and 9.5 <= secs <= 13.0, f"{secs:.1f} s: {res.get('msg')}")

# --- 6. falscher SHA-256 -------------------------------------------------------------------------------------------------------------------
MODE["m"] = "chunked"; release("mac", pkg[:3 * 1024 * 1024], bad_sha=True)
res, out = run("mac", target)
check("falscher SHA-256: Meldung 'Pruefsumme falsch', Datei geloescht, nichts installiert", res.get("state") == "error" and "Pruefsumme falsch" in res.get("msg", "") and res.get("updates") in ("leer", "-") and res.get("target_dir") == "ProcWorld.exe:3", f"{res.get('msg')} / updates={res.get('updates')}")

# --- 7. Windows/Linux: nach der Pruefung neben das Programm (Starter bleibt unveraendert) -------------------------------------------------
MODE["m"] = "chunked"; small = os.urandom(2 * 1024 * 1024); release("windows", small)
res, out = run("windows", target)
tdir = res.get("target_dir", "")
check("Windows: geprueft, dann ProcWorld.exe.new + .sha256 neben dem Programm, user://updates/ wieder leer", res.get("state") == "ready" and f"ProcWorld.exe.new:{len(small)}" in tdir and "ProcWorld.exe.new.sha256:65" in tdir and res.get("updates") in ("leer", "-"), f"{res.get('state')} / {tdir} / updates={res.get('updates')}")
print("UPDATER-PROGRESS %s (%d FAIL)" % ("OK" if fails == 0 else "ROT", fails))
sys.exit(1 if fails else 0)
