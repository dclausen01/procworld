#!/usr/bin/env python3
"""T253: Abnahme Release-Pakete. Aufruf: tools/release_pack_check.py [--old PFAD_ODER_REF]   (Exit 1 bei FAIL)
Ohne --old: nur der aktuelle Stand. Mit --old b2921 (Git-Ref) oder einem Pfad: derselbe Ablauf gegen den alten Stand, Ergebnis als Gegenprobe
(der alte Stand MUSS dort rot sein: doppelte Namen, 0 .bat im Release, kein Auspacken).
Teile: (1) release.sh --dry-run --no-export auf Attrappen-Export, (2) Grenzfall Starter fehlt im Export, (3) Updater-Pruefstand mit lokalem
HTTP-Server: Windows-ZIP und Linux-tar.gz laden, pruefen, auspacken; Starter echt ausfuehren (start.sh mit bash, ProcWorld-Start.bat mit wine cmd),
(4) falsche Pruefsumme und (5) Grenzfall nur ein Starter falsch: nichts ersetzt; Spielstand unveraendert."""
import hashlib, json, os, re, shutil, subprocess, sys, tarfile, tempfile, threading, time, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def sha(b): return hashlib.sha256(b).hexdigest()

FILES = {}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        b = FILES.get(self.path)
        if b is None:
            self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers()
        try: self.wfile.write(b)
        except Exception: pass
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); PORT = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{PORT}"

