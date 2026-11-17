# Tickets — M1 "Welt, die man betreten kann"

Reihenfolge einhalten (Blocking). Jedes Ticket ist ein vollständiger Schnitt
und einzeln prüfbar. Abnahme immer über `tools/render.sh` und/oder `tools/test.sh`.

## T0 — Headless-Testrunner (zuerst, kleiner Seam)

Ohne Addon: `tests/run_tests.gd` (SceneTree-Skript) führt Testfunktionen aus,
`tools/test.sh` startet es mit `godot --headless --path . --script res://tests/run_tests.gd`
und gibt bei Fehlern Exit-Code 1 zurück.

Erste Tests (müssen grün sein):
1. `world_seed` 1337 zweimal generiert → `heights` byte-gleich.
2. Anteil `heights < 0` liegt bei `sea_fraction` ± 0,05.
3. Maximum der Höhen liegt bei `max_height_m` ± 5.
4. `height_at(x, z)` an einer Gitterposition == `heights[idx]` (± 0,01).

Abnahme: `tools/test.sh` läuft grün, ein absichtlich gebrochener Test macht ihn rot.

## T1 — Seen und Küstenlinie (Hydrologie, Stufe 1)

Senken füllen (Priority-Flood über die Höhenkarte), Ergebnis als Seen-Ebene
rendern: eigene Wasserflächen auf dem Füllstand der jeweiligen Senke, nicht
eine globale Ebene.

Abnahme:
- Mindestens 3 Binnen-Seen mit Fläche > 2000 m² im Standard-Seed.
- Kein Wasser über Land, das höher liegt als der See.
- Neues Render `04_lakes` (Pose: tief über einem See) in `_render_all`.
- Test: Seen-Zahl und Gesamtfläche sind deterministisch.

## T2 — Lauf-Controller (Schnitt durch alle Schichten)

`CharacterBody3D` mit Mausblick, WASD, Sprint, Sprung. Bodenhöhe aus
`HeightField.height_at()`, Wasser bei Höhe < 0 bremst.

Abnahme:
- Kopfhöhe bleibt 1,7 m über `height_at`, auch auf steilen Flanken.
- Test: aus Höhe +200 m fallen lassen → landet auf `height_at ± 0,2`.
- Test: 100 Schritte geradeaus über hügeliges Gelände → kein Durchfallen.

## T3 — Tag/Nacht

Sonnenrotation über die Zeit (`TimeOfDay`-Knoten), Environment-Farbe folgt,
Sterne bei Nacht nicht nötig.

Abnahme: Render bei 08:00, 13:00, 21:00 — Helligkeit und Lichtfarbe
unterscheidbar (mittlere Pixelhelligkeit je Bild messbar verschieden).

## T4 — Vegetation (MultiMesh)

Bäume und Gras als `MultiMeshInstance3D`, Verteilung nach Höhe, Neigung und
Feuchte (keine Bäume über der Schneegrenze, keine im Wasser).

Abnahme: Render zeigt Baumgruppen in Tälern; Baumzahl im Test > 0 und
deterministisch; Draw-Calls bleiben unter 20 (ein MultiMesh pro Typ).
