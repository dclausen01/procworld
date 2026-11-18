# ProcWorld

Prozedural generierte offene Welt in Godot 4.7 — Berge, Täler, Seen, Meer,
Biome. Ziel: Erkunden, später Sammeln, Craften, Bauen, Quests.

![Übersicht](docs/preview.png)

## Starten

```bash
godot --path .                 # Welt ansehen (Editor/Runtime)
tools/render.sh [ordner]       # headless drei Ansichten als PNG rendern
tools/test.sh                  # headless Tests
tools/export.sh [linux|windows|mac|all]   # nativer Export nach export/ (Templates noetig, siehe T31)
tools/sounds.sh                # Klaenge als WAV (renders/sounds/)
```

Godot 4.7 wird vorausgesetzt. Auf dem Hermes-Server liegt es als
`/usr/local/bin/godot`; rendern läuft über Xvfb + Vulkan/llvmpipe.

## Stand

- M0: Höhenkarte, Biome, Meer, Kamera — fertig
- M1: Seen, Controller, Tag/Nacht, Vegetation — siehe `docs/TICKETS.md`

Spezifikation: `docs/SPEC.md`. Tickets: `docs/TICKETS.md`.
