#!/usr/bin/env python3
"""T408: Nachzug nach dem Wiederverbinden gegen einen ECHTEN Hub (Wegwerf-Daten, 127.0.0.1). Steuert tools/resync_check.gd (Client baut offline),
startet/stoppt den Hub und zaehlt am Hub nach: alle uebernommenen Module stehen dort, fuer jedes nicht uebernommene gibt es genau eine Log-Zeile
(Client: "RESYNC abgelehnt", Hub: "Modul abgelehnt") mit Grund und Position, 0 stumme Verluste. Exit 1 bei FAIL.
Aufruf: tools/hub_resync_check.py [--srv /pfad/procworld-server] [--port 18808] [--project .]"""
import argparse
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument("--srv", default=os.environ.get("SRV", "/root/Projekte/procworld-server"))
ap.add_argument("--port", type=int, default=int(os.environ.get("PORT", "18808")))
ap.add_argument("--project", default=str(Path(__file__).resolve().parent.parent))
ap.add_argument("--timeout", type=float, default=200.0)
a = ap.parse_args()

fails = 0


def check(name, ok, value=""):
    global fails
    print("CHECK %s %s %s" % (name, "OK" if ok else "FAIL", value), flush=True)
    if not ok:
        fails += 1


D = Path(tempfile.mkdtemp(prefix="t408_"))
S = D / "sync"
(S).mkdir()
(D / "data").mkdir()
(D / "ua").mkdir()
hub_log = D / "hub.log"
client_log = D / "client.log"
hub = None
client = None
START = time.time()


def start_hub():
    global hub
    env = dict(os.environ, PW_BIND="127.0.0.1", PW_HUB_PORT=str(a.port), PW_DATA=str(D / "data"), WORLD_testwelt="test")
    hub = subprocess.Popen([sys.executable, str(Path(a.srv) / "hub.py")], env=env, stderr=open(hub_log, "ab"), stdout=subprocess.DEVNULL)
    for _ in range(50):
        try:
            socket.create_connection(("127.0.0.1", a.port), timeout=0.3).close()
            return
        except OSError:
            time.sleep(0.2)
    raise SystemExit("Hub startet nicht")


def stop_hub():
    global hub
    if hub is not None:
        hub.terminate()
        try:
            hub.wait(10)
        except subprocess.TimeoutExpired:
            hub.kill()
        hub = None


def wait_mark(name, timeout=120):
    t0 = time.time()
    while not (S / name).exists():
        if client.poll() is not None and not (S / name).exists():
            fail("Client endete vor %s" % name)
        if time.time() - t0 > timeout:
            fail("Zeitueberschreitung bei %s" % name)
        time.sleep(0.1)
    time.sleep(0.05)
    return (S / name).read_text()


def fail(msg):
    print("RESYNC-FEHLER: %s" % msg)
    print("--- Client ---")
    print("\n".join(client_log.read_text(errors="replace").splitlines()[-25:]) if client_log.exists() else "")
    print("--- Hub ---")
    print("\n".join(hub_log.read_text(errors="replace").splitlines()[-10:]) if hub_log.exists() else "")
    cleanup()
    sys.exit(1)


def cleanup():
    stop_hub()
    if client is not None and client.poll() is None:
        client.terminate()


def hub_modules():
    """Modulliste des Hubs wie ein frisch beitretender Client sie sieht (welcome)."""
    s = socket.create_connection(("127.0.0.1", a.port), timeout=5)
    s.sendall((json.dumps({"t": "join", "name": "Zoe", "welt": "testwelt", "passwort": "test", "protocol": 1}) + "\n").encode())
    f = s.makefile("rb")
    w = json.loads(f.readline())
    s.close()
    if w.get("t") != "welcome":
        fail("Zoe abgelehnt: %s" % w)
    return w["modules"]


def hub_lines():
    return [l for l in hub_log.read_text(errors="replace").splitlines() if "Modul abgelehnt" in l]


def cycle_down(tag):
    stop_hub()
    (S / ("hub_down_" + tag)).write_text("1")


def cycle_up(tag):
    start_hub()
    (S / ("hub_back_" + tag)).write_text("1")


start_hub()
env = dict(os.environ, XDG_DATA_HOME=str(D / "ua"), GODOT_SILENCE_ROOT_WARNING="1")
cmd = ["godot", "--headless", "--path", a.project, "--audio-driver", "Dummy",
       "--script", "res://tools/resync_check.gd", "--", "--seed", "1337", "--hub", "127.0.0.1:%d" % a.port, "--join-welt", "testwelt",
       "--join-pw", "test", "--join-name", "Anna", "--sync", str(S)]
client = subprocess.Popen(cmd, cwd=a.project, env=env, stdout=open(client_log, "wb"), stderr=subprocess.STDOUT)

