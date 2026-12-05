#!/usr/bin/env python3
"""T157: Vollstaendigkeit des Spickzettels, maschinell. Liest ui/cheat_sheet.gd (KEYS, MESSAGES, Haken) und vergleicht mit scripts/*.gd:
 1. jedes behandelte KEY_* steht in KEYS ("codes"),
 2. jede feste Meldung (notice.emit / _toast / flash / message / reason / announce) wird von einem MESSAGES-Eintrag gedeckt ("match" ist ein fester Textteil der Meldung
    oder die Meldung selbst),
 3. beide Haken (hud_hints, find_banner) stehen in der Tafel; die HUD-Zeile `_hint.visible` wird nur ueber PlayerSettings gesetzt; das Hinweis-Band liest find_banner.
Exit 1 und je eine FAIL-Zeile mit dem fehlenden Eintrag. Aufruf: tools/cheat_sheet_check.py [Projektwurzel]"""
import glob
import re
import sys
from pathlib import Path

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
sheet = (root / "ui" / "cheat_sheet.gd").read_text()
fails = 0


def check(name, ok, info=""):
    global fails
    print("CHECK %s %s %s" % (name, "OK  " if ok else "FAIL", info))
    fails += 0 if ok else 1


def strip_comments(src):
    out = []
    for line in src.split("\n"):
        in_str = False
        cut = len(line)
        i = 0
        while i < len(line):
            c = line[i]
            if c == '"' and (i == 0 or line[i - 1] != "\\"):
                in_str = not in_str
            elif c == "#" and not in_str:
                cut = i
                break
            i += 1
        out.append(line[:cut])
    return "\n".join(out)


# --- Tafel einlesen ---
keys_block = sheet[sheet.index("const KEYS"):sheet.index("const SCREEN")]
sheet_codes = set(re.findall(r'"(KEY_[A-Z0-9_]+)"', keys_block))
msg_block = sheet[sheet.index("const MESSAGES"):sheet.index("const TICK_HUD")]
matches = [m.replace('\\"', '"') for m in re.findall(r'"match": "((?:[^"\\]|\\.)*)"', msg_block)]

# --- 1. Tasten ---
used = {}
for f in sorted(glob.glob(str(root / "scripts" / "*.gd"))):
    src = strip_comments(Path(f).read_text())
    consts = set(re.findall(r"const (KEY_[A-Z0-9_]+)\s*:?=", src))
    for tok in set(re.findall(r"\b(KEY_[A-Z0-9_]+)\b", src)):
        if tok in consts:
            continue   # eigene Konstante, keine Taste (z. B. gathering.gd KEY_Q / KEY_OFF)
        used.setdefault(tok, []).append(Path(f).name)
missing_keys = sorted(t for t in used if t not in sheet_codes)
for t in missing_keys:
    check("Taste %s (behandelt in %s) steht in der Tafel" % (t, ", ".join(sorted(set(used[t])))), False, "FEHLT in ui/cheat_sheet.gd KEYS")
check("alle %d behandelten Tasten stehen in der Tafel" % len(used), not missing_keys, "%d Tasten, %d in der Tafel" % (len(used), len(sheet_codes)))

# --- 2. Meldungen ---
pats = [r'(?:notice\.emit|_toast|flash|ui\.flash)\("((?:[^"\\]|\\.)+)"', r'\bmessage = "((?:[^"\\]|\\.)+)"', r'\["message"\] = "((?:[^"\\]|\\.)+)"',
        r'"reason": "((?:[^"\\]|\\.)+)"', r'\["reason"\] = "((?:[^"\\]|\\.)+)"', r'\bmsg = "((?:[^"\\]|\\.)+)"', r'announce\("[^"]*",\s*"((?:[^"\\]|\\.)+)"']
msgs = {}
for f in sorted(glob.glob(str(root / "scripts" / "*.gd")) + glob.glob(str(root / "data" / "*.gd")) + glob.glob(str(root / "ui" / "*.gd"))):
    src = strip_comments(Path(f).read_text())
    for p in pats:
        for m in re.finditer(p, src):
            t = m.group(1)
            if len(t) >= 4:
                msgs.setdefault(t, set()).add(Path(f).name)


def covered(t):
    for m in matches:
        if m == t or (len(m) >= 2 and re.sub(r"%[-0-9.]*[sdf]", "\0", m) != "" and m in t):
            return True
    return False


missing_msgs = sorted(t for t in msgs if not covered(t))
for t in missing_msgs:
    check("Meldung '%s' (%s) ist in der Tafel erklaert" % (t, ", ".join(sorted(msgs[t]))), False, "FEHLT: MESSAGES braucht einen Eintrag mit passendem match")
check("alle %d festen Meldungen sind in der Tafel erklaert" % len(msgs), not missing_msgs, "%d Meldungen, %d Eintraege" % (len(msgs), len(matches)))

# --- 3. Haken ---
check("Haken 'Tasten-Hinweise im HUD' steht in der Tafel", 'TICK_HUD := "Tasten-Hinweise im HUD"' in sheet and "TICK_HUD" in sheet[sheet.index("func _build"):], "")
check("Haken 'Funde melden' steht in der Tafel", 'TICK_FINDS := "Funde melden"' in sheet and "TICK_FINDS" in sheet[sheet.index("func _build"):], "")
# T260: die Haken entstehen ueber _tick(..., "<schluessel>", ...), das PlayerSettings.set_bool(key, on) schreibt (Wirkung prueft der Godot-Teil)
def writes(k):
    return ('set_bool("%s"' % k) in sheet or (re.search(r'_tick\([^)]*"%s"' % k, sheet) is not None and "PlayerSettings.set_bool(key, on)" in sheet)
check("Tafel schreibt beide Einstellungen (hud_hints, find_banner)", writes("hud_hints") and writes("find_banner"), "")
gui = strip_comments((root / "scripts" / "game_ui.gd").read_text())
hint_lines = [l.strip() for l in gui.split("\n") if "_hint.visible" in l]
bad = [l for l in hint_lines if "PlayerSettings.get_bool(\"hud_hints\")" not in l]
check("HUD-Zeile oben rechts: _hint.visible wird nur aus der Einstellung gesetzt (nie fest)", len(hint_lines) >= 2 and not bad, "%d Zuweisungen, feste: %s" % (len(hint_lines), bad))
fb = strip_comments((root / "scripts" / "finds_banner.gd").read_text())
check("Hinweis-Band liest die Einstellung find_banner (beim Melden und waehrend der Anzeige)", fb.count('PlayerSettings.get_bool("find_banner")') >= 2, "")
print("ZUSAMMENFASSUNG %d Fehler" % fails)
sys.exit(1 if fails else 0)
