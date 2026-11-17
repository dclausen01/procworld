# Kickoff M1 — für Claude Code

Lies `docs/SPEC.md` und `docs/TICKETS.md` vollständig. Arbeite dann T1 bis T4 in
dieser Reihenfolge ab, ein Ticket pro Durchgang. Reihenfolge und Abnahme stehen
in den Tickets; **wie** du sie löst, entscheidest du.

## Randbedingungen

- Godot 4.7 (`/usr/local/bin/godot`), GDScript, keine Addons, kein Netzwerk,
  keine externen Assets.
- Determinismus: gleicher `world_seed` → identisches Ergebnis.
- `docs/SPEC.md` ist verbindlich, `docs/TICKETS.md` ist der Auftrag — beide
  nicht umschreiben. Wenn ein Ticket unerreichbar ist: melden, nicht heimlich
  abschwächen.

## Abnahme

Pro Ticket: `./tools/test.sh` grün (Exit 0) und `./tools/render.sh /tmp/shots-<ticket>`
mit den PNG-Pfaden im Bericht. Neues Verhalten bekommt einen Test, der vorher
rot war. Danach ein Commit `T<n>: <was>`, nicht pushen.

## Bekannte Fallen dieser Umgebung

- Neue Skripte mit `class_name` sind erst nach `godot --headless --path . --import`
  sichtbar (machen `tools/*.sh` selbst).
- Höhen sind auf `[0, max_height_m]` normiert, der Wasserstand steht in
  `HeightField.water_level` — nie gegen 0 vergleichen.
- Headless-Rendering braucht Xvfb + Vulkan (lavapipe): den Aufruf aus
  `tools/render.sh` verwenden, nicht neu bauen.
- Bildbeschreibungen sind unzuverlässig. Visuelle Änderungen zusätzlich in
  Zahlen belegen (z. B. Pixelanteile), bevor du „sieht gut aus“ behauptest.

## Ticketziele

| Ticket | Ziel |
|---|---|
| T1 | Echte Seen in Senken statt einer globalen Wasserebene |
| T2 | Lauf-Controller, der auf der Höhenkarte steht und nicht durchfällt |
| T3 | Tag/Nacht-Zyklus, drei Tageszeiten im Render unterscheidbar |
| T4 | Bäume/Gras als MultiMesh, deterministisch verteilt |

Melde nach jedem Ticket: was gebaut, welcher Test, welche PNG-Pfade, was offen.