# ---- Runde A
wait_mark("a_ready")
check("Hub vor dem Versuch leer (0 Module)", len(hub_modules()) == 0, "%d" % len(hub_modules()))
cycle_down("a")
off = json.loads(wait_mark("a_offline"))
n_off = int(off["offline_total"])
cycle_up("a")
rep = wait_mark("a_done", 90)
mods = hub_modules()
mine = [m for m in mods if str(m.get("by", "")).startswith("Anna#")]
by_id = {}
for m in mine:
    by_id[m["id"]] = by_id.get(m["id"], 0) + 1
rej_hub = hub_lines()
log = client_log.read_text(errors="replace")
rej_cli = [l for l in log.splitlines() if l.startswith("RESYNC abgelehnt")]
print("METRIC Hub nach Nachzug A: %s, Hub-Ablehnungen %d, Client-Logzeilen %d" % (by_id, len(rej_hub), len(rej_cli)))
check("Zaehlung: alle uebernommenen Module stehen auf dem Hub (16 von 20: 5 Boeden, 5 Waende, 5 Decken, 1 Boden auf Boden)",
      len(mine) == 16 and by_id.get("floor") == 6 and by_id.get("wall") == 5 and by_id.get("ceiling") == 5, str(by_id))
check("Traeger-Reihenfolge: 5 von 5 Waenden auf Boeden und 5 von 5 Decken auf Waenden uebernommen (Decken standen im Journal VOR den Waenden)",
      by_id.get("wall") == 5 and by_id.get("ceiling") == 5, "Waende %s, Decken %s" % (by_id.get("wall"), by_id.get("ceiling")))
check("Keine stummen Verluste: %d offline = %d auf dem Hub + %d Client-Logzeilen" % (n_off, len(mine), len(rej_cli)),
      len(mine) + len(rej_cli) == n_off, "%d + %d = %d von %d" % (len(mine), len(rej_cli), len(mine) + len(rej_cli), n_off))
want = {"t408_gibtsnicht": "unbekannte id", "floor": None}
reasons = sorted(re.findall(r"Grund=(.*)$", l)[0] for l in rej_cli)
check("Jede Ablehnung genau EINE Client-Logzeile mit uid, id, Position und Grund (ohne Halt, im Wasser, Platz belegt, unbekannte id)",
      reasons == sorted(["ohne Halt", "im Wasser", "Platz belegt", "unbekannte id"]) and all(re.search(r"uid=\S+ id=\S+ pos=\(-?[\d.]+, -?[\d.]+, -?[\d.]+\)", l) for l in rej_cli), "; ".join(reasons))
ids = sorted(re.findall(r" uid=(\S+) ", l)[0] for l in rej_cli)
check("Keine Doppelmeldung: jede Ablehnung hat eine eigene uid", len(set(ids)) == len(ids) == 4, str(ids))
check("Hub-Log: jede Hub-Ablehnung (ohne Halt, Platz belegt, unbekannte id) mit Grund im Log (3 Zeilen; 'im Wasser' prueft der Client vor dem Senden)",
      len(rej_hub) == 3 and all("Grund=" in l and "pos=" in l for l in rej_hub), "%d Zeilen" % len(rej_hub))
check("Material: der Nachzug meldet einmal (Chat-Notiz 'Offline-Bauten') und nicht je Modul", len([l for l in log.splitlines() if "RESYNC Bilanz" in l]) >= 1, "")
mA = re.search(r"Nachzug A: (\d+) Module in (\d+) ms", log)
print("METRIC Nachzug A: %s ms" % (mA.group(2) if mA else "?"))

# ---- Runde B: zweiter Nachzug
n_before = len(mods)
cycle_down("b")
wait_mark("b_offline")
cycle_up("b")
wait_mark("b_done", 90)
mods_b = hub_modules()
check("Zweiter Nachzug: Hub hat danach dieselben Module (keine Doppelten, %d -> %d)" % (n_before, len(mods_b)), len(mods_b) == n_before, "")
# ---- Runde C: 48 Module
cycle_down("c")
wait_mark("c_offline")
cycle_up("c")
wait_mark("c_done", 90)
mods_c = hub_modules()
check("48 Module offline: alle 48 uebernommen (Hub %d -> %d)" % (len(mods_b), len(mods_c)), len(mods_c) == len(mods_b) + 48, "")
(S / "all_done").write_text("1")
try:
    client.wait(60)
except subprocess.TimeoutExpired:
    client.kill()
log = client_log.read_text(errors="replace")
for l in log.splitlines():
    if l.startswith(("CHECK", "METRIC", "RESYNC")):
        print(l[:300])
rc = client.returncode
check("Client-Pruefung (resync_check.gd) ohne FAIL und ohne Skriptfehler", rc == 0 and "FAIL" not in "\n".join(l for l in log.splitlines() if l.startswith("CHECK")) and "SCRIPT ERROR" not in log, "Exit %s" % rc)
check("Hub-Log ohne Traceback", "Traceback" not in hub_log.read_text(errors="replace"), "")
stop_hub()
print("Dauer %.0f s" % (time.time() - START))
shutil.rmtree(D, ignore_errors=True)
if fails:
    print("RESYNC ROT (%d)" % fails)
    sys.exit(1)
print("RESYNC OK")
