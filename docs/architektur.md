# Architektur — ProcWorld (für Agenten)

Stand: `origin/master` @ `c8f06a1` (07.12.2026). Zielgruppe: Claude/Hermes. Lesedauer ~10 min.
Jede Aussage nennt `Datei:Zeile`. Zeilennummern veralten — bei Zweifel `grep -n`, nicht raten.
Arbeitsregeln, Befehle und Nummernkreise stehen in [`CLAUDE.md`](../CLAUDE.md), nicht hier.

---

## 1. Landkarte

Einstieg: `project.godot:9` startet `scenes/world.tscn`; deren Wurzel trägt `scripts/world.gd`
(`scenes/world.tscn:3`). `world.gd` hat **keine** `class_name`; alles andere ist eine Klasse.
Zeilenzahlen per `wc -l` am oben genannten Stand.

### scripts/ (78 Dateien, 28.722 Zeilen)

| Datei | Zeilen | Wofür |
|---|---:|---|
| `world.gd` | 3763 | Knotenpunkt: baut Segment, Spieler und alle Systeme, verdrahtet sie; Speichern, Hub-Glue, Startmenü, `--render`-Posen (Abschnitt 6) |
| `creatures.gd` | 2966 | Gegner (Wicht u. a.): Revier, KI, Angriff, Treffer; im Hub-Betrieb nur Anzeige (`creatures.gd:240-246`) |
| `builder.gd` | 2912 | Bauen: Module als Datensätze, Snap, Statik, Türen, Wiederherstellen, Schnittwände (`builder.gd:6-8`) |
| `vegetation.gd` | 1459 | Bäume und Gras als MultiMesh, deterministisch aus Seed, kachelweise (`vegetation.gd:3-5`) |
| `game_ui.gd` | 1422 | HUD: Rohstoffleiste, Hotbar, Inventar-/Rezeptpanel (`game_ui.gd:3`) |
| `player.gd` | 726 | `PlayerController`: Laufen, Schwimmen, Gleiten, Sitzen; Boden = `HeightField.height_at`, kein Collider (`player.gd:3-5`) |
| `height_field.gd` | 703 | Höhenkarte aus Noise + Mesh; erzeugt die `LakeMap` (`height_field.gd:54`) |
| `ruins.gd` | 668 | POI-Typ Ruine: Mauern, Trümmer, Fundstück, Sperrzonen (`ruins.gd:3-5`) |
| `ponies.gd` | 665 | Pony-Herden auf Wildlife-Basis (`ponies.gd:3-5`) |
| `boats.gd` | 624 | Ruderboote als bewegliche Einheiten, kein Bau-Modul (`boats.gd:6`) |
| `waystone.gd` | 557 | Heimstein-Teleporter (`waystone.gd:3`) |
| `wildlife.gd` | 536 | Rehe/Hasen, rein atmosphärisch (`wildlife.gd:3`) |
| `segments.gd` | 484 | Segmentgitter, genau ein geladenes Segment, Wechsel (`segments.gd:3-5`) |
| `hand_tool.gd` | 469 | Werkzeug in der Hand (Axt, Fackel, Schild), Hieb (`hand_tool.gd:3`) |
| `gathering.gd` | 465 | Ernten mit E, Nachwachsen (`gathering.gd:6`) |
| `weather.gd` | 447 | Wetter: reines Modell `at(seed, h)` + Darstellung (`weather.gd:3-5`) |
| `render_round.gd` | 427 | Vergleichsrender „runde Formen“ T255 (Werkzeug, nicht im Spiel) |
| `map_view.gd` | 416 | Kartenansicht (M), zoombar (`map_view.gd:3`) |
| `flowers.gd` | 392 | Deko-Blumen als MultiMesh (`flowers.gd:3`) |
| `glider.gd` | 380 | Flugdrache: Start, Wind, Landung; der Flug selbst ist `PlayerController._step_glide` (`glider.gd:6-7`) |
| `savegame.gd` | 361 | Spielstand-JSON: `capture`/`apply`/`read`/`write`, `SAVE_VERSION`, Migration (`savegame.gd:8-9`) |
| `terrain_chunks.gd` | 356 | Gelände-Kacheln mit LOD; Mesh ist nur Anzeige (`terrain_chunks.gd:4-5`) |
| `bow.gd` | 326 | Bogen: Spannen, Pfeilflug, Treffer (`bow.gd:3`) |
| `updater.gd` | 320 | Update-Hinweis und Download, fasst `user://` nicht an (`updater.gd:7`) |
| `pois.gd` | 317 | POI-Laufzeit: Ruinen-Meshes, Fundstücke (`funde`), Entdecken (`pois.gd:6`) |
| `hub_link.gd` | 302 | TCP/TLS-Verbindung zum Hub, eigener Netz-Thread (`hub_link.gd:3-4`) |
| `water.gd` | 252 | `WaterSkin`: Wasser als Material im Schlauch, kein Durst (`water.gd:3-4`) |
| `sfx.gd` | 240 | Klänge im Code synthetisiert (`sfx.gd:3`) |
| `debug_panel.gd` | 236 | F3-Debugmenü: Zeit, Jahreszeit, Wetter (`debug_panel.gd:3`) |
| `feedback.gd` | 232 | Ernte-Rückmeldung, Kamerawackeln, Schritt-/Windton (`feedback.gd:3`) |
| `lake_map.gd` | 227 | Hydrologie: Senken füllen (Priority-Flood), Seen (`lake_map.gd:3`); T351: Überläufe und `falls` (Wasserfälle) |
| `waterfalls.gd` | — | T351: Netz der Wasserfälle (Band + Gischtring) aus `LakeMap.falls`, Knoten `Waterfalls` unter dem Seen-Knoten |
| `pony_interact.gd` | 221 | Pony füttern / Aufsteigen-Wahl (`pony_interact.gd:6`) |
| `smoke_plume.gd` | 215 | Rauchfahne über der Werkstatt-Ruine (`smoke_plume.gd:3`) |
| `remote_players.gd` | 210 | Figuren der Mitspieler mit Namensschild (`remote_players.gd:3`) |
| `loot.gd` | 204 | Beute an der Todesstelle, E nimmt sie (`loot.gd:6`) |
| `creature_surface.gd` | 201 | Kreatur-Oberfläche in drei Lagen (T342) (`creature_surface.gd:3`) |
| `summit_secret.gd` | 195 | Gipfelgeheimnis (Fernrohr; auch Windstein-Instanz, `world.gd:810-811`) |
| `explore_map.gd` | 186 | Aufdeckungsraster der Karte (`explore_map.gd:3`) |
| `time_lapse.gd` | 182 | Zeitraffer im Boot (`time_lapse.gd:3`) |
| `world_join.gd` | 167 | Verbinden: lokale Ablage, Dirty-Marke, letzte Adresse (`world_join.gd:3`) |
| `interact.gd` | 150 | Vermittler für E / Shift+E (`interact.gd:4`) |
| `form_style.gd` | 142 | Formstufe 0/1 der Meshes (T341) (`form_style.gd:3`) |
| `finds_banner.gd` | 132 | Hinweis-Band „X gefunden!“ (`finds_banner.gd:3`) |
| `time_of_day.gd` | 129 | Sonne/Licht/Himmel als Funktion der Uhrzeit (`time_of_day.gd:3`) |
| `chat_box.gd` | 121 | Chat unten links (`chat_box.gd:3`) |
| `vitals.gd` | 120 | Leben in Vierteln, Schonzeit, Heilung (`vitals.gd:3`) |
| `piece_material.gd` | 119 | Prozedurale Maserung der Bauteile (`piece_material.gd:3`) |
| `scope.gd` | 118 | Fernrohr (R gehalten) (`scope.gd:3`) |
| `device_guard.gd` | 118 | Grafikgerät verloren abfangen (`device_guard.gd:3`) |
| `quest_log.gd` | 114 | Quest-Fortschritt, datengetrieben aus `Quests` (`quest_log.gd:3`) |
| `minimap.gd` | 109 | Minimap (`minimap.gd:3`) |
| `solo_worlds.gd` | 106 | Einzelspieler-Weltliste und je Welt ein Spielstand (`solo_worlds.gd:3-4`) |
| `seasons.gd` | 104 | Jahreszeiten, reine Funktionen der Spielzeit (`seasons.gd:3`) |
| `world_link.gd` | 100 | HTTP-Welt-Server Stufe 1 (`world_link.gd:3`) |
| `silhouette.gd` | 100 | Umriss eines Nachbarsegments ohne Laden (`silhouette.gd:3`) |
| `unlocks.gd` | 96 | Wertet `unlock` eines Rezepts aus (`unlocks.gd:3`) |
| `crosshair.gd` | 93 | Fadenkreuz mit Ziel-Rückmeldung (`crosshair.gd:3`) |
| `graphics.gd` | 92 | Grafik-Preset Hoch/Sparsam (`graphics.gd:3`) |
| `world_vote.gd` | 86 | Abstimmung „Zeit setzen?“ (`world_vote.gd:3`) |
| `seat.gd` | 85 | Auf dem Stuhl sitzen (`seat.gd:3`) |
| `island_enemies.gd` | 85 | Gegner-Prägung je Inseltyp, Spiegel von `procworld-server/island_enemies.py` (`island_enemies.gd:4`) |
| `hit_feedback.gd` | 82 | Roter Schleier bei Schaden (`hit_feedback.gd:3`) |
| `par_scatter.gd` | 75 | Mehrkern-Streuung, bitgleich zur sequentiellen (`par_scatter.gd:4`) |
| `tree_species.gd` | 73 | Baumarten je Inseltyp (`tree_species.gd:3`) |
| `player_settings.gd` | 67 | Spieler-Einstellungen in `user://world_cfg.json` (`player_settings.gd:4,8`) |
| `island_types.gd` | 65 | Inseltyp je Segment, Spiegel von `procworld-server/island_types.py` (`island_types.gd:4`) |
| `aim.gd` | 62 | Ziel per Strahl aus der Bildmitte (`aim.gd:3`) |
| `hub_query.gd` | 60 | Kurze Hub-Anfrage vor dem Beitritt (Weltliste, Welt anlegen) (`hub_query.gd:3-4`) |
| `cold_water.gd` | 59 | Kaltes Wasser im Winter kostet Leben (`cold_water.gd:3`) |
| `island_climate.gd` | 56 | Klima-Parameter je Inseltyp (`island_climate.gd:3`) |
| `inventory.gd` | 55 | Material → Anzahl (`inventory.gd:3`) |
| `walk_probe.gd` | 53 | Wanderbarkeit per Flutung (Prüfwerkzeug) (`walk_probe.gd:3`) |
| `compass.gd` | 53 | Kompassband (`compass.gd:3`) |
| `wind_gauge.gd` | 52 | Windanzeige mit Windstein (`wind_gauge.gd:3`) |
| `world_config.gd` | 50 | Alle Stellschrauben der Weltgenerierung (`world_config.gd:3`) |
| `photo.gd` | 45 | Foto-Dateinamen und Ablage (`photo.gd:3`) |
| `tool_guard.gd` | 36 | Schutz für Prüfskripte: Zeitlimit, Weltaufbau prüfen (`tool_guard.gd:4`) |
| `modals.gd` | 29 | Zentraler Modal-Zustand (`modals.gd:4-5`) |

