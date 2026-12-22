# Ticket-Entwürfe Grafik: schöner ohne deutlich mehr Leistung (22.12.2026)

Stand: `05233a4` (Build 3025) · Entwurf von Opus 5.6 für Dennis und Hermes · unversioniert, nicht in `docs/TICKETS.md` eingetragen

## Vorweg

**Nummern:** Die Entwürfe heißen G1 bis G10. Im Grafikbereich T255–T259 ist nicht genug frei (T255, T256 und T257 sind vergeben, T259 ist in `docs/TICKETS.md:12655` für „Wasser" genannt). Hermes vergibt die echten Nummern.

**Was belegt ist und was nicht:**

- Bestand und Zeilennummern stammen aus dem Code.
- Die Bildbefunde stammen aus vorhandenen Renderbildern in `docs/bilder/`. Einige sind älter als dieser Stand; der Fehlerfall gehört deshalb zuerst nachgestellt.
- Kosten sind Schätzungen. Gemessen habe ich nichts.
- Mit **(Startwert)** markierte Schwellen sind Vorschläge. Vor der Umsetzung den Ist-Wert messen und die Schwelle so festlegen, dass der alte Stand sicher rot ist.

**Gilt für alle Entwürfe:**

- Kein Hub-Anteil.
- Jede Abnahme misst im gerenderten Bild, bei 1280x720. Gegenprobe Build 3025 muss rot sein.
- Bildzeit wird abwechselnd alt/neu im selben Lauf gemessen. Das Rauschen von llvmpipe liegt laut Tickets bei bis zu ±4 %; engere Schwellen sind dort nicht belastbar.
- `tools/test.sh` bleibt grün, ebenso `grass_day_check`, `grass_night_check`, `soft_light_check` und `water_check`. Ändert ein Ticket einen Sollwert absichtlich, steht das im Ticket mit alter und neuer Zahl.
- Tabu: Glow am Tag (T256: +7 % Bildzeit ohne sichtbaren Gewinn), durchscheinendes Gras (T348), SDFGI, volumetrischer Nebel, Echtzeit-Spiegelungen.

**Übersicht und Reihenfolge**

| Etappe | Entwurf | Thema | Kosten (Schätzung) | Aufwand | Braucht |
|---|---|---|---|---|---|
| 1 | G1 | Weißer Saum um Gegenstände vor Wasser | keine | S | – |
| 1 | G2 | Schaum am flachen Strand | sehr gering | S | G1 |
| 1 | G3 | Bäume und Büsche im Wind | sehr gering | S–M | – |
| 1 | G4 | Schattenseiten aufhellen | keine | S | – |
| 1 | G5 | Feineres Gras mit Bodenfarbe am Fuß | keine | M | – |
| 2 | G6 | Rauschen aus einer Textur | **spart** | M | – |
| 2 | G7 | Sonnenscheibe vom Schattenlicht trennen | **spart** | S | – |
| 3 | G8 | Felswände ohne Schlieren | gering | S–M | besser nach G6 |
| 3 | G9 | Bodenrelief im Nahbereich | gering | S | G6 |
| 3 | G10 | Preset „Sparsam" aufwerten | gering, nur dort | M | – |

G1 und G2 ändern dieselbe Datei, ebenso G6, G8 und G9. Diese Gruppen nacheinander bauen, nicht parallel.

---

## G1 — Weißer Saum um Gras und Gegenstände vor Wasser

**Erlebnis:** Vor dem Meer hat jeder Grashalm einen weißen, flimmernden Rand (`docs/bilder/t348/t348_1200_klar.png`).

- **Ursache:** `shaders/water.gdshader:58` rechnet die Wassertiefe als `max(wpos.y - scene_w.y, 0.0)`. An Halmkanten liefert der Tiefenpuffer den Halm statt des Grundes. Der Halm liegt über dem Wasser, also ist die Tiefe 0 und Zeile 77 zeichnet vollen Schaum. Der Befund steht schon in `docs/TICKETS.md:10384`, dort als „nicht behoben".
- **Soll:** Liegt der Punkt aus dem Tiefenpuffer **vor** der Wasserfläche (näher an der Kamera), gilt das Wasser dort als tief: kein Schaum, normale Wasserfarbe. Echter Uferschaum und Schaum um Dinge, die im Wasser stehen, bleiben.
- **Abnahme** `tools/water_rim_check.sh` (neu), Szene wie `grass_day_check` mit Meer hinter der Wiese, `time_override = 0`:
  - Helle Pixel (Luma ≥ 0,85) im 2-px-Band um Halme vor Wasser: höchstens 5 % des alten Werts **(Startwert)**.
  - Uferschaum: Pixelzahl im Uferstreifen ohne Gras ±2 % gegenüber alt.
  - Grenzfall: ein Pfahl, der im flachen Wasser steht, behält seinen Schaumring.
  - Grenzfall: Blick knapp über die Wasserfläche, Boot und Hand im Vordergrund ohne hellen Rand.
  - Gegenprobe Build 3025 rot.
- **Aufwand:** S

## G2 — Schaum am flachen Strand wird zum weißen Teppich

**Erlebnis:** An flachen Ufern liegen große weiße Flecken statt eines Schaumsaums (`docs/bilder/t403/t403_fisher.png`).

- **Ursache:** `foam_width` ist eine **Tiefe** (1 m, `shaders/water.gdshader:15` und `:76-77`). Bei steilem Ufer ist das ein schmaler Streifen, bei 5 % Gefälle sind es bis zu 20 m.
- **Soll:** Die Schaumbreite wirkt über Land gemessen ähnlich, egal wie steil das Ufer ist. Der Schaum pulsiert weiter wie bisher. Steile Ufer sehen aus wie vorher.
- **Hinweis:** Das Gefälle lässt sich aus einem zweiten Tiefenwert abschätzen. Bildschirmableitungen (`dFdx`) springen an Kanten und würden G1 wieder aufreißen.
- **Abnahme** in `tools/water_rim_check.sh`, Draufsicht auf zwei Ufer derselben Welt:
  - Flaches Ufer (3–6 % Gefälle): mittlere Schaumbreite ≤ 3 m **(Startwert)**.
  - Steiles Ufer (≥ 30 %): Schaumbreite ±10 % gegenüber alt.
  - Grenzfall: Sandbank knapp unter Wasser wird nicht flächig weiß (≤ 25 % Schaumpixel, **Startwert**).
  - Grenzfall: drei feste Zeiten, der Schaum ist zu keiner ganz verschwunden.
  - Gegenprobe Build 3025 rot (flaches Ufer).
- **Aufwand:** S, nach G1

## G3 — Bäume und Büsche wiegen sich im Wind

**Erlebnis:** Das Gras bewegt sich, die Bäume stehen starr. Die Landschaft wirkt dadurch eingefroren.

- **Bestand:** `shaders/grass.gdshader` hat Wind (T27). `shaders/tree.gdshader` hat im Vertex-Teil keine Bewegung. Bäume und Büsche teilen sich dieses Material.
- **Soll:**
  - Kronen schwanken langsam und leicht, Stammfuß und unterer Stamm stehen fest. Nachbarbäume bewegen sich nicht im Gleichtakt.
  - Richtung passend zum Gras; bei mehr Wind mehr Ausschlag.
  - Größter Ausschlag an der Spitze rund 0,15 m bei wenig und 0,4 m bei viel Wind **(Startwert)**.
- **Randbedingungen:**
  - Das Ausdünnen des Laubs im Winter liest die Weltposition (`tree.gdshader:18` und `:37`). Es muss die Position **vor** der Bewegung nehmen, sonst flimmert das Laub.
  - Kollision, Erntepunkt und Fadenkreuz bleiben unverändert.
  - Das Wackeln beim Ernten (`vegetation.gd:575`) funktioniert weiter.
  - Der Schatten bewegt sich mit.
  - Ein fester Zeitwert (`time_override` wie beim Gras) ist nötig, damit Bildprüfungen reproduzierbar bleiben.
- **Abnahme** `tools/tree_wind_check.sh` (neu):
  - Zwei Bilder mit 1,5 s Abstand: Kronenspitze um 3–25 px versetzt bei 15 m Abstand **(Startwert)**.
  - Stammfuß unter 0,5 px versetzt.
  - Zwei Bäume in 10 m Abstand haben verschiedene Auslenkung.
  - Grenzfall Spätherbst: bei fester Kamera wechseln durch das Ausdünnen höchstens 1 % der Laubpixel zwischen sichtbar und unsichtbar, nachdem die Bewegung herausgerechnet ist.
  - Grenzfall: feste Zeit, zwei Bilder sind pixelgleich.
  - Bildzeit Waldblick höchstens +2 %, auf llvmpipe innerhalb des Rauschens.
  - Gegenprobe Build 3025 rot (Versatz 0 px).
- **Aufwand:** S–M

## G4 — Schattenseiten von Häusern sind fast schwarz

**Erlebnis:** Die beschattete Hauswand am Strand ist ein dunkles Loch ohne Maserung (`docs/bilder/t403/t403_fisher.png`), obwohl heller Sand davor liegt.

- **Ursache:** Das Umgebungslicht kommt vom Himmel (`scripts/world.gd:3692`). Senkrechte Flächen sehen zur Hälfte dessen Boden. Gesetzt werden aber nur Himmel und Horizont (`world.gd:3683`, `time_of_day.gd:125-126`). `ground_bottom_color` kommt im ganzen Projekt nicht vor und bleibt auf Godots dunkler Vorgabe.
- **Soll:** Die Bodenfarbe des Himmels folgt Insel, Tageszeit und Schnee. Heller Sand, Wiese, Vulkanasche und Schnee geben jeweils ihren Ton zurück. Die Farben liegen schon in `scripts/island_climate.gd` (`sand`, `rock`, `BASE_GREEN`).
- **Randbedingungen:**
  - Nachts darf es nicht heller werden. Der Wert muss mit dem Tageslicht ausblenden (vgl. T251).
  - Der untere Himmel darf nicht sichtbar bunt werden, etwa vom Berg aus über dem Meer.
  - R19 aus `REVIEW-2026-12-22.md` beachten: Beim Laden auf fremder Insel stimmt der Inseltyp derzeit nicht.
- **Abnahme** `tools/bounce_light_check.sh` (neu), Holzwand auf Sand, 12 Uhr klar:
  - Mittlere Luma der Schattenwand mindestens +40 % gegenüber alt **(Startwert)**.
  - Verhältnis Sonnen- zu Schattenwand bleibt ≥ 1,6 (Untergrenze aus T256), der Schatten bleibt also lesbar.
  - Maserung im Schatten sichtbar: Streuung der Luma auf der Wand höher als vorher.
  - Grenzfall 2 Uhr nachts: Bildmittel ±2 %.
  - Grenzfall Vulkaninsel: dunkle Asche hellt weniger auf als Sand.
  - Blick über das Meer: Horizontlinie ±1 % unverändert.
  - `soft_light_check` neu bewerten: Sein Bildmittel darf sich nur begründet ändern.
  - Gegenprobe Build 3025 rot.
- **Aufwand:** S

## G5 — Gras feiner, am Fuß in Bodenfarbe

**Erlebnis:** Aus der Nähe wirken die Halme wie breite, hellgrüne Papierdreiecke, die auf dem Boden stehen statt aus ihm zu wachsen (`docs/bilder/t348/t348_1200_klar.png`).

- **Bestand:** `scripts/vegetation.gd:1066` (`_grass_mesh`): 5 Halme je Büschel, jeder am Fuß 0,28 m breit (2 × 0,14 m). Mit der Instanzgröße 1,0 bis 1,8 (`vegetation.gd:305`) sind das 28 bis 50 cm. Die Fußfarbe ist fest und kennt den Boden nicht.
- **Soll:**
  - Halme deutlich schmaler, höchstens gleich viele Dreiecke je Büschel.
  - Der Fuß nimmt die Farbe des Bodens an dieser Stelle an und geht nach oben in die Halmfarbe über. Auf trockenem Boden also gelblicher, auf Wiese grün.
  - Die Wiese wirkt aus 10 bis 40 m nicht kahler als vorher.
- **Randbedingungen:**
  - T348 bleibt erfüllt: Schattenkontrast 2,55–2,85, Halmstreuung ≥ 8 %, kein Durchlicht.
  - `grass.gdshader` rechnet mit genau 6 Eckpunkten je Halm (`VERTEX_ID / 6`). Wer das Netz ändert, zieht das mit.
  - `grass_day_check` verlangt mindestens 20.000 Halmpixel. Schmalere Halme können darunter fallen; dann die Szene anpassen, nicht die Schwelle still senken.
  - Nachtwerte aus T251 bleiben.
- **Abnahme** `tools/grass_shape_check.sh` (neu), gleiche Kamera wie `grass_day_check`:
  - Mittlere Fußbreite naher Halme höchstens 60 % des alten Werts **(Startwert)**.
  - Farbabstand zwischen unterstem Halmfünftel und Boden daneben mindestens halbiert **(Startwert)**.
  - Grasdeckung im Bild bei 10–40 m mindestens 85 % des alten Werts **(Startwert)**.
  - Grenzfall: Wiesenrand zum Sand, der Fuß passt auf beiden Seiten.
  - Grenzfall Winter: Frost sieht aus wie vorher (Halmspitzen ±2 %).
  - Aufbau des Nahgrases nicht länger als bisher +10 %, da er beim Laufen alle 8 m läuft.
  - Gegenprobe Build 3025 rot.
  - Sichtprobe durch Dennis: drei Bilder (12 Uhr klar, bewölkt, 20 Uhr) alt gegen neu.
- **Aufwand:** M

## G6 — Rauschen aus einer Textur statt aus Formeln

**Erlebnis:** Keins, das man sehen soll. Es schafft Luft für G8 und G9.

- **Bestand:** Jeder Geländepixel berechnet mindestens 8-mal Rauschen (`shaders/terrain.gdshader:78-80`, `:90-91`, `:123`, `:127`), im Winter 9-mal. Jeder Wasserpixel 7-mal: 3-mal `wave_h` mit je 2 plus einmal Schaum. Jeder Aufruf rechnet 4 Hashwerte.
- **Soll:** Eine kleine, beim Start im Code erzeugte, nahtlose Rauschtextur ersetzt die Berechnung in Gelände, Wasser und Wolken. Das Bild bleibt nahezu gleich. Keine Bilddatei im Repo, wie bei T52.
- **Randbedingungen:**
  - Kein sichtbares Wiederholungsmuster. T64 hatte schon einmal Kacheln auf NVIDIA. Heute wiederholt sich das Rauschen erst nach 1024 Zellen, eine kleinere Textur früher.
  - Weiche Verläufe brauchen genug Genauigkeit; 8 Bit können Stufen zeigen.
  - Auch mit OpenGL (`ProcWorld-OpenGL.bat`, T235) prüfen.
  - `tools/water_check.gd` baut seine Vergleichsshader durch **Textersetzung** im Quelltext. Ändert sich die Zeile, greift die Ersetzung nicht mehr und der Test prüft nichts. Vorher ansehen.
- **Abnahme** `tools/noise_tex_check.sh` (neu):
  - Fünf feste Ansichten (Wiese, Fels, Strand, Schnee, Meer): mittlere Abweichung zum alten Bild ≤ 3 % **(Startwert)**, Bildmittel ±1 %.
  - Periodizität nach der Methode aus `water_check` bei 0 m und 2000 m Kartenabstand nicht höher als vorher.
  - Grenzfall: Draufsicht 1000 m, kein erkennbares Raster (Autokorrelation wie T64).
  - Bildzeit Geländeblick: neu ≤ alt. **Zusätzlich auf einem echten Rechner messen** (Mac und möglichst die Intel-UHD-Maschine), denn llvmpipe gewichtet Texturzugriffe anders.
  - Wird es auf echter Hardware nicht schneller: Ticket ohne Umbau schließen und G9 streichen.
- **Aufwand:** M

## G7 — Sonnenscheibe und Schattenlicht trennen

**Erlebnis:** Keins, das man sehen soll, außer eventuell etwas anderen Schattenkanten.

- **Bestand:** `scripts/world.gd:3722` setzt `light_angular_distance` auf 2° (`world.gd:64`). In Godot schaltet jeder Wert über 0 die aufwendigere Schattenberechnung mit abstandsabhängiger Unschärfe ein. Laut T256 bleibt der Wert nur, weil er auch die Größe der sichtbaren Sonne bestimmt (`docs/TICKETS.md:11483`).
- **Soll:** Das schattenwerfende Licht hat Winkel 0 und behält die Unschärfe aus T256. Die sichtbare Scheibe kommt von einem zweiten Licht, das nur den Himmel beleuchtet (`sky_mode`).
- **Randbedingungen:**
  - Beide Lichter folgen Tageszeit und Bewölkung gleich.
  - Der helle Dunst zur Sonne hin (`fog_sun_scatter`) bleibt.
  - Nachts keine Sonnenscheibe (`docs/TICKETS.md:519`).
  - Preset „Sparsam" schaltet weiter nur die Schatten ab.
- **Abnahme** `tools/sun_split_check.sh` (neu):
  - Sonnenscheibe: Durchmesser ±1 px, Luma ±2 % gegenüber alt, zu drei Tageszeiten.
  - Bildmittel ohne Himmel ±1 %.
  - Schattenkante eines 3 m hohen Blocks: Übergangsbreite messen und nennen. Sie soll weich bleiben, mindestens 60 % der alten Breite **(Startwert)**.
  - Grenzfall 2 Uhr: Luma am Sonnenort < 0,2.
  - Grenzfall Dämmerung: kein Sprung über 0,02 beim Auf- und Untergang.
  - Bildzeit auf einem echten Rechner mit Wald im Bild: Gewinn messen und eintragen. Unter 2 % lohnt der Umbau nicht, dann nicht mergen.
  - Sichtprobe durch Dennis: Schatten unter einem Baum, alt gegen neu.
- **Aufwand:** S

## G8 — Felswände ohne Schlieren

**Erlebnis:** An steilen Hängen ist das Felsmuster lang gezogen und verwaschen (`docs/bilder/t371/t371_see.png`).

- **Ursache:** Alle Muster lesen nur `wpos.xz` (`shaders/terrain.gdshader:77-91`), also von oben projiziert. Auf einer Wand ändern sich x und z kaum, das Muster zieht sich senkrecht in die Länge.
- **Soll:** Steile Flächen nehmen das Muster von der Seite, flache weiter von oben, mit weichem Übergang. Die waagerechte Schichtung des Felsens bleibt. Flache Flächen sehen aus wie vorher.
- **Hinweis:** Nur die passende Seite lesen statt alle drei zu mischen, sonst verdreifachen sich die Kosten.
- **Abnahme** `tools/cliff_look_check.sh` (neu), Felswand mit ≥ 60° Neigung aus 10 m:
  - Streckung des Musters (Autokorrelation senkrecht zu waagerecht) höchstens 1,5; alt messen und nennen **(Startwert)**.
  - Wiese und Strand: ≤ 0,5 % Abweichung zum alten Bild.
  - Grenzfall: Hang um 45°, keine sichtbare Naht. Kein Lumasprung über 0,05 entlang der Übergangszone.
  - Grenzfall Winter: Schneekante unverändert (`snow_patch_check` grün).
  - Bildzeit Felsblick höchstens +3 % gegenüber dem Stand direkt davor.
  - Gegenprobe Build 3025 rot.
- **Aufwand:** S–M, am besten nach G6

## G9 — Leichtes Bodenrelief im Nahbereich

**Erlebnis:** Der Boden vor den Füßen wirkt glatt und verwaschen, weil er nur Farbflecken hat und kein Licht fängt.

- **Bestand:** `shaders/terrain.gdshader` setzt kein `NORMAL`. Das Feinkorn ändert nur die Helligkeit und blendet zwischen 25 und 80 m aus (Zeile 89).
- **Soll:** Dasselbe Rauschen neigt die Oberfläche im Nahbereich leicht, auf Fels stärker, auf Sand schwächer, auf Schnee kaum. Es blendet mit der Entfernung aus wie das Feinkorn.
- **Randbedingungen:**
  - Fels- und Schneeverteilung lesen `wnormal`. Dieser Wert bleibt unverändert, sonst wandern die Grenzen.
  - Kein Flimmern beim Laufen.
  - Nur bauen, wenn G6 das Rauschen günstiger gemacht hat.
- **Abnahme** `tools/ground_relief_check.sh` (neu), Sonne tief (8 Uhr), Blick auf den Boden in 2–10 m:
  - Lokaler Kontrast des Bodens mindestens +25 % **(Startwert)**, Bildmittel ±2 %.
  - Ab 80 m: ≤ 0,5 % Abweichung zu vorher.
  - Fels- und Schneeanteil (`debug_mode` 1 und 3) pixelgleich.
  - Grenzfall: zehn Bilder bei langsamer Kamerafahrt, zeitliches Flimmern höchstens +10 %.
  - Bildzeit mit G6 und G9 zusammen nicht höher als Build 3025.
  - Gegenprobe Build 3025 rot.
- **Aufwand:** S, nach G6

## G10 — Preset „Sparsam" sieht unnötig karg aus

**Erlebnis:** Auf schwachen Rechnern haben Kanten Treppen, und Bäume, Figuren und Häuser scheinen zu schweben.

- **Bestand:** `scripts/graphics.gd:60-76`: Kantenglättung aus, Schatten aus, Sichtweite 60 %, höchstens 60 Bilder/s. T235 hat damit die Bildzeit von 1019 auf 439 ms gesenkt (−57 %, llvmpipe).
- **Soll:**
  - Günstige Kantenglättung als Nachbearbeitung (FXAA oder SMAA, je nachdem, was der Renderer anbietet).
  - Einfache weiche Schattenflecken unter Bäumen, Figuren und Tieren, ohne echte Schattenberechnung.
  - Preset „Hoch" bleibt Bild für Bild gleich.
- **Randbedingungen:**
  - Mit OpenGL prüfen (`ProcWorld-OpenGL.bat`). Steht die Glättung dort nicht zur Verfügung, still weglassen.
  - Schattenflecken folgen dem Hang, verschwinden nachts und liegen nicht auf Wasser oder in der Luft.
  - Umschalten im F1-Menü wirkt weiter sofort.
- **Abnahme:** `tools/lowgpu_check.sh` erweitern:
  - Treppen an einer schrägen Dachkante: Kantenbreite ≥ 1,5 px statt 1 px **(Startwert)**.
  - Boden unter einem Baum mittags dunkler als 3 m daneben, Verhältnis 1,2–1,6 **(Startwert)**.
  - Bildzeit „Sparsam" höchstens +10 % gegenüber heute und weiter mindestens 45 % unter „Hoch".
  - Preset „Hoch" vorher/nachher ohne Unterschied.
  - Grenzfall: Baum am 25°-Hang, Fleck liegt an (kein Spalt, kein Eintauchen).
  - Grenzfall: Haken im laufenden Spiel zweimal umlegen, Ausgangszustand wieder da.
  - Gegenprobe Build 3025 rot.
- **Aufwand:** M

---

## Offene Fragen an Dennis

1. **Wind (G3):** Reicht ein sanftes Wiegen, oder sollen die Bäume bei Sturm deutlich stärker schwanken?
2. **Gras (G5):** Soll die Wiese insgesamt dichter wirken oder nur feiner? Dichter kostet Leistung.
3. **Messgeräte (G6, G7):** Auf welchem Rechner lässt sich messen? Ohne echte Grafikkarte sind diese beiden Tickets nicht abnehmbar.
