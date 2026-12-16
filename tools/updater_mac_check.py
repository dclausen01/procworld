#!/usr/bin/env python3
"""T430: Abnahme Mac-Update aus der App. Teil A: echtes ProcWorld-Update.command in Temp-Ordnern mit Attrappen-App (Stubs fuer xattr/osascript
protokollieren, Quarantaene wird als Marker-Datei in der App nachgebildet; keine Downloads). Teil B: Updater + F1-Menue in Godot (lokaler Server,
PW_UPDATE_PLATFORM=mac): Meldungen, Knopf "Beenden und ersetzen" im Bild, Skript aus dem geladenen Paket, Auftrag -> Skript-Lauf (Ende-zu-Ende).
Aufruf: tools/updater_mac_check.py [--tree PFAD]  (--tree = anderer Stand fuer die Gegenprobe; das Skript kommt immer aus dem Stand dieser Pruefung)."""
import fcntl, hashlib, json, os, re, shutil, stat, subprocess, sys, tempfile, threading, time, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TREE = sys.argv[sys.argv.index("--tree") + 1] if "--tree" in sys.argv else ROOT
SCRIPT_SRC = os.path.join(ROOT, "tools", "mac", "ProcWorld-Update.command")
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1
def sha(b): return hashlib.sha256(b).hexdigest()
def fsha(p): return sha(open(p, "rb").read())

tmp = tempfile.mkdtemp(prefix="pw430_")
BIN = os.path.join(tmp, "bin"); os.makedirs(BIN)
LOG = os.path.join(tmp, "stub.log")
XQ = "com.apple.quarantine"
# xattr-Attrappe: Attribut = Marker-Datei (.xq.<name> in einem Ordner, <Datei>.xq.<name> neben einer Datei); jeder Aufruf wird protokolliert
open(os.path.join(BIN, "xattr"), "w").write(r'''#!/bin/bash
echo "xattr $*" >> "$PW_STUB_LOG"
mk() { if [ -d "$1" ]; then echo "$1/.xq.$2"; else echo "$1.xq.$2"; fi; }
case "$1" in
  -w) echo "$3" > "$(mk "$4" "$2")";;
  -p) f=$(mk "$3" "$2"); if [ -e "$f" ]; then cat "$f"; else echo "xattr: No such xattr: $2" >&2; exit 1; fi;;
  -d) rm -f "$(mk "$3" "$2")";;
  -dr) find "$3" -name ".xq.$2" -delete 2>/dev/null; rm -f "$(mk "$3" "$2")";;
esac
exit 0
''')
open(os.path.join(BIN, "osascript"), "w").write('#!/bin/bash\necho "osascript $*" >> "$PW_STUB_LOG"\nexit 1\n')
for f in ("xattr", "osascript"): os.chmod(os.path.join(BIN, f), 0o755)

def app_zip(path, build, mode="ok", quarantined=True):
    """Export-ZIP-Attrappe: ProcWorld.app/Contents/{MacOS/ProcWorld,build}. mode: ok (laeuft 3 s) | crash (Code 3)"""
    body = "#!/bin/bash\nexit 3\n" if mode == "crash" else "#!/bin/bash\nsleep 3\n"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        zi = zipfile.ZipInfo("ProcWorld.app/Contents/MacOS/ProcWorld"); zi.external_attr = 0o100755 << 16; z.writestr(zi, body)
        z.writestr("ProcWorld.app/Contents/build", "%d\n" % build)
        if quarantined: z.writestr("ProcWorld.app/.xq.%s" % XQ, "0081;00000000;Safari;\n")