### ui/ (4 Dateien, 1.866 Zeilen)

| Datei | Zeilen | Wofür |
|---|---:|---|
| `cheat_sheet.gd` | 863 | F1-Spickzettel; Inhalte nur in den Listen `KEYS`, `SCREEN`, `MESSAGES`, geprüft von `tools/cheat_sheet_check.sh` (`cheat_sheet.gd:3-4`) |
| `start_screen.gd` | 660 | Startbildschirm (T350) (`start_screen.gd:3`) |
| `help_icon.gd` | 223 | Gezeichnete Symbole für das F1-Menü (`help_icon.gd:3`) |
| `start_backdrop.gd` | 120 | Gemalter Hintergrund des Startbildschirms (`start_backdrop.gd:3`) |

### data/ (3 Dateien, 703 Zeilen) — reine Daten, `RefCounted`

| Datei | Zeilen | Wofür |
|---|---:|---|
| `recipes.gd` | 596 | Bauteile, Kosten, Maße; Bau-Code kennt keine einzelnen Module (`recipes.gd:3-5`) |
| `funde.gd` | 63 | Fundstücke; kein Material, Spielstand-Feld `funde` (`funde.gd:3-4`) |
| `quests.gd` | 44 | Quests als Schritte auf Ereignisse (`quests.gd:3-4`) |

