#!/usr/bin/env python3
"""T428: Release-Bremse, Waechter und deploy_hub.sh - nur gegen Kopien und eine Hub-Attrappe (sleep-Prozess), nie gegen /opt.
Aufruf: tools/catalog_guard_check.py [--tree PFAD]  (--tree = anderer Stand, Gegenprobe). Exit 1 bei FAIL."""
import json, os, shutil, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TREE = sys.argv[sys.argv.index("--tree") + 1] if "--tree" in sys.argv else ROOT
fails = 0
def check(name, ok, val=""):
    global fails
    print(("CHECK %s OK %s" if ok else "CHECK %s FAIL %s") % (name, val))
    fails += 0 if ok else 1

tmp = tempfile.mkdtemp(prefix="pw428_")
ENV = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
def sh(cmd, **env):
    try:
        r = subprocess.run(cmd, cwd=TREE, env=dict(ENV, **env), capture_output=True, text=True, timeout=300)
    except (FileNotFoundError, PermissionError) as e:
        return 127, str(e)
    return r.returncode, r.stdout + r.stderr

sh(["godot", "--headless", "--path", TREE, "--import"])
fresh = os.path.join(tmp, "fresh.json")
sh(["godot", "--headless", "--path", TREE, "--script", "res://tools/export_modules.gd", "--", fresh])
cur = json.load(open(fresh))
def variant(name, change):
    d = json.loads(json.dumps(cur))
    change(d["modules"])
    p = os.path.join(tmp, name + ".json")
    json.dump(d, open(p, "w"))
    return p
missing = variant("missing", lambda m: (m.pop("field"), m.pop("watermill")))
changed = variant("changed", lambda m: m["field"].update(height=0.12))   # T406-Fall: kein Modul fehlt, nur der Inhalt ist alt
extra = variant("extra", lambda m: m.update(geisterteil=m["field"]))

# --- Release-Bremse (Attrappen-Export, Kopie von project.godot)
exp = os.path.join(tmp, "export")
for f in ["linux/ProcWorld.x86_64", "linux/start.sh", "windows/ProcWorld.exe", "windows/ProcWorld-Start.bat", "windows/ProcWorld-OpenGL.bat", "mac/ProcWorld.zip"]:
    os.makedirs(os.path.dirname(os.path.join(exp, f)), exist_ok=True)
    p = os.path.join(exp, f)
    if f.endswith(".zip"):
        import zipfile
        with zipfile.ZipFile(p, "w") as z: z.writestr("a", "b")
    else:
        open(p, "wb").write(b"x" * 100)
proj = os.path.join(tmp, "project.godot")
shutil.copy(os.path.join(TREE, "project.godot"), proj)
before = open(proj).read()
def release(catalog, mode):
    out = tempfile.mkdtemp(dir=tmp)
    rc, o = sh([os.path.join(TREE, "tools/release.sh"), mode, "--no-export", "--out", out], PW_PROJECT=proj, PW_EXPORT_DIR=exp, PW_MODULES=catalog)
    return rc, o, os.path.exists(os.path.join(out, "latest.json"))
for label, path, ids in [("zwei Module fehlen", missing, ["field", "watermill"]), ("nur Inhalt veraltet", changed, ["field"]), ("Hub kennt ein Teil zu viel", extra, ["geisterteil"])]:
    rc, o, made = release(path, "--no-gh")
    check("Release, %s: Abbruch mit den Namen, nichts gebaut, Version unveraendert" % label,
          rc != 0 and all(i in o for i in ids) and not made and open(proj).read() == before, "rc=%d, latest.json %s, Namen %s" % (rc, made, [i for i in ids if i in o]))
    shutil.copy(os.path.join(TREE, "project.godot"), proj)
rc, o, made = release(fresh, "--dry-run")
check("Release mit aktuellem Katalog laeuft durch", rc == 0 and made, "rc=%d %s" % (rc, o.strip()[-120:]))

# --- Waechter
rc, o = sh([os.path.join(TREE, "tools/catalog_watch.sh"), fresh])
check("Waechter, aktuell: still, rc 0", rc == 0 and o.strip() == "", "rc=%d '%s'" % (rc, o.strip()[:120]))
rc, o = sh([os.path.join(TREE, "tools/catalog_watch.sh"), fresh, missing])
check("Waechter, ein Katalog veraltet (der zweite): meldet rot mit Namen", rc == 1 and "KATALOG ROT" in o and "field" in o and missing in o, "rc=%d" % rc)

# --- deploy_hub.sh mit Hub-Attrappe
opt = os.path.join(tmp, "opt"); os.makedirs(opt)
dest = os.path.join(opt, "modules.json")
pidfile = os.path.join(tmp, "hub.pid")
restart = os.path.join(tmp, "restart.sh")
open(restart, "w").write('#!/bin/sh\nkill "$(cat %s)" 2>/dev/null\nsetsid sleep 600 >/dev/null 2>&1 < /dev/null &\necho $! > %s\n' % (pidfile, pidfile))
os.chmod(restart, 0o755)
def pid():
    return int(open(pidfile).read())
def alive(p):
    try:
        return open("/proc/%d/stat" % p).read().split(") ")[1][0] != "Z"
    except FileNotFoundError:
        return False
subprocess.run([restart.replace(restart, "/bin/sh"), "-c", "setsid sleep 600 >/dev/null 2>&1 < /dev/null & echo $! > %s" % pidfile], check=True)
shutil.copy(changed, dest)   # beim "Hub" liegt der alte Stand
old = open(dest).read()
def deploy(src):
    return sh([os.path.join(TREE, "tools/deploy_hub.sh")], PW_HUB_SRC=src, PW_HUB_DIR=opt, PW_HUB_RESTART=restart)
try:
    p0 = pid()
    rc, o = deploy(missing)
    time.sleep(0.3)
    check("deploy_hub bei rotem Check: Hub laeuft weiter (PID gleich), nichts kopiert", rc not in (0, 127) and pid() == p0 and alive(p0) and open(dest).read() == old, "rc=%d, PID %d -> %d" % (rc, p0, pid()))
    rc, o = deploy(fresh)
    time.sleep(0.3)
    check("deploy_hub bei gruenem Check: Datei beim Hub aktuell, Hub neu gestartet", rc == 0 and open(dest).read() == open(fresh).read() and pid() != p0 and alive(pid()) and not alive(p0), "rc=%d, PID %d -> %d" % (rc, p0, pid()))
finally:
    if alive(pid()):
        os.kill(pid(), 9)
    shutil.rmtree(tmp, ignore_errors=True)
print("CATALOG-GUARD %s (%d FAIL)" % ("OK" if fails == 0 else "ROT", fails))
sys.exit(1 if fails else 0)