def make_world(name, build=2965):
    """Ordner mit installierter Attrappe (alt), Spielstand daneben, Skript-Kopie. Rueckgabe (ordner, app, save, script)"""
    d = os.path.join(tmp, name); app = os.path.join(d, "Pro cWorld", "ProcWorld.app")   # Leerzeichen im Pfad mit Absicht
    os.makedirs(os.path.join(app, "Contents", "MacOS"))
    open(os.path.join(app, "Contents", "MacOS", "ProcWorld"), "w").write("#!/bin/bash\nsleep 3\n"); os.chmod(os.path.join(app, "Contents", "MacOS", "ProcWorld"), 0o755)
    open(os.path.join(app, "Contents", "build"), "w").write("%d\n" % build)
    save = os.path.join(d, "app_userdata", "ProcWorld", "savegame.json"); os.makedirs(os.path.dirname(save))
    open(save, "wb").write(os.urandom(4096))
    script = os.path.join(d, "ProcWorld-Update.command"); shutil.copy(SCRIPT_SRC, script); os.chmod(script, 0o755)
    return d, app, save, script

def build_of(app):
    try: return int(open(os.path.join(app, "Contents", "build")).read())
    except Exception: return -1

def run_script(script, args, extra_env=None, timeout=60):
    open(LOG, "w").close()
    env = dict(os.environ, PATH=BIN + ":" + os.environ["PATH"], PW_STUB_LOG=LOG, PW_UPDATE_WATCH_S="1", PW_UPDATE_CONF=os.path.join(tmp, "keine.conf"))
    env.update(extra_env or {})
    t0 = time.time()
    p = subprocess.run(["bash", script] + args, capture_output=True, text=True, timeout=timeout, env=env)
    return p.returncode, p.stdout + p.stderr, open(LOG).read().splitlines(), time.time() - t0

# ================= Teil A: das Skript ===========================================================================================
print("INFO Skript:", SCRIPT_SRC, "%d Zeilen" % len(open(SCRIPT_SRC).read().splitlines()))
check("Skript ist ausfuehrbar abgelegt (Modus 755 im Repo)", os.access(SCRIPT_SRC, os.X_OK), oct(os.stat(SCRIPT_SRC).st_mode & 0o777))

# A1 Ersetzen
d, app, save, script = make_world("a1"); z = os.path.join(d, "ProcWorld-2966-mac.zip"); app_zip(z, 2966)
h0 = fsha(save)
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
check("Ersetzen: App 2965 -> nach dem Skript heisst die Version 2966, ProcWorld.app.old (2965) liegt daneben", rc == 0 and build_of(app) == 2966 and build_of(app + ".old") == 2965, f"rc={rc} neu={build_of(app)} old={build_of(app + '.old')}")
check("Ersetzen: Spielstand-Datei unveraendert (Hash)", fsha(save) == h0, "gleich" if fsha(save) == h0 else "ANDERS")
check("Ersetzen: nichts Halbes uebrig (kein .new, kein .pending, kein Entpack-Rest)", not any(os.path.exists(x) for x in (app + ".new", app + ".pending", os.path.join(os.path.dirname(app), ".pw-update-raw"))), out.strip().splitlines()[-1] if out.strip() else "")
check("Ersetzen: neue App wurde gestartet und 1 s beobachtet (Meldung 'laeuft')", "laeuft" in out, out.strip().splitlines()[-1] if out.strip() else "")