---

## 2. Wer kennt wen

### world.gd als Knoten

`world.gd` hält **51 typisierte Systemverweise** (`world.gd:9-32`, `756`, `798-816`, `1274`,
`1333-1345`, `1408-1410`, `1534`, `2027`) und setzt die Querverweise der Systeme von Hand,
fast alle in `_spawn_player()` (`world.gd:208-343`). Kein System sucht sich seine Partner selbst —
mit drei Ausnahmen, die die Welt zurückkennen:

| Rückverweis auf die Welt | Zeile | Wozu |
|---|---|---|
| `Segments.world` | `segments.gd:35` | ruft `segment_stash/unload/load/restore` (`segments.gd:389-394`) |
| `DeviceGuard.world` | `device_guard.gd:35` | Gerätverlust behandeln |
| `TimeLapse.world` | `time_lapse.gd:20` | Zusatzschritte je Bild |
| Gruppe `pw_world` | `world.gd:316`, gelesen in `ui/cheat_sheet.gd:528,559,580` | Grafik-Preset, Einstellungen |

### Wer hält wen (Felder, gesetzt von world.gd)

| Klasse | kennt |
|---|---|
| `Builder` | HeightField, Inventory, Gathering, Weather, Boats, Player (`builder.gd:39-40`) |
| `Gathering` | Vegetation, Inventory, HandTool, Builder, Player (`gathering.gd:26-44`) |
| `PlayerController` | HeightField, Vegetation, Builder, Ruins, Boats, Ponies (`player.gd:69-71,281`) |
| `Creatures` | HeightField, Vegetation, Builder, Ruins, Vitals, HandTool, Player (`creatures.gd:217-222`) |
| `Ponies` / `Wildlife` | HeightField, Vegetation, Builder, Ruins, Player (`ponies.gd:68-71`, `wildlife.gd:44-47`) |
| `HandTool` | Inventory, Builder, Player, Bow (`hand_tool.gd:47,63`) |
| `Bow` | Inventory, HeightField, Creatures, Ponies, Wildlife, Player (`bow.gd:31-35`) |
| `GameUi` | 12 Systeme, u. a. Builder, Player, Gathering, Vitals, Pois (`game_ui.gd:32-44`) |
| `Vegetation` | HeightField, Flowers, `follow` (Spieler nur als `Node3D`-Position, `vegetation.gd:83`, gesetzt `world.gd:219`) — **kein** Builder |
| `HeightField` | WorldConfig, LakeMap, TerrainChunks |

