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