def run_suite(tree, label, tmp):
    """Alle Teile gegen den Stand in `tree`. Rueckgabe: Liste (name, ok, wert)."""
    res = []
    def check(name, ok, val=""):
        res.append((name, bool(ok), str(val)))
        print(("CHECK [%s] %s OK %s" if ok else "CHECK [%s] %s FAIL %s") % (label, name, val))
    def godot(args, env=None, timeout=120):
        e = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", **(env or {}))
        p = subprocess.run(["timeout", str(timeout), "godot", "--headless", "--path", tree, "--audio-driver", "Dummy"] + args, capture_output=True, text=True, env=e)
        out = p.stdout + p.stderr
        return {m.group(1): m.group(2) for m in re.finditer(r"^R (\w+)=(.*)$", out, re.M)}, out
    godot(["--import"], timeout=180)

    # --- (1) Trockenlauf ---------------------------------------------------------------------------
    exp = os.path.join(tmp, "export"); outd = os.path.join(tmp, "rel")
    prog = {"linux/ProcWorld.x86_64": b"#!/bin/sh\necho BUILD 2925 linux\n", "windows/ProcWorld.exe": os.urandom(7000) + b"EXE2925",
            "mac/ProcWorld.zip": os.urandom(3000)}
    for k, v in prog.items():
        os.makedirs(os.path.dirname(os.path.join(exp, k)), exist_ok=True); open(os.path.join(exp, k), "wb").write(v)
    # Starter so, wie export.sh sie neben die Programme legt (aus dem gleichen Stand)
    shutil.copy(os.path.join(tree, "tools/start/start.sh"), os.path.join(exp, "linux/start.sh"))
    bat = open(os.path.join(tree, "tools/start/ProcWorld-Start.bat"), "rb").read().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    open(os.path.join(exp, "windows/ProcWorld-Start.bat"), "wb").write(bat)
    open(os.path.join(exp, "windows/ProcWorld-OpenGL.bat"), "wb").write(b"@echo off\r\nrem OpenGL 2925\r\nstart \"\" ProcWorld.exe --rendering-driver opengl3 %*\r\n")
    proj = os.path.join(tmp, "project.godot"); shutil.copy(os.path.join(tree, "project.godot"), proj)
    build = int(re.search(r"^config/build=(\d+)", open(proj).read(), re.M).group(1)) + 1
    renv = dict(os.environ, PW_PROJECT=proj, PW_EXPORT_DIR=exp)
    r = subprocess.run(["timeout", "120", os.path.join(tree, "tools/release.sh"), "--dry-run", "--no-export", "--notes", "Probe", "--out", outd],
                       env=renv, capture_output=True, text=True, cwd=tree)
    print("INFO [%s] release.sh rc=%d: %s" % (label, r.returncode, (r.stdout + r.stderr).strip().replace("\n", " / ")[:400]))
    lj = json.load(open(os.path.join(outd, "latest.json"))) if os.path.exists(os.path.join(outd, "latest.json")) else {"files": {}}
    names = {p: f["url"].rsplit("/", 1)[1] for p, f in lj["files"].items()}
    print("METRIC [%s] Asset-Namen %s" % (label, names))
    want = {"windows": f"ProcWorld-{build}-windows.zip", "linux": f"ProcWorld-{build}-linux.tar.gz", "mac": f"ProcWorld-{build}-mac.zip"}
    check("Trockenlauf rc=0, latest.json mit drei Eintraegen und den neuen Namen", r.returncode == 0 and names == want, names)
    dup = {n: n.count("ProcWorld") for n in names.values()}
    check("kein Name doppelt: 'ProcWorld' genau einmal je Asset", len(dup) == 3 and all(v == 1 for v in dup.values()) and len(set(names.values())) == 3, dup)
    ok = len(lj["files"]) == 3
    for p, f in lj["files"].items():
        path = os.path.join(outd, names[p])
        ok &= os.path.exists(path) and f["sha256"] == sha(open(path, "rb").read()) and f["size"] == os.path.getsize(path) \
              and f["url"].startswith(f"https://github.com/dclausen01/procworld/releases/download/b{build}/")
    check("Pruefsumme und Groesse je Eintrag stimmen mit der Datei", ok)
    zipn = os.path.join(outd, names.get("windows", "-")); tarn = os.path.join(outd, names.get("linux", "-"))
    zin = sorted(zipfile.ZipFile(zipn).namelist()) if zipn.endswith(".zip") and os.path.exists(zipn) else []
    tin = sorted(tarfile.open(tarn).getnames()) if tarn.endswith(".tar.gz") and os.path.exists(tarn) else []
    print("METRIC [%s] Windows-ZIP %s, Linux-tar %s" % (label, zin, tin))
    check("Windows-ZIP enthaelt 3 Dateien (exe + 2 bat)", zin == sorted(["ProcWorld.exe", "ProcWorld-Start.bat", "ProcWorld-OpenGL.bat"]), zin)
    check("Linux-tar.gz enthaelt 2 Dateien (x86_64 + start.sh)", tin == sorted(["ProcWorld.x86_64", "start.sh"]), tin)
    nbat = sum(1 for n in names.values() if n.endswith(".bat")) + sum(1 for n in zin if n.endswith(".bat"))
    check("Starter im Release: 2 .bat (im ZIP)", nbat == 2, nbat)
    if tin:
        mode = {m.name: m.mode for m in tarfile.open(tarn).getmembers()}
        check("tar.gz: Programm und start.sh ausfuehrbar", all(mode[n] & 0o111 for n in tin), {k: oct(v) for k, v in mode.items()})
    else:
        check("tar.gz: Programm und start.sh ausfuehrbar", False, "kein tar.gz")

    # --- (2) Grenzfall: ein Starter fehlt im Export -> kein Release ------------------------------------
    os.rename(os.path.join(exp, "windows/ProcWorld-OpenGL.bat"), os.path.join(tmp, "gl.bat"))
    outd2 = os.path.join(tmp, "rel2")
    r2 = subprocess.run(["timeout", "120", os.path.join(tree, "tools/release.sh"), "--dry-run", "--no-export", "--out", outd2], env=renv, capture_output=True, text=True, cwd=tree)
    os.rename(os.path.join(tmp, "gl.bat"), os.path.join(exp, "windows/ProcWorld-OpenGL.bat"))
    check("Grenzfall: ProcWorld-OpenGL.bat fehlt im Export -> release.sh bricht ab (rc != 0, keine latest.json)",
          r2.returncode != 0 and not os.path.exists(os.path.join(outd2, "latest.json")), "rc=%d %s" % (r2.returncode, (r2.stdout + r2.stderr).strip()[-80:]))

    # --- (3) Updater-Pruefstand ------------------------------------------------------------------------
    def serve(lj_files, bad=False):
        j = {"build": 2925, "version": "0.2.0", "notes": "Pakete", "min_protocol": 1, "files": {}}
        for p, (name, data) in lj_files.items():
            FILES["/dl/" + name] = data
            j["files"][p] = {"url": BASE + "/dl/" + name, "sha256": ("0" * 64) if bad else sha(data), "size": len(data)}
        FILES["/latest.json"] = json.dumps(j).encode()
    def game_dir(plat):
        d = tempfile.mkdtemp(prefix="g_%s_" % plat, dir=tmp)
        user = os.path.join(d, "user"); os.makedirs(user); open(os.path.join(user, "savegame.json"), "w").write('{"x":3.25}')
        if plat == "windows":
            open(os.path.join(d, "ProcWorld.exe"), "wb").write(b"EXE2920")
            open(os.path.join(d, "ProcWorld-OpenGL.bat"), "wb").write(b"@echo off\r\nrem OpenGL 2920\r\n")
            open(os.path.join(d, "ProcWorld-Start.bat"), "wb").write(bat)   # wie export.sh: CRLF
            target = os.path.join(d, "ProcWorld.exe")
        else:
            open(os.path.join(d, "ProcWorld.x86_64"), "wb").write(b"#!/bin/sh\necho BUILD 2920 linux\n"); os.chmod(os.path.join(d, "ProcWorld.x86_64"), 0o755)
            shutil.copy(os.path.join(tree, "tools/start/start.sh"), os.path.join(d, "start.sh"))
            target = os.path.join(d, "ProcWorld.x86_64")
        return d, target, sha(open(os.path.join(user, "savegame.json"), "rb").read())
    def save_same(d, h0): return sha(open(os.path.join(d, "user", "savegame.json"), "rb").read()) == h0
    def download(plat, target):
        return godot(["--script", "res://tools/updater_check.gd", "--", "download"],
                     {"PW_UPDATE_URL": BASE + "/latest.json", "PW_UPDATE_TARGET": target, "PW_UPDATE_PLATFORM": plat})
    def run_bat(d):
        # wine bringt nur einen leeren certutil mit: Attrappe im Spielordner (cmd sucht zuerst dort) gibt das echte certutil-Format aus
        # (Kopfzeile, Hash, Schlusszeile); den Hash liest sie aus <Datei>.realsha, das die Pruefung mit sha256 der Datei anlegt.
        for n in os.listdir(d):
            if n.endswith(".new"):
                open(os.path.join(d, n + ".realsha"), "w").write(sha(open(os.path.join(d, n), "rb").read()) + "\r\n")   # certutil: Hash auf eigener Zeile
        open(os.path.join(d, "certutil.bat"), "wb").write(b"@echo off\r\necho SHA256-Hash von %~2:\r\ntype \"%~2.realsha\"\r\necho CertUtil: -hashfile-Befehl wurde erfolgreich ausgefuehrt.\r\n")
        e = dict(os.environ, WINEDEBUG="-all", WINEPREFIX=os.path.join(tmp, "wine"))
        p = subprocess.run(["timeout", "180", "xvfb-run", "-a", "wine", "cmd", "/c", "ProcWorld-Start.bat"], cwd=d, capture_output=True, text=True, env=e, input="\n")
        o = p.stdout + p.stderr
        if os.environ.get("T253_DEBUG"): print("DEBUG wine:", o)
        return o

    # Windows-ZIP
    zbytes = open(zipn, "rb").read() if zin else b""
    d, target, h0 = game_dir("windows")
    serve({"windows": (names.get("windows", "x.zip"), zbytes)})
    rr, out = download("windows", target)
    have = sorted(n for n in os.listdir(d) if n.endswith(".new") or n.endswith(".new.sha256"))
    print("METRIC [%s] Windows nach dem Laden: Zustand %s '%s', Dateien %s" % (label, rr.get("dl_state"), rr.get("dl_msg"), have))
    check("Windows: ZIP geladen und geprueft, ausgepackt zu exe/Start/OpenGL .new mit Pruefdatei, Programm selbst unberuehrt",
          rr.get("dl_state") == "ready" and have == sorted([f"{n}.new" for n in ["ProcWorld.exe", "ProcWorld-Start.bat", "ProcWorld-OpenGL.bat"]] + [f"{n}.new.sha256" for n in ["ProcWorld.exe", "ProcWorld-Start.bat", "ProcWorld-OpenGL.bat"]])
          and open(target, "rb").read() == b"EXE2920", have)
    o = run_bat(d)
    exe_new = open(target, "rb").read() == prog["windows/ProcWorld.exe"]
    gl_new = b"OpenGL 2925" in open(os.path.join(d, "ProcWorld-OpenGL.bat"), "rb").read()
    st_new = open(os.path.join(d, "ProcWorld-Start.bat"), "rb").read() == zipfile.ZipFile(zipn).read("ProcWorld-Start.bat") if zin else False
    left = [n for n in os.listdir(d) if n.endswith(".new")]
    print("METRIC [%s] Windows nach ProcWorld-Start.bat (wine): exe neu %s, OpenGL.bat neu %s, Start.bat neu %s, .bak %s, uebrig %s, Ausgabe '%s'" % (
        label, exe_new, gl_new, st_new, os.path.exists(target + ".bak"), left, o.strip().replace("\n", " / ")[-160:]))
    check("Windows-Starter ersetzt exe UND beide Starter, alte exe als .bak, keine .new uebrig", exe_new and gl_new and st_new and open(target + ".bak", "rb").read() == b"EXE2920" and not left)
    check("Windows: Spielstand unveraendert", save_same(d, h0))

    # Linux-tar.gz
    tbytes = open(tarn, "rb").read() if tin else b""
    d, target, h0 = game_dir("linux")
    serve({"linux": (names.get("linux", "x.tar.gz"), tbytes)})
    rr, out = download("linux", target)
    have = sorted(n for n in os.listdir(d) if n.endswith(".new"))
    p = subprocess.run(["timeout", "30", os.path.join(d, "start.sh")], capture_output=True, text=True)
    o = p.stdout + p.stderr
    st_new = open(os.path.join(d, "start.sh"), "rb").read() == open(os.path.join(exp, "linux/start.sh"), "rb").read()
    print("METRIC [%s] Linux: Zustand %s, .new %s, start.sh -> '%s'" % (label, rr.get("dl_state"), have, o.strip().replace("\n", " / ")[-160:]))
    check("Linux: tar.gz geladen, ausgepackt, start.sh ersetzt Programm (BUILD 2925) und sich selbst, .bak = alt",
          rr.get("dl_state") == "ready" and "BUILD 2925 linux" in o and st_new and os.access(os.path.join(d, "start.sh"), os.X_OK)
          and b"BUILD 2920" in open(target + ".bak", "rb").read() and not [n for n in os.listdir(d) if n.endswith(".new")])
    check("Linux: Spielstand unveraendert", save_same(d, h0))

    # --- (4) falsche Pruefsumme des ZIP: nichts ausgepackt, nichts ersetzt ---------------------------------
    d, target, h0 = game_dir("windows")
    serve({"windows": (names.get("windows", "x.zip"), zbytes)}, bad=True)
    rr, out = download("windows", target)
    members = [n for n in os.listdir(d) if n in ("ProcWorld.exe.new", "ProcWorld-Start.bat.new", "ProcWorld-OpenGL.bat.new")]
    o = run_bat(d)
    print("METRIC [%s] falsche ZIP-Pruefsumme: Zustand %s '%s', ausgepackt %s" % (label, rr.get("dl_state"), rr.get("dl_msg"), members))
    check("falsche Pruefsumme des ZIP: Meldung nennt Pruefsumme, 0 Dateien ausgepackt, exe und Starter unveraendert",
          rr.get("dl_state") == "error" and "Pruefsumme" in rr.get("dl_msg", "") and not members and open(target, "rb").read() == b"EXE2920"
          and b"OpenGL 2920" in open(os.path.join(d, "ProcWorld-OpenGL.bat"), "rb").read() and save_same(d, h0))

    # --- (5) Grenzfall: nur die Pruefdatei des OpenGL-Starters passt nicht -> der Starter ersetzt GAR NICHTS -----
    d, target, h0 = game_dir("windows")
    serve({"windows": (names.get("windows", "x.zip"), zbytes)})
    rr, out = download("windows", target)
    if os.path.exists(os.path.join(d, "ProcWorld-OpenGL.bat.new.sha256")):
        open(os.path.join(d, "ProcWorld-OpenGL.bat.new.sha256"), "w").write("0" * 64 + "\n")
    o = run_bat(d)
    print("METRIC [%s] eine Starter-Pruefdatei falsch: Ausgabe '%s'" % (label, o.strip().replace("\n", " / ")[-160:]))
    check("Grenzfall: eine Starter-Pruefsumme falsch -> weder exe noch Starter ersetzt, Meldung nennt Pruefsumme",
          rr.get("dl_state") == "ready" and open(target, "rb").read() == b"EXE2920" and b"OpenGL 2920" in open(os.path.join(d, "ProcWorld-OpenGL.bat"), "rb").read()
          and "Pruefsumme" in o and os.path.exists(os.path.join(d, "ProcWorld.exe.new")))
    d, target, h0 = game_dir("linux")
    serve({"linux": (names.get("linux", "x.tar.gz"), tbytes)})
    rr, out = download("linux", target)
    if os.path.exists(os.path.join(d, "start.sh.new.sha256")):
        open(os.path.join(d, "start.sh.new.sha256"), "w").write("0" * 64 + "\n")
    p = subprocess.run(["timeout", "30", os.path.join(d, "start.sh")], capture_output=True, text=True)
    o = p.stdout + p.stderr
    check("Grenzfall Linux: start.sh.new falsch -> Programm NICHT ersetzt (BUILD 2920 laeuft), Meldung nennt Pruefsumme",
          rr.get("dl_state") == "ready" and "BUILD 2920 linux" in o and "Pruefsumme" in o and os.path.exists(target + ".new"), o.strip().replace("\n", " / ")[-120:])
    return res