### Zyklen (gegenseitige Verweise)

| Paar | Belege |
|---|---|
| Builder ↔ Gathering | `builder.gd:40`, `gathering.gd:44` (gesetzt `world.gd:245,258`) |
| Builder ↔ Player | `builder.gd:39`, `player.gd:71` (gesetzt `world.gd:234,243`) |
| World ↔ Segments | `segments.gd:35` ↔ `world.gd:1345` |

Godot zählt diese Verweise nicht als Fehler (Knoten im Baum), aber jede Umzugs-Arbeit (T359) muss
sie erhalten. `refactor_check.sh` soll zyklische *Imports* verbieten (T359, Punkt 4) — das sind die
Feldverweise oben **nicht**.

### Verbotene bzw. vorgegebene Zugriffswege

| Regel | Beleg |
|---|---|
| Vegetation/Blumen ändern keine Module. Der Weg ist einseitig: `Builder.footprint_changed` → Welt → `apply_blocked(rects)` | `builder.gd:26`, `world.gd:239-243`, `vegetation.gd:315`, `flowers.gd:121` |
| Höhenkarte ist die einzige Wahrheit; Gelände-Mesh nur Anzeige | `terrain_chunks.gd:5`, `player.gd:4-5` |
| Bau-Code kennt keine einzelnen Module — neue Teile nur als Rezept | `recipes.gd:4-5` |
| E/Shift+E nur über `Interact` (Anbieter per `add_provider`), nicht eigene Tastenabfragen; Flag `mediated` | `interact.gd:4`, `world.gd:994-1006`, z. B. `builder.gd:3-4` |
| Dialoge melden sich bei `Modals` an; offen → HUD/Bauen nehmen keine Tasten | `modals.gd:4-5,17` |
| Mehrspieler-Bauen geht über `builder.net_*`-Callables an den Hub, nicht lokal | `builder.gd:285-292`, `world.gd:1489-1506` |
| Spieler-Einstellungen nicht in den Spielstand, nicht ans Netz | `player_settings.gd:4-5` |
| Client schreibt nie Weltdateien des Hubs | `hub_query.gd:4` |
| Updater fasst `user://` nicht an | `updater.gd:7` |
| Inseltyp-/Gegner-Tabellen müssen zum Hub-Python passen (zwei Kopien) | `island_types.gd:4`, `island_enemies.gd:4` |
| Paralleles Streuen muss bitgleich bleiben | `par_scatter.gd:4` |