# A2 falsche Pruefsumme
d, app, save, script = make_world("a2"); z = os.path.join(d, "ProcWorld-2966-mac.zip"); app_zip(z, 2966)
h0 = fsha(save)
rc, out, xlog, secs = run_script(script, [z, "0" * 64, app])
check("Pruefsumme falsch: nichts ersetzt (App bleibt 2965, kein .old/.new), Spielstand gleich", rc != 0 and build_of(app) == 2965 and not os.path.exists(app + ".old") and not os.path.exists(app + ".new") and fsha(save) == h0, f"rc={rc} Version={build_of(app)}")
check("Pruefsumme falsch: 0 xattr-Aufrufe gegen die App (Protokoll) und 0 osascript", not [l for l in xlog if l.startswith("xattr")] and not [l for l in xlog if l.startswith("osascript")], f"{len(xlog)} Zeilen: {xlog}")
check("Pruefsumme falsch: Meldung nennt den Grund", "Pruefsumme stimmt nicht" in out, out.strip().splitlines()[-1] if out.strip() else "")
# Grenzfall: Pruefsumme gueltig geformt, aber Gross-/Kleinschreibung (latest.json kann Grossbuchstaben liefern) -> trotzdem akzeptiert
d, app, save, script = make_world("a2b"); z = os.path.join(d, "p.zip"); app_zip(z, 2966)
rc, out, xlog, secs = run_script(script, [z, fsha(z).upper(), app])
check("Grenzfall: Pruefsumme in Grossbuchstaben wird erkannt", rc == 0 and build_of(app) == 2966, f"rc={rc} {build_of(app)}")
# Grenzfall: beschaedigte ZIP mit richtiger Summe fuer die Datei, aber ohne App darin
d, app, save, script = make_world("a2c"); z = os.path.join(d, "p.zip")
with zipfile.ZipFile(z, "w") as zf: zf.writestr("nur/eine.txt", "x")
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
check("Grenzfall: ZIP ohne App -> Abbruch, alte App unveraendert", rc != 0 and build_of(app) == 2965 and not os.path.exists(app + ".old"), out.strip().splitlines()[-1] if out.strip() else "")

# A3 Quarantaene
d, app, save, script = make_world("a3"); z = os.path.join(d, "ProcWorld-2966-mac.zip"); app_zip(z, 2966, quarantined=True)
subprocess.run([os.path.join(BIN, "xattr"), "-w", XQ, "0081;0;Safari;", script], env=dict(os.environ, PW_STUB_LOG=LOG))
pre_app = os.path.exists(os.path.join(tmp, "a3", "x"))
with zipfile.ZipFile(z) as zf: has_q = ("ProcWorld.app/.xq.%s" % XQ) in zf.namelist()
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
def xp(path):
    p = subprocess.run([os.path.join(BIN, "xattr"), "-p", XQ, path], capture_output=True, text=True, env=dict(os.environ, PW_STUB_LOG=LOG)); return p.returncode, (p.stdout + p.stderr).strip()
rca, ta = xp(app); rcs, ts = xp(script)
check("Quarantaene: Paket war markiert, neue App danach ohne Marke ('No such xattr')", has_q and rca != 0 and "No such xattr" in ta, f"Paket markiert={has_q}; {ta}")
check("Quarantaene: das Skript selbst danach ohne Marke ('No such xattr')", rcs != 0 and "No such xattr" in ts, ts)
check("Quarantaene: 0 Passwortabfragen (kein osascript-Aufruf), xattr -dr und -d im Protokoll", not [l for l in xlog if l.startswith("osascript")] and any(l.startswith("xattr -dr") for l in xlog) and any(l.startswith("xattr -d ") for l in xlog), [l for l in xlog])
check("Quarantaene Gegenprobe: ohne das Skript bleibt die Marke (neue App direkt aus der ZIP entpackt hat sie)", subprocess.run(["bash", "-c", "mkdir -p %s/g && cd %s/g && unzip -q -o %s && ls -a ProcWorld.app | grep -c xq" % (tmp, tmp, z)], capture_output=True, text=True).stdout.strip() == "1", "Marke in frisch entpackter App vorhanden")

