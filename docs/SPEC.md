# ProcWorld — Spezifikation

Offene, prozedural generierte Landschaft zum Erkunden. Später: Sammeln, Craften,
Bauen (Modul-Snap), Quests.

## Technik

| Punkt | Entscheidung | Warum |
|---|---|---|
| Engine | Godot 4.7, Forward+ | frei, klein, läuft auf dem Hermes-Server headless |
| Sprache | GDScript | schnelle Iteration, kein Build-Schritt |
| Terrain | eigenes `HeightField` (ArrayMesh + Vertex-Farben) | Godot hat kein Terrain-System; wir generieren ohnehin selbst |
| Wasser | eine Wasser-Ebene auf Höhe 0 (später Seen/Flüsse echt) | Startpunkt, nicht Endzustand |
| Bauen | Modul-Snap (Valheim-Prinzip), **keine** Voxel | passt zur Höhenkarte, billiger, sieht besser aus |

## Das Render- und Prüfwerkzeug ist Teil des Projekts

`tools/render.sh [ordner]` rendert drei feste Kameraposen headless nach PNG
(Übersicht, Gipfel, Küste) und beendet sich. Das ist die Abnahme: nicht "sieht
bestimmt gut aus", sondern drei Bilder, die sich mit dem letzten Stand
vergleichen lassen. Die Pose-Liste steht in `scripts/world.gd` (`_render_all`).

Wichtig: Nach dem Hinzufügen neuer `class_name`-Skripte einmal
`godot --headless --path . --import` laufen lassen (macht `render.sh` selbst).

## Aufbau

```
scenes/world.tscn        Einstiegsszene, ein Node mit scripts/world.gd
scripts/world.gd         baut die Welt zusammen (Wasser, Licht, Kamera, Render-Harness)
scripts/height_field.gd  Höhenkarte: Noise -> Perzentil-Normalisierung -> Mesh + Biome-Farben
scripts/world_config.gd  alle Stellschrauben (Seed, Größe, Auflösung, Meeresanteil)
tools/render.sh          headless rendern
tests/                   GDScript-Selbsttests, headless
```

## Qualitätsleiste

- Determinismus: gleicher `world_seed` → identische Welt, in jedem Lauf.
- Keine Regressionsbilder: Änderungen an der Generierung müssen im
  Übersichts-Render sichtbar begründbar sein.
- Physik später: der Controller fragt `HeightField.height_at(x, z)`, nicht den
  Mesh-Collider — die Höhenkarte ist die Wahrheit.

## Nicht-Ziele (vorerst)

Multiplayer, Voxel-Bauen, Savegames im frühen Stadium, Mobile-Export.
