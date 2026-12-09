# CLAUDE.md — ProcWorld

Prozedurale Open-World in **Godot 4.7.2 / GDScript**. Dieses Dokument ist für **neue
Sitzungen** gedacht: es ersetzt das Mitschleppen der ganzen Historie.

## Arbeitsweise (verbindlich)

- **Deutsch** in Kommentaren, Commits und Berichten. Commits ohne Umlaute (ae/oe/ue/ss).
- **Ziel statt Weg:** Tickets nennen Randbedingungen, Tabus und **Abnahme** — keine
  Klassennamen. Wenn ein Ticket unklar ist: zurückfragen, nicht raten.
- **Jede Abnahme braucht eine Gegenprobe.** Ein Test, der den Fehlerfall nicht anfassen
  kann, ist aussagelos — auch wenn er grün ist. Immer zeigen: **alter Stand rot, neuer
  Stand grün**, mit Zahl.
- **Erst messen, dann ändern.** Bei „X verhält sich falsch" zuerst die Ursache belegen
  (Messwert, Zeilennummer), dann fixen.
- Commit-Format: `T<Nr>: <was> (<Messwert>)`. Prüfung im Commit-Text nennen
  (`tools/xxx_check.sh rc=0`).
- Nie `git push --force`, nie auf fremden Branches arbeiten.

## Parallelarbeit ab 05.12.2026 (Hermes-Pause, Claude-Projekt)
Neben Hermes arbeiten Claude-Sitzungen im Claude-Projekt "procWorld" — **nur auf eigenen Branches**
(`claude/...`), immer mit Pull Request, nie direkt auf `master`. Unfertige Hermes-Branches fasst dort
niemand an. Feste Ticket-Nummernbereiche, damit sich nichts überschneidet:

| Bereich | Wer / was |
|---|---|
| bis T254, danach freie Nummern außerhalb der Bereiche unten | Hermes |
| T255–T259 | Grafik („runder") |
| T260–T264 | F1-Hilfemenü |
| T265–T279 | Tickets übernehmen, Gegner-KI, Übersicht |
| T300–T340 | Zukunftsplan (`docs/plan-zukunft.md`, PR 12); freie Lücken: T309, T315–T319, T326–T329 |
| ab T341 | Hermes (seit 06.12.: T341–T347 vergeben), fortlaufend |

Übergabe und offene Fäden: `docs/uebergabe-claude.md`. Erledigt-Einträge stehen wie gewohnt am Ende
von `docs/TICKETS.md`.

## Erledigt heißt gepusht (Lehre aus Issue #11)
Ein Ticket mit Hub-Anteil ist erst erledigt, wenn **beide** Repos auf GitHub stehen
(`procworld` **und** `procworld-server`), und der Erledigt-Eintrag nennt die
Server-Commit-ID. Sonst prüft der nächste Leser gegen einen Stand, in dem der
Hub-Teil fehlt (Issue #11: `seg_modules.py`, `t206/t209_test.py` und
`modules.json` mit 49 Modulen fehlten auf GitHub, obwohl die Tickets sie als
erledigt führten).

## Tickets schreiben (Lehre aus drei Fehlern am 29.11.)

Zahlen, Kategorien und Freischaltungen **nie aus dem Kopf** ins Ticket schreiben — immer an
der Quelle nachsehen und die Zeile im Ticket nennen:
- Maße und Kosten: `data/recipes.gd`
- Fundstücke, Pläne, Freischaltungen: `data/funde.gd`
- Stufen und Reihenfolge: `docs/tech-tree.md`
- Geschosshöhen: Bodenplatte 0,25 + Wand 3,0 + Decke 0,25 = **3,25 m** (Leiter wie Treppe)

Und: keine Abnahme auf ein System stützen, das es nicht gibt („Fallschaden", „Kategorie
MAUERWERK"). Erst `grep`, dann Ticket. Wenn ein Ticket nicht zur Wirklichkeit passt, ist das
Ticket falsch — nicht der Code.

## Befehle

```bash
tools/test.sh                 # volle Kopflos-Pruefkette; muss "TESTS OK" melden
tools/<name>_check.sh         # einzelne Pruefung, rc=0 = gruen
tools/render.sh [ordner]      # drei Ansichten als PNG (Xvfb + llvmpipe)
tools/export.sh [linux|windows|mac|all]
```

Godot liegt auf dem Server als `/usr/local/bin/godot`. Prüfungen laufen unter
**llvmpipe**: Bildzeiten von 300–800 ms sind normal, aussagekräftig ist nur der
**Codeanteil** oder ein **Vorher/Nachher-Verhältnis**.

## Wo was liegt

| Pfad | Inhalt |
|---|---|
| `scripts/world.gd` | Weltaufbau, Terrain, Biome, Segmentwechsel |
| `scripts/segments.gd` | Segmentgitter (13 km), `segment_seed = splitmix64(base,i,j)` |
| `scripts/builder.gd` | Bauen, Module, Wiederherstellen, `cut_mesh_of` (Schnittwände) |
| `scripts/savegame.gd` | Spielstand, `SAVE_VERSION`, Migration je Segment |
| `scripts/player.gd` | Steuerung, Maus, Sitzen, Gleiten, `_unhandled_input` |
| `scripts/glider.gd`, `boats.gd` | Flugdrache, Boote |
| `scripts/creatures.gd` | Tiere und Gegner |
| `data/recipes.gd` | Bauteile, Kosten, Glasboxen, Wandarten |
| `tools/` | 169 Prüfungen (`*_check.sh` + `.gd`) |
| `docs/TICKETS.md` | alle Tickets mit Abnahme und Messwerten |
| `docs/stand-*.md` | Stand je Build |
| `docs/review-paket.md` | Fragen für Drittprüfungen |
| `../procworld-server/` | Hub (Python): `hub.py`, `creature_sim.py`, `server.py` |

## Unveränderliche Entscheidungen (nicht neu verhandeln)

- **Genau ein Segment im Speicher.** Wechsel 400 m jenseits der Mitte mit Hysterese.
  Nachbar-Seeds rein rechnerisch (`splitmix64`), damit Silhouetten ohne Laden gehen.
- **Zustand je Segment:** Module, Kreaturen, Ernte, Aufdeckung gehören **ihrem** Segment.
  Der Hub führt den Zustand je Segment autoritativ, das Inventar bleibt lokal.
  Kamera/Pose je Spieler geht **nie** über das Netz.
- **Tageslänge 60 min**, Jahr = 12 Tage. Wasser ist **Material**, kein Durstwert.
- **Heimstein** springt in die Heimat; mehrere Steine mit Auswahl; 60 s Abklingzeit.
- **Boot und Drache gleich behandeln:** auslegen, dann E daran; Aufnehmen per Shift+E.
- **Tragbare Objekte immer nach diesem Muster** (Dennis, 08.12.2026: „Das machen wir jetzt
  immer so"): Gut liegt im Gepäck, wird über **dieselbe** Auslege-Taste wie Boot/Drache platziert
  (kontextabhängig an Feuer, Wasser, Boden …), mit derselben Taste wieder aufgenommen, **kein
  Baumenü-Eintrag** für etwas, das man tragen kann. Baumenü = unbewegliche Module.
  Aktuell betroffen: Topf (T373), künftig Kessel, Fackelständer, Bett, Kletterhaken-Setzling u. ä.
  Neue Objekte werden **vor** dem Bau gegen diese Regel geprüft.

- Server bindet **nur** an `100.73.221.90`, nie `0.0.0.0`. `client_unsafe` ist tabu.
  Weltpasswörter nur in `procworld-server/.env` (chmod 600), nie im Repo.

## Bekannte Grenzen (nicht als Fehler melden)

Audio nur formal geprüft · Dach ohne Kollision · Bäume decken keinen Regen ·
T121 spielt Türen/Wachstum/Honig offline nicht nach.

## Prüfungen (verbindlich, nach der Drittprüfung 29.11.)

- **Je Ticket mindestens ein Grenzfall, den die Umsetzung nicht selbst vorgibt.** Kein
  Test, dessen Schwelle schon aus der Formel folgt, die er prüfen soll (Beispiel: „Maus
  dreht wie A ±5 %", wenn beide Wege dieselbe Zahl erzeugen — Verhältnis 1,0000 per
  Konstruktion, sagt nichts).
- **Eingaben über den echten Spielweg**: `Input.parse_input_event` und echte
  Physikschritte — nicht `start_glide()` direkt, nicht ein privates `_spawn_drop()`.
  Wird der Aufbau von Hand nachgebaut, prüft der Test den Nachbau.
- **Nach dem auslösenden Schritt weiterspielen**: Zustand direkt nach dem Tastendruck
  abzufragen reicht nicht. Beispiel T207: `gliding == true` war wahr, der Flug endete
  aber in der ersten Sekunde. Immer mindestens 1–2 s Physik laufen lassen.
- **Gegenprobe muss im alten Stand rot sein**, nicht nur „anders".
- **Jede sichtbare Zusage wird im Bild gemessen** (Pixelanzahl oder Pixelvergleich im gerenderten Frame),
  nie nur an Knoten-Eigenschaften (`visible`, `text`, `position`). Beispiel T390/T391: `_note.visible` und
  `_note.text` waren gruen, im engen Fenster lag der Hinweis aber ausserhalb des Bildes (0 Pixel). Dazu das
  Fenster so waehlen, wie gespielt wird (1280x720, 1024x768) und einen engen Fall mit dazunehmen; Koordinaten
  der Zeichenflaeche (Canvas) mit `get_final_transform()` in Fensterpixel umrechnen (Dehnung canvas_items).

## Wenn etwas rot ist

1. Ursache belegen (Messwert, Datei, Zeile).
2. Ticket lesen — oft steht die gewünschte Schwelle dort.
3. Erst dann ändern; Prüfung **und** Gegenprobe laufen lassen.
4. Ist das Ticket selbst falsch: Ticket korrigieren, nicht die Prüfung verbiegen.