# A4 Absturz-Attrappe
d, app, save, script = make_world("a4"); z = os.path.join(d, "ProcWorld-2966-mac.zip"); app_zip(z, 2966, mode="crash")
h0 = fsha(save)
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
check("Absturz: neue App endet mit Fehler -> 2965 ist wiederhergestellt, Meldung nennt es, kein .pending/.old", rc != 0 and build_of(app) == 2965 and "abgestuerzt" in out and not os.path.exists(app + ".pending") and not os.path.exists(app + ".old"), f"rc={rc} Version={build_of(app)}; {out.strip().splitlines()[-1] if out.strip() else ''}")
check("Absturz: Spielstand unveraendert", fsha(save) == h0)
# naechster Lauf: das Skript wurde nach dem Tausch beendet (.pending bleibt, .old liegt da) -> der naechste Aufruf stellt die alte Version her
d, app, save, script = make_world("a4b"); z = os.path.join(d, "p.zip"); app_zip(z, 2966)
shutil.move(app, app + ".old")                   # alte Version 2965 liegt in .old
app_zip(os.path.join(d, "x.zip"), 2966); subprocess.run(["unzip", "-q", os.path.join(d, "x.zip"), "-d", os.path.dirname(app)], check=True)   # neue 2966 an der Stelle der App
open(app + ".pending", "w").close()
pre = (build_of(app), build_of(app + ".old"))
rc, out, xlog, secs = run_script(script, ["", "", app])
check("Wiederherstellung beim naechsten Lauf: vorher neu %d/.old %d, danach alte Version 2965 zurueck" % pre, build_of(app) == 2965 and not os.path.exists(app + ".pending") and not os.path.exists(app + ".old"), f"Version={build_of(app)}; {out.strip().splitlines()[-1] if out.strip() else ''}")

# A5 wartet, bis das Spiel beendet ist
d, app, save, script = make_world("a5"); z = os.path.join(d, "ProcWorld-2966-mac.zip"); app_zip(z, 2966)
sl = subprocess.Popen(["sleep", "2.5"]); threading.Thread(target=sl.wait, daemon=True).start()   # abgeholt, sonst bleibt ein Zombie (kill -0 gelingt)
seen = []
def watcher():
    t = time.time()
    while time.time() - t < 2.0: seen.append(build_of(app)); time.sleep(0.1)
th = threading.Thread(target=watcher); th.start()
rc, out, xlog, secs = run_script(script, [z, fsha(z), app, str(sl.pid)])
th.join()
check("Wartet auf das Ende des Spiels (PID): in den ersten 2 s noch 2965, danach 2966, Lauf >= 2,3 s", set(seen) == {2965} and build_of(app) == 2966 and secs >= 2.3, f"{secs:.1f} s, gesehen {sorted(set(seen))}, danach {build_of(app)}")
d, app, save, script = make_world("a5b"); z = os.path.join(d, "p.zip"); app_zip(z, 2966)
open(app + ".keep", "w").write("x")
rc, out, xlog, secs = run_script(script, [z, fsha(z), app + "/../ProcWorld.app/../nicht-app"])
check("Grenzfall: Ziel ohne .app-Endung -> Abbruch, nichts veraendert", rc != 0 and build_of(app) == 2965, out.strip().splitlines()[-1] if out.strip() else "")

# A6 Quelltext: Zusagen aus dem Ticket
src = open(SCRIPT_SRC).read()
check("Skript: kein sudo, Rechte nur ueber osascript 'with administrator privileges'", not re.search(r"\bsudo\b", re.sub(r"#.*", "", src)) and "with administrator privileges" in src, "")
check("Skript: loescht nie den Spielstand (kein app_userdata/Application Support im Skript)", "app_userdata" not in re.sub(r"#.*", "", src) and "Application Support" not in re.sub(r"#.*", "", src))
check("Skript: Beobachtungsfrist 20 s als Voreinstellung", "PW_UPDATE_WATCH_S:-20" in src)

# ================= Teil B: Updater + Menue in Godot =================================================================================
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        if DATA.get("silent") and self.path == "/latest.json":
            time.sleep(6); return   # T462: Verbindung angenommen, keine Antwort
        b = LATEST["j"] if self.path == "/latest.json" else DATA["b"] if self.path == "/pkg.zip" else None
        if b is None: self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
LATEST = {"j": b""}; DATA = {"b": b""}
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); BASE = "http://127.0.0.1:%d" % srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
cur = int(re.search(r"^config/build=(\d+)", open(os.path.join(TREE, "project.godot")).read(), re.M).group(1))

