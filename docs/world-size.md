# Größere Welt und mehrere Inseln — Rechnung (21.11.2026)

Frage: Die Insel deutlich größer, dahinter die nächste — machbar, weil alles aus
dem Seed live entsteht?

Kurz: **Ja, aber nicht durch „größer einstellen".** Heute wird die Welt als
**ein einziges Mesh** beim Start gebaut. Das trägt bis etwa 2–3 km, danach
brechen drei Dinge.

## Die drei harten Grenzen

| Grenze | Heute | Ab wann es weh tut |
|---|---|---|
| **Vertexzahl** | 300 × 300 über 1,1 km (3,7 m pro Vertex) | 10 km bräuchte 2700 × 2700 = 7,3 Mio Vertices — zu viel für ein Mesh |
| **Gleitkomma** | Welt um den Nullpunkt | ab ~5 km flackern Objekte (Float32 verliert Präzision) |
| **Ladezeit** | alles beim Start (Sekunden) | ein 10-km-Mesh am Stück dauert Minuten |

Dazu: Vegetation, Tiere, Ruinen hängen an derselben Welt und müssten mitwandern.

## Was es braucht (in dieser Reihenfolge)

1. **Chunks mit LOD.** Die Welt wird in Kacheln (z. B. 250 m) geteilt; nur die
   Kacheln um den Spieler sind fein, weiter außen grob, ganz fern gar nicht.
   Das ist derselbe Gedanke, den T39 (Sichtweite) notdürftig ersetzt hat.
2. **Floating Origin.** Ab einer Entfernung vom Startpunkt wird die Welt unter
   dem Spieler verschoben, damit die Zahlen klein bleiben. Muss einmal sauber
   gebaut werden, sonst flackert später alles.
3. **Inseln als Parameter, nicht als Sonderfall.** Der Kontinent-Noise erzeugt
   schon mehrere Landmassen, wenn man Seed, Meeresanteil und Rauschmaßstab
   verstellt. Mehr Inseln sind also zuerst eine Einstellung — die Größe ist die
   Arbeit.
4. **Alles andere chunkweise:** Vegetation, Felsen, Tiere, Ruinen werden je
   Kachel erzeugt und entladen.

## Aufwand, ehrlich
- Chunking + LOD innerhalb der heutigen Weltgröße: **4–6 Tage** (Messblock).
- Floating Origin + 10-km-Welt mit mehreren Inseln: **weitere 5–8 Tage**.
- Zusammen also **etwa zwei Wochen** — und es berührt jede bestehende Prüfung,
  weil alle Messungen bisher von einer festen Welt ausgehen.

## Empfehlung
**Erst als Messblock** (T87) bauen: Welt in Kacheln mit LOD, aber gleiche Größe.
Dann wissen wir Bildzeit und Speicher mit Zahlen, statt zu schätzen. Erst danach
Floating Origin und die große Welt (T88). Vor dem Multiplayer, weil eine größere
Welt danach jede Synchronisation erneut anfasst.

**Was ich nicht empfehle:** einfach die Auflösung zu erhöhen oder die Welt größer
zu machen, ohne Chunking. Das läuft auf dem Mac flüssig und auf schwächeren
Rechnern gar nicht.

## T127 — Große Welt als Vorgabe im Startmenü (23.11.2026)
Das Menü bietet drei Formen: **„Archipel gross (10 km)"** (vorausgewählt, Index 0), „Archipel (2,2 km, mehrere Inseln)" und „Klein (1,1 km)" (bleibt wählbar, Ticket T126 entfiel). Die Zuordnung Auswahl → Voreinstellung steht als **Metadaten am Eintrag** (`OptionButton.set_item_metadata`, gelesen über `World._preset_of`), nicht an der Listenposition: ein Umsortieren des Menüs baut nie die falsche Welt (getestet mit einer umsortierten Liste Klein, Gross, Archipel). Alte Spielstände laden unverändert, weil die Weltform im Spielstand steht (`Savegame.adopt_gen`): ein Stand mit „klein" lädt 1100 m / 300 Zellen, auch wenn die Vorgabe jetzt „gross" ist.
Gemessen (`tools/start_menu_check.sh`, drei Läufe wie beim Spielstart ohne Argumente): Vorgabe → 10000 m / 2711 Zellen, Wahl „Klein" → 1100 m / 300, Wahl „Archipel" → 2200 m / 598. Render `86_startmenu` zeigt die Vorauswahl.