---

## 3. Datenfluss

### 3.1 Weltaufbau

`world._ready()` (`world.gd:80-157`): Startmenü oder CLI → `Segments.setup` (`:113-118`) →
`_build_segment` (`:128`) → POIs, Umgebung, Sonne, Kamera, Mond, Tageszeit (`:129-141`) →
`_spawn_player()` (`:146`).

`_build_segment(cfg)` (`world.gd:160-196`), feste Reihenfolge:

1. `HeightField.generate(cfg)` (`:163-166`) — darin `LakeMap.new()` (`height_field.gd:54`)
2. `ExploreMap` (`:168`), Meer einmalig (`:169-170`), Seen-Meshes `_build_lakes` (`:171`); darin seit T351 auch die Wasserfälle (`Waterfalls.build`)
3. `Ruins.generate(terrain, seed)` (`:173-175`)
4. `Vegetation` mit `avoid = ruins.avoid_zones()` (`:177-180`)
5. `Flowers` mit denselben Sperrzonen (`:181-184`); große Welten kachelweise (`:185-188`)

Ruinen **vor** Vegetation ist Pflicht: Vegetation braucht die Sperrzonen (`:179,183`).

**Punkte nach Landfläche (T363):** `Ruins.extras` füllt je Typ auf 1 je 1,2 km² (1..12), Ruinen auf 1 je 0,8 km² (..16) auf, nur im
Spielweg (`segment != ""`). Aus einem festen Vorrat die jeweils am weitesten entfernte Stelle, ein Anteil in den Ecken. Kulisse ohne
Fundstück und Kreaturen; weichen Modulen (`Builder.restored` → `Pois.yield_to`). `core_sites()` = Bestand ohne Zusatzpunkte.
Segmentwechsel ruft denselben Aufbau (`segment_load` → `_build_segment`, `world.gd:565-570`) oder
übernimmt vorgebaute Teile (`_adopt_segment`, `:515`).

`_spawn_player()` (`world.gd:208-343`) baut danach Player → Gathering → Builder → Vitals/Creatures →
HandTool → Wildlife/Ponies → Bow → Loot → Quest → Feedback → HUD → … und wendet zuletzt einen
geladenen Spielstand an (`:321-332`).

### 3.2 Spielstand

Es gibt **kein** `save_glue.gd` und **kein** `apply_save` (grep leer); `save_glue.gd` ist das
*Ziel* von T359. Heute:

| Schritt | Wo |
|---|---|
| Lesen | `Savegame.read(path)` (`savegame.gd:274`), aufgerufen u. a. `world.gd:1441,2080,2111` → `pending_save` |
| Migration | `Savegame.parse` / `_migrate` (`savegame.gd:190,213`); neuer als `SAVE_VERSION` = Fehler (`:198-199`) |
| Anwenden | in `_spawn_player`: `Savegame.live_view` + `Savegame.apply(...)` (`world.gd:327-328`), danach `pending_save = {}` (`:332`) |
| Zusammenstellen | `world.save_dict()` (`world.gd:1237-1246`): `Savegame.capture` + `add_segments` + `announced`, `waystone`, `heal` |
| Schreiben | `world.save_game()` (`world.gd:1250-1264`) → `Savegame.write(d, _local_save_path())` |
| Wann | F5 (`world.gd:1323`), Autosave alle `AUTOSAVE_S = 60` s (`world.gd:51,1203-1204`) |