def mac_package(with_script=True, build=None):
    p = os.path.join(tmp, "pkg_%s.zip" % ("s" if with_script else "n")); app_zip(p, build or cur + 1)
    if with_script:
        with zipfile.ZipFile(p, "a") as z:
            zi = zipfile.ZipInfo("ProcWorld-Update.command"); zi.external_attr = 0o100755 << 16; z.writestr(zi, open(SCRIPT_SRC, "rb").read())
    data = open(p, "rb").read()
    DATA["b"] = data
    LATEST["j"] = json.dumps({"build": cur + 1, "version": "9.9.9", "notes": "Probe", "min_protocol": 1, "files": {"mac": {"url": BASE + "/pkg.zip", "sha256": sha(data), "size": len(data)}}}).encode()
    return data

def run_godot(target, render=False, wh="1280x720", timeout=120, extra=None):
    xdg = tempfile.mkdtemp(prefix="pw430_xdg_")
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=xdg, PW_UPDATE_URL=BASE + "/latest.json", PW_UPDATE_PLATFORM="mac", PW_UPDATE_TARGET=target)
    env.update(extra or {})
    cmd = ["godot", "--path", TREE, "--audio-driver", "Dummy"]
    lock = None
    if render:
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 %sx24" % wh] + cmd + ["--rendering-driver", "vulkan", "--resolution", wh]
        lock = open(os.environ.get("PW_RENDER_LOCK", os.path.join(os.environ.get("TMPDIR", "/tmp"), "procworld-render.lock")), "w"); fcntl.flock(lock, fcntl.LOCK_EX)
    else:
        cmd.insert(1, "--headless")
    cmd += ["--script", "res://tools/updater_mac_check.gd", "--", "render" if render else "plain"]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=env)
    finally:
        if lock: fcntl.flock(lock, fcntl.LOCK_UN); lock.close()
    out = p.stdout + p.stderr
    res = {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}
    return res, out, xdg