def main():
    old = None
    for a, b in zip(sys.argv, sys.argv[1:]):
        if a == "--old": old = b
    tmp = tempfile.mkdtemp(prefix="pw253_")
    try:
        os.makedirs(os.path.join(tmp, "neu"))
        res = run_suite(ROOT, "neu", os.path.join(tmp, "neu"))
        nfail = sum(1 for _, ok, _ in res if not ok)
        print("ERGEBNIS neu: %d von %d gruen" % (len(res) - nfail, len(res)))
        rc = 0 if nfail == 0 else 1
        if old:
            tree = old
            if not os.path.isdir(old):
                tree = os.path.join(tmp, "alt_src"); os.makedirs(tree)
                subprocess.run(f"git -C {ROOT} archive {old} | tar -x -C {tree}", shell=True, check=True)
            os.makedirs(os.path.join(tmp, "alt"))
            ro = run_suite(tree, "alt " + old, os.path.join(tmp, "alt"))
            ofail = sum(1 for _, ok, _ in ro if not ok)
            print("GEGENPROBE alter Stand %s: %d von %d rot" % (old, ofail, len(ro)))
            if ofail == 0:
                print("GEGENPROBE FAIL: der alte Stand ist nicht rot - die Pruefung trennt nicht"); rc = 1
        print("RELEASE-PACK OK" if rc == 0 else "RELEASE-PACK ROT")
        return rc
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

if __name__ == "__main__":
    sys.exit(main())
