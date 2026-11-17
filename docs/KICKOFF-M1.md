# Kickoff M1 — für Claude Code

Lies zuerst `docs/SPEC.md` und `docs/TICKETS.md` vollständig. Arbeite dann die
Tickets **T1 bis T4 in dieser Reihenfolge** ab, ein Ticket pro Durchgang.

## Regeln

1. **Sprache:** GDScript, Godot 4.7 (`/usr/local/bin/godot`). Tabs, typisierte
   Variablen, kurze deutsche Kommentare. Kein C#, keine Addons, kein Netzwerk.
2. **Abnahme ist Pflicht, nicht Kür.** Nach jedem Ticket:
   - `./tools/test.sh` → muss grün sein (Exit 0).
   - `./tools/render.sh /tmp/shots-<ticket>` → ein PNG pro Pose, Pfade im Bericht.
   - Wenn du einen Test für das neue Verhalten schreibst: er muss **vorher rot**
     gewesen sein (kurz zeigen), dann grün.
3. **Nicht anfassen:** `docs/SPEC.md` (verbindlich), `docs/TICKETS.md`
   (Auftrag), `scenes/world.tscn`-Struktur ohne Not.
4. **Determinismus:** gleicher `world_seed` → identisches Ergebnis. Keine
   Zufallszahlen ohne Seed.
5. **Commits:** ein Commit pro Ticket, Nachricht `T<n>: <was>`. **Nicht pushen.**
6. **Bei Unklarheit fragen**, nicht raten. Lieber ein Ticket kleiner schneiden.

## Fallen, die schon aufgetreten sind

- Neue Skripte mit `class_name` sind erst nach `godot --headless --path . --import`
  sichtbar (machen `tools/*.sh` selbst, bei eigenen Läufen daran denken).
- Höhen sind auf `[0, max_height_m]` normiert, der Wasserstand steht in
  `HeightField.water_level` — nie gegen 0 vergleichen.
- `PackedFloat32Array` hat kein `.min()/.max()`, nur `.sort()`; Extremwerte in
  einer Schleife suchen.
- Headless-Rendering braucht Xvfb + Vulkan (lavapipe) — genau der Aufruf, den
  `tools/render.sh` verwendet, nicht selbst neu bauen.
- Bildbeschreibungen lügen. Prüfe visuelle Änderungen zusätzlich in Zahlen
  (z. B. Pixelanteile), bevor du „sieht gut aus" behauptest.

## Reihenfolge und Ziel

| Ticket | Ziel in einem Satz |
|---|---|
| T1 | Echte Seen in Senken statt einer globalen Wasserebene |
| T2 | Lauf-Controller, der auf der Höhenkarte steht und nicht durchfällt |
| T3 | Tag/Nacht-Zyklus, drei Tageszeiten im Render unterscheidbar |
| T4 | Bäume/Gras als MultiMesh, deterministisch verteilt |

Melde nach jedem Ticket: was gebaut, welcher Test, welche PNG-Pfade, was offen.