shutil.copy(os.path.join(ROOT, "tools", "updater_mac_check.gd"), os.path.join(TREE, "tools", "updater_mac_check.gd")) if TREE != ROOT else None
subprocess.run(["godot", "--headless", "--path", TREE, "--import"], capture_output=True, env=dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1"), timeout=180)
mtarget = os.path.join(tmp, "inst", "ProcWorld.app", "Contents", "MacOS", "ProcWorld"); os.makedirs(os.path.dirname(mtarget)); open(mtarget, "w").write("alt")

# B1 Paket mit Skript: Meldung, Skript ausgepackt, Knopf
mac_package(True)
res, out, xdg = run_godot(mtarget)
msg = res.get("msg", ""); lab = res.get("label", "")
check("Mac, geladen: Meldung enthaelt 'bitte ersetzen' und NIE 'naechsten Start'", res.get("state") == "ready" and "bitte ersetzen" in msg and "naechsten Start" not in msg and "naechsten Start" not in lab, msg)
check("Mac, geladen: Skript aus dem geprueften Paket ausgepackt und ausfuehrbar (Modus 755)", res.get("script_exists") == "true" and res.get("script_mode") == "755", f"{res.get('script')} Modus {res.get('script_mode')}")
check("Mac, geladen: Knopf 'Beenden und ersetzen' erst nach dem Laden sichtbar (vorher nicht)", res.get("apply_exists_before") == "true" and res.get("apply_visible_before") == "false" and res.get("apply_visible") == "true", f"vorher {res.get('apply_visible_before')}, nachher {res.get('apply_visible')}")
check("kein SCRIPT ERROR im Lauf", "SCRIPT ERROR" not in out and "Parse Error" not in out)
conf = res.get("conf", "")
check("Auftrag fuer das Skript: zip=, sha256= (aus latest.json), app= (die .app, nicht die Binaerdatei), pid=", ("sha256=%s" % sha(DATA["b"])) in conf and "app=%s" % os.path.join(tmp, "inst", "ProcWorld.app") in conf and re.search(r"pid=\d+", conf) is not None, conf)

# B2 Ende zu Ende: den vom Spiel geschriebenen Auftrag mit dem ausgepackten Skript ausfuehren (Attrappe-App 2965 unter dem Zielpfad)
inst_app = os.path.join(tmp, "inst", "ProcWorld.app"); shutil.rmtree(inst_app, ignore_errors=True)
os.makedirs(os.path.join(inst_app, "Contents", "MacOS")); open(os.path.join(inst_app, "Contents", "build"), "w").write("%d\n" % cur)
open(os.path.join(inst_app, "Contents", "MacOS", "ProcWorld"), "w").write("#!/bin/bash\nsleep 3\n"); os.chmod(os.path.join(inst_app, "Contents", "MacOS", "ProcWorld"), 0o755)
scr = [os.path.join(dp, f) for dp, _, fs in os.walk(xdg) for f in fs if f == "ProcWorld-Update.command"]
if scr:
    sdir = os.path.dirname(scr[0]); cf = os.path.join(sdir, "ProcWorld-Update.conf")
    rc, out2, xlog, secs = run_script(scr[0], [], extra_env={"PW_UPDATE_CONF": cf})
    check("Ende zu Ende: Spiel-Auftrag + ausgepacktes Skript ersetzen die App (Version %d -> %d)" % (cur, cur + 1), rc == 0 and build_of(inst_app) == cur + 1 and build_of(inst_app + ".old") == cur, f"rc={rc} neu={build_of(inst_app)} old={build_of(inst_app + '.old')}; {out2.strip().splitlines()[-1] if out2.strip() else ''}")
else:
    check("Ende zu Ende: Spiel-Auftrag + ausgepacktes Skript ersetzen die App", False, "kein Skript ausgepackt")
shutil.rmtree(xdg, ignore_errors=True)

# B3 Paket OHNE Skript (altes Paket): ehrlich 'bitte entpacken und ersetzen', kein Knopf
mac_package(False)
res, out, xdg = run_godot(mtarget); shutil.rmtree(xdg, ignore_errors=True)
msg = res.get("msg", "")
check("Mac, Paket ohne Skript: 'bitte entpacken und ersetzen' mit Pfad, nie 'naechsten Start', kein Knopf", "bitte entpacken und ersetzen" in msg and "naechsten Start" not in msg and res.get("apply_visible") == "false" and "user:" not in msg.split(":")[0], msg)
# Ziel keine .app (z. B. Start aus dem Editor): ebenfalls ehrlich
mac_package(True)
res, out, xdg = run_godot(os.path.join(tmp, "irgendwo", "godot")); shutil.rmtree(xdg, ignore_errors=True)
check("Mac, Ziel ist keine .app: 'bitte entpacken und ersetzen', kein Knopf", "bitte entpacken und ersetzen" in res.get("msg", "") and res.get("apply_visible") == "false", res.get("msg", ""))

# B4 Bild: Knopf und Meldung wirklich sichtbar (Pixel mit/ohne), wie gespielt und eng
mac_package(True)
for wh in ("1280x720", "640x480"):
    res, out, xdg = run_godot(mtarget, render=True, wh=wh, timeout=180); shutil.rmtree(xdg, ignore_errors=True)
    check("Bild %s: Knopf 'Beenden und ersetzen' >= 300 Pixel, ganz im Fenster" % wh, int(res.get("apply_px", "-1")) >= 300 and res.get("apply_in_window") == "true", f"{res.get('apply_px')} Pixel, Rechteck {res.get('apply_rect')}, im Fenster {res.get('apply_in_window')}")
    check("Bild %s: Meldung im Menue >= 300 Pixel, ganz im Fenster" % wh, int(res.get("label_px", "-1")) >= 300 and res.get("label_in_window") == "true", f"{res.get('label_px')} Pixel, im Fenster {res.get('label_in_window')}")

# ================= Teil C: T462 - jede Abbruchstelle meldet und protokolliert ==========================================================
def game_log(xdg):
    for dp, _, fs in os.walk(xdg):
        if "updater.log" in fs: return open(os.path.join(dp, "updater.log")).read()
    return ""
def ud_world(name):
    """wie im Spiel: <userdata>/updater.log und <userdata>/updates/ProcWorld-Update.command"""
    d, app, save, script = make_world(name)
    ud = os.path.join(d, "ud"); os.makedirs(os.path.join(ud, "updates"))
    s2 = os.path.join(ud, "updates", "ProcWorld-Update.command"); shutil.move(script, s2)
    z = os.path.join(ud, "updates", "p.zip"); app_zip(z, 2966)
    return d, app, s2, z, os.path.join(ud, "updater.log")

d, app, script, z, glog = ud_world("c1")
open(glog, "w").write("Spielzeile\n")
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
txt = open(glog).read()
steps = ["Start: Paket", "Pruefsumme stimmt", "Entpackt nach", "Ersetzt:", "Quarantaene entfernt", "Neue Version gestartet", "Fertig:"]
pos = [txt.find(x) for x in steps]
check("Skript schreibt jeden Schritt in updater.log (in dieser Reihenfolge), die Spielzeile bleibt", rc == 0 and min(pos) >= 0 and pos == sorted(pos) and txt.startswith("Spielzeile") and "replace [mac]" in txt, "fehlt: %s" % [x for x in steps if x not in txt])
d, app, script, z, glog = ud_world("c2")
open(glog, "w").write("")
rc, out, xlog, secs = run_script(script, [z, "0" * 64, app])
check("Abbruch im Skript steht mit Grund in updater.log", rc != 0 and "ABBRUCH: Pruefsumme stimmt nicht" in open(glog).read(), open(glog).read()[-160:].replace("\n", " | "))
d, app, script, z, glog = ud_world("c3")
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
check("Von Hand (kein updater.log da): es wird keines angelegt", rc == 0 and not os.path.exists(glog))
# Terminalfenster schliessen (SIGHUP an die Prozessgruppe des Skripts): das neue Spiel lebt weiter
d, app, save, script = make_world("c4"); z = os.path.join(d, "p.zip"); pidf = os.path.join(d, "game.pid")
with zipfile.ZipFile(z, "w") as zf:
    zi = zipfile.ZipInfo("ProcWorld.app/Contents/MacOS/ProcWorld"); zi.external_attr = 0o100755 << 16
    zf.writestr(zi, "#!/bin/bash\necho $$ > '%s'\nexec sleep 30\n" % pidf)
p = subprocess.Popen(["bash", script, z, fsha(z), app], start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    env=dict(os.environ, PATH=BIN + ":" + os.environ["PATH"], PW_STUB_LOG=LOG, PW_UPDATE_WATCH_S="1", PW_UPDATE_CONF=os.path.join(tmp, "keine.conf")))
p.wait(timeout=60)
def alive(pid):
    try: return open("/proc/%d/stat" % pid).read().split(") ")[1][0] != "Z"
    except FileNotFoundError: return False
gp = int(open(pidf).read()) if os.path.exists(pidf) else -1
before = gp > 0 and alive(gp)
try: os.killpg(p.pid, 1)
except ProcessLookupError: pass
time.sleep(0.5)
check("Terminalfenster zu (SIGHUP): das neu gestartete Spiel laeuft weiter", before and alive(gp), "vorher %s, nachher %s" % (before, gp > 0 and alive(gp)))
if gp > 0 and alive(gp): os.kill(gp, 9)
# Absturz UND die alte Version ist nicht zurueckzuholen: nicht "wiederhergestellt" melden
d, app, save, script = make_world("c5"); z = os.path.join(d, "p.zip")
with zipfile.ZipFile(z, "w") as zf:
    zi = zipfile.ZipInfo("ProcWorld.app/Contents/MacOS/ProcWorld"); zi.external_attr = 0o100755 << 16
    zf.writestr(zi, "#!/bin/bash\nrm -rf '%s.old'\nexit 3\n" % app)
rc, out, xlog, secs = run_script(script, [z, fsha(z), app])
check("Rueckfall scheitert: Meldung sagt NICHT 'wiederhergestellt'", rc != 0 and "wurde wiederhergestellt" not in out and "NICHT zurueckholen" in out, out.strip().splitlines()[-1] if out.strip() else "")

# Spielseite
trans = os.path.join(tmp, "private", "var", "folders", "ab", "T", "AppTranslocation", "1234", "d", "ProcWorld.app", "Contents", "MacOS", "ProcWorld")
os.makedirs(os.path.dirname(trans)); open(trans, "w").write("alt")
mac_package(True)
res, out, xdg = run_godot(trans); lg = game_log(xdg); shutil.rmtree(xdg, ignore_errors=True)
check("App Translocation: kein Ersetzen-Knopf, kein Auftrag, Meldung sagt 'nach Programme', Zeile im Protokoll", res.get("state") == "ready" and res.get("apply_visible") == "false" and res.get("prepared") == "" and "nach Programme" in res.get("msg", "") and "AppTranslocation" in lg, "Knopf %s, %s" % (res.get("apply_visible"), res.get("msg", "")[:90]))
res, out, xdg = run_godot(trans, render=True, wh="640x480", timeout=180); shutil.rmtree(xdg, ignore_errors=True)
check("Bild 640x480: die Meldung zum gesperrten Ordner steht ganz im Fenster (>= 300 Pixel)", int(res.get("label_px", "-1")) >= 300 and res.get("label_in_window") == "true" and "nach Programme" in res.get("label", ""), "%s Pixel, im Fenster %s" % (res.get("label_px"), res.get("label_in_window")))
mac_package(True)
res, out, xdg = run_godot(mtarget, extra={"PW462_BLOCK": "1"}); lg = game_log(xdg); shutil.rmtree(xdg, ignore_errors=True)
check("Protokoll nennt 'bereit' mit Paket, Skript und App", "replace [mac] bereit: Paket" in lg and "Skript ja" in lg, "")
check("Knopfweg scheitert (Auftrag nicht schreibbar): sichtbare Meldung statt Schweigen, Zeile im Protokoll", res.get("block_ret") == "false" and res.get("block_state") == "error" and "von Hand" in res.get("block_msg", "") and "nicht moeglich" in lg, "%s: %s" % (res.get("block_state"), res.get("block_msg", "")[:80]))
mac_package(False)
res, out, xdg = run_godot(mtarget); lg = game_log(xdg); shutil.rmtree(xdg, ignore_errors=True)
check("Paket ohne Skript: Grund steht im Protokoll", "fehlt im Paket" in lg, "")
DATA["silent"] = True
res, out, xdg = run_godot(mtarget); lg = game_log(xdg); shutil.rmtree(xdg, ignore_errors=True)
DATA["silent"] = False
check("Abfrage ohne Antwort: offline MIT Zeile im Protokoll", res.get("state0") == "offline" and "keine Antwort" in lg, "%s | %s" % (res.get("state0"), lg.strip().splitlines()[-1][-90:] if lg.strip() else "(leer)"))

# B5 Windows/Linux: Text nur dort
sys.path.insert(0, ROOT)
gd = open(os.path.join(TREE, "scripts", "updater.gd")).read()
n_next = len(re.findall(r"naechsten Start", gd))
print("INFO 'naechsten Start' im Updater-Quelltext: %d Treffer" % n_next)
r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "updater_check.py")], capture_output=True, text=True, timeout=500)
check("Windows/Linux unveraendert: updater_check.py gruen", r.returncode == 0, (r.stdout.strip().splitlines() or [""])[-1])

shutil.rmtree(tmp, ignore_errors=True)
print("UPDATER-MAC %s (%d FAIL)" % ("OK" if fails == 0 else "ROT", fails))
sys.exit(1 if fails else 0)
