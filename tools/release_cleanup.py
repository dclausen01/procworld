#!/usr/bin/env python3
"""T392: Raeumt alte Pakete im Release-Verzeichnis auf - GitHub ist das Archiv.

Behaelt die letzten KEEP Builds (Standard 3, Umgebungsvariable PW_KEEP_BUILDS), also
alle drei Pakete je Build. `latest.json` bleibt immer liegen.

Aufruf: release_cleanup.py <verzeichnis> [--keep N] [--dry] [--require-gh]

`--require-gh` loescht einen Build nur, wenn das GitHub-Release b<Build> existiert
(Standard im Release-Skript, damit nie nur die lokale Kopie uebrig bleibt).
"""
import json
import os
import re
import subprocess
import sys

PAT = re.compile(r"^ProcWorld-(\d+)-(windows\.zip|linux\.tar\.gz|mac\.zip)$")


def builds_in(out):
    found = {}
    for name in os.listdir(out):
        m = PAT.match(name)
        if m:
            found.setdefault(int(m.group(1)), []).append(name)
    return found


def gh_has(build):
    env = dict(os.environ)
    env.setdefault("GH_CONFIG_DIR", "/root/.config/gh")
    r = subprocess.run(
        ["gh", "release", "view", "b%d" % build, "-R", "dclausen01/procworld", "--json", "tagName"],
        capture_output=True, text=True, env=env,
    )
    return r.returncode == 0


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    flags = {a for a in argv[1:] if a.startswith("--")}
    if not args:
        print("AUFRÄUMEN: kein Verzeichnis angegeben")
        return 2
    out = args[0]
    keep = int(os.environ.get("PW_KEEP_BUILDS", "3"))
    if "--keep" in argv:
        keep = int(argv[argv.index("--keep") + 1])
    if not os.path.isdir(out):
        print("AUFRÄUMEN: %s ist kein Verzeichnis" % out)
        return 2
    builds = builds_in(out)
    ordered = sorted(builds, reverse=True)
    keep_b = ordered[:keep]
    doomed = ordered[keep:]
    freed = 0
    gone = 0
    kept_gh = 0
    for build in doomed:
        if "--require-gh" in flags and not gh_has(build):
            kept_gh += 1
            continue
        for name in builds[build]:
            path = os.path.join(out, name)
            try:
                size = os.path.getsize(path)
                if "--dry" not in flags:
                    os.remove(path)
                freed += size
                gone += 1
            except OSError as exc:
                print("AUFRÄUMEN FEHLER %s: %s" % (name, exc))
    print(
        "AUFGERÄUMT: %d Dateien%s, %.1f MB%s (behalten: %s%s)"
        % (
            gone,
            " (Trockenlauf)" if "--dry" in flags else "",
            freed / 1048576.0,
            "",
            ", ".join(str(b) for b in keep_b) or "-",
            ", %d Builds ohne GitHub-Release behalten" % kept_gh if kept_gh else "",
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