Ablage (`_local_save_path`, `world.gd:1267-1272`):

| Modus | Datei |
|---|---|
| Einzelspieler alt | `user://savegame.json` (`savegame.gd:9`) |
| Einzelspieler-Welt (T350) | `user://solo_<name>.json` (`solo_worlds.gd:3-4`) |
| Welt-Server / Hub | `user://welt_<key>_<welt>.json` (`world_join.gd:11`), Journal `user://journal_…` (`world_join.gd:15`) |

Weitere `user://`-Dateien: `world_cfg.json` (Einstellungen, `player_settings.gd:8`),
`join_state.json`/`join.cfg` (`world_join.gd:5-6`), `solo_worlds.json`, `gpu_lost.txt`
(`device_guard.gd:10`), `photos` als Rückfall (`photo.gd:9`).

Zustand je Segment: Heimat `0_0` oben im Stand, alle anderen unter `segments`
(`savegame.gd:8`, `add_segments` `:110`).

### 3.3 Hub-Sync

Verbindung: `HubLink`, TCP (optional TLS), eine Zeile JSON je Nachricht, eigener Netz-Thread
(`hub_link.gd:3-4`). Signale `welcomed`, `message`, `online_changed` werden in `_setup_mp`
verdrahtet (`world.gd:1471-1533`).

| Zustand | Autorität | Beleg |
|---|---|---|
| Module (Bauten) | **Hub** — Client schickt `module`-Ops (`place/replace/move/remove/set`), Hub bestätigt an alle | `world.gd:1489-1506`, `builder.gd:285-286`, `procworld-server/hub.py:6` |
| Kreaturen inkl. Lebenspunkte | **Hub** (`hub_mode`), Client zeigt an und fragt Treffer an (`chit`, `arrow_hit`) | `creatures.gd:240-246`, `world.gd:1512,1530`, `hub.py:7` |
| Ponys | **Hub** (`hub_mode`) | `world.gd:1677-1687`, `ponies.gd:72` |
| Liegende Beute | **Hub** (`loot`, `loot_take`) | `world.gd:1531,1760-1768` |
| Mitspieler, Uhrzeit | **Hub** („Hub ist massgeblich“) | `world.gd:1710-1713,1783-1789` |
| Inventar, Spielerposition | **lokal**, in der lokalen Datei | `world.gd:1268`, `hub.py:11` |
| Einstellungen | **lokal**, nie ans Netz | `player_settings.gd:4-5` |

Abläufe:

- **welcome** → `_apply_hub_state` + `_apply_hub_seg` (`world.gd:1552-1563`): Module des Segments
  per `builder.restore`, dann Kreaturen/Ponys/Beute (`:1753-1769`). Fehlt dem Hub der
  Kreatur-/Pony-Stand, schickt der Client seinen (`creature_init`/`pony_init`, `:1682,1702`).
- **Segment**: jede Nachricht trägt `seg`; fremde Segmente werden verworfen (`world.gd:1799-1800`),
  Wechsel meldet `seg_enter` (`:1771-1778`).
- **Offline**: `online_changed(false)` → Kreaturen/Ponys laufen lokal weiter, Bauen nur lokal
  (`world.gd:1536-1550`); Offline-Bauten landen im Journal und werden beim Wiederverbinden
  nachgespielt (`world.gd:1565-1676`, `builder.gd:302-304`).
- **Position**: `pos` mit 10 Hz inkl. `yaw`, `pitch` (`world.gd:1178-1183`) für die
  Mitspielerfiguren (`remote_players.gd:3`).
  ⚠ **Zu klären:** `CLAUDE.md:95` sagt „Kamera/Pose je Spieler geht **nie** über das Netz“;
  `yaw`/`pitch` gehen aber mit. Vermutlich ist die Kamera*einstellung* gemeint — nicht ohne
  Rückfrage ändern.

Der Hub selbst (`procworld-server`, Stand `ef1fc44`): `hub.py` 1883 Zeilen, `creature_sim.py` 1362,
`server.py` 395 (HTTP-Welt-Server Stufe 1, Gegenstück zu `world_link.gd`). Simuliert wird nur ein
Segment mit Spielern (`hub.py:10`).

---

## 4. Prüfarchitektur

Zwei Ebenen:

| | `tests/run_tests.gd` | `tools/*_check.sh` + `tools/*.gd` |
|---|---|---|
| Umfang | 8.269 Zeilen, **125** Tests in `TESTS` (`run_tests.gd:12-140`) | **204** `*_check.sh`, 206 `*_check.gd` |
| Start | `tools/test.sh` (kopflos) | je Skript einzeln |
| Aufbau | Systeme mit `.new()` außerhalb des Baums, nach jedem Test freigegeben (`run_tests.gd:7-11,164`) | echte Szene `res://scenes/world.tscn` (z. B. `tools/fall_check.gd:75`) |
| Grün | Zeile `TESTS OK` (nicht Exit-Code: Parse-Fehler endet mit 0, `tools/test.sh:4-6`) | Exit 0, kein `FAIL`, kein `SCRIPT ERROR` |

`tools/` enthält am Stand 660 Dateien: 210 `.sh`, 222 `.gd`, 5 `.py`, Rest `.uid`/Ordner.

**Neues Prüfskript — Rezept** (Vorlage `tools/fall_check.sh` + `tools/fall_check.gd`):

1. `tools/x_check.gd`: `extends SceneTree`; in `_initialize()` zuerst `ToolGuard.watch(self, s)`,
   Welt laden, `cli_args` setzen, `await ToolGuard.await_world(self, w)` (`fall_check.gd:72-79`).
2. Eingaben nur über den echten Spielweg (`Input.parse_input_event`, `fall_check.gd:22-28`),
   danach weiterspielen; Ergebnis als `print("CHECK <name> OK|FAIL <wert>")` (`fall_check.gd:16-19`).
3. `tools/x_check.sh`: `fall_check.sh` kopieren — `timeout … godot --headless --script …`,
   `SCRIPT ERROR`/`Parse Error` zählen als rot, `FAIL` → Exit 1 (`fall_check.sh:7-12`).

Im Kopf des `.gd` die **Gegenprobe** nennen (Beispiel `fall_check.gd:10`: „Stand 2916 … <= 2 Bilder
bis zum Boden“). Pflicht, weil ein Test, der den Fehler nie anfassen kann, auch grün ist
(`CLAUDE.md:11-13,119`; Fragen dazu `docs/review-paket.md:74`). Sichtbarkeit nur unter Xvfb mit
Vulkan/llvmpipe prüfbar, nicht kopflos (Grafik-Skripte nutzen `xvfb-run … --rendering-driver vulkan`).

---

## 5. Unveränderliche Entscheidungen

Nicht hier wiederholt — maßgeblich ist
[`CLAUDE.md` → „Unveränderliche Entscheidungen“](../CLAUDE.md#unveränderliche-entscheidungen-nicht-neu-verhandeln)
(`CLAUDE.md:89-99`), dazu „Bekannte Grenzen“ (`CLAUDE.md:101-104`).

---

## 6. Offene Schulden (gemessen am Stand oben)

| Schuld | Zahl | Beleg |
|---|---:|---|
| `world.gd` Größe | 3.763 Zeilen, **148** `func` (+13 `static func`) | `grep -c "^func "` |
| `tests/run_tests.gd` Monolith | 8.269 Zeilen, 125 Tests | T360 |
| `tools/` Shell-Skripte | **210** | `ls tools/*.sh` |
| davon mit eigenem `mktemp` | **54** | `grep -l mktemp tools/*.sh` |
| gemeinsame Vulkan-Umgebung (`VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-…lvp_icd.json}`) | nur **6** | `creature_surface_check.sh`, `form_style_check.sh`, `form_style_per_kind_check.sh`, `lowgpu_check.sh`, `render.sh`, `start_screen_check.sh` |
| Prüfskripte ohne `ToolGuard` | 75 von 206 `*_check.gd` | `grep -L ToolGuard tools/*_check.gd` |
| `CLAUDE.md` nennt „169 Prüfungen“ | tatsächlich 204 `*_check.sh` | `CLAUDE.md:83` |

**world.gd-Abschnitte, die zu Modulen werden sollen (T359, `docs/TICKETS.md:12395-12403`)**,
mit ihrer heutigen Lage:

| Abschnitt | heute in world.gd | Ziel (T359) |
|---|---|---|
| T174 Segmentwechsel, Vorbau, Ein-/Ausbau | `:381-683` (`segment_*`, `_adopt_segment`) | `segments_world.gd` |
| T175 Wintereis | `:684-754` (`apply_ice`, `_ice_edge`) | `ice.gd` |
| T132 Reiten | `:819-860` (`_ride_request` … `_end_ride`) | `mount.gd` |
| T166 Beute an der Todesstelle | `:793-817` (`_creature_loot`) | `loot_spawn.gd` |
| HUD-Aufbau | `:1051-1133` (`_build_hud`) | bleibt in `ui/`, nur Aufrufe |
| Speichern/Laden | `:1237-1329` (`save_dict`, `save_game`, `_upload`) + Anwenden `:321-332` | `save_glue.gd` |

Nicht in der T359-Tabelle, aber ebenfalls in `world.gd`:

| Block | Zeilen |
|---|---|
| Mehrspieler Stufe 2, Hub-Nachrichten, Offline-Journal | `:1406-1999` |
| Beitreten / Startmenü | `:2000-2257` |
| `--render`-Kameraposen und Bildmessungen (auch von Prüfskripten genutzt, z. B. `tools/climate_check.gd:116`, `render_round.gd:58`) | `:2412-3763` (~1.350 Zeilen; ab `_lake_anchor`) |

Rechnung: 3.763 − 1.352 (Render-Block) = 2.411 Zeilen; die T359-Grenze von 1.500 Zeilen braucht also
zusätzlich die Abschnitte der T359-Tabelle.

## Anhang: Wasserfälle (T351)

Rein aus dem Gelände abgeleitet, nichts im Spielstand (alte Welten bekommen sie automatisch). `LakeMap.compute` füllt
`LakeMap.falls` (Array von Dictionaries, Weltkoordinaten des Höhenfelds):

| Schlüssel | Typ | Bedeutung |
|---|---|---|
| `lake` | int | See, aus dem das Wasser fällt |
| `cell` | int | Überlaufzelle (Gitterindex `j*n+i`) am Rand der Füllfläche |
| `dir` | Vector2i | Abflussrichtung im Gitter |
| `k` | int | Zellen bis zum Fuß (1..3) |
| `top` | float | Oberkante = Seespiegel |
| `bottom` | float | Sohle am Fuß (Wasser oder Gelände, Gitterwert) |
| `drop` | float | `top - bottom` |
| `angle` | float | steilste Neigung innerhalb von 3 Zellen (Grad) |
| `edge` | Vector2 | Oberkante (x, z), Mitte der Kante zur tieferen Zelle |
| `foot` | Vector2 | Fuß (x, z), Mitte der Zelle mit dem größten Höhenunterschied |

Regel: Absturz ≥ 2,5 m und Neigung ≥ 40° **oder** Absturz ≥ 4 m und Neigung ≥ 25°, höchstens 2 je See (die tiefsten,
mindestens 3 Zellen auseinander). `LakeMap.overflows(heights)` liefert alle Überläufe (auch die zu flachen) für Prüfungen.
Netz: `scripts/waterfalls.gd`, Shader `shaders/waterfall.gdshader` (Streifen, Scroll nur in der Textur, `time_override`
über `world._set_water`). Keine Kollision; bei zugefrorenen Seen ausgeblendet. Prüfung: `tools/waterfall_check.sh`.

**Zufluss (T365):** `LakeMap.falls[..]["inflow"]` ist der Weg vom offenen Seewasser zur Überlaufzelle (4er-Nachbarn durch
die Füllfläche), leer, wenn das offene Wasser mehr als 12 m vom Überlaufpunkt entfernt ist. `Waterfalls` baut daraus im
selben Netz eine Rinne (Vertexfarbe g = 1), das Band beginnt dann an der Überlaufschwelle. `world._process` ruft alle 0,5 s
`Waterfalls.refresh`: Felder, in denen ein Stamm oder Modul steht, fehlen. Prüfung: `tools/waterfall_inflow_check.sh`.
