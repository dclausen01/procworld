# Tech-Tree — Design v1 (Entscheidung Dennis, 18.11.2026)

Freischaltung durch **Werkbank plus Fundstücke**. Kein Grind, kein Forschungsbaum
mit Punkten: Die Werkbank öffnet die handwerkliche Stufe, Fundstücke öffnen die
interessanten Zweige.

## Stufen

| Stufe | Freischaltung | Rezepte |
|---|---|---|
| 0 | von Anfang an | Boden, Wand, Tür-Rahmen, Dachschräge (T353: Lagerfeuer aus Holz + Schießpulver, Topf formen und aus dem Gepäck aufs Feuer stellen, T373: kein Bauteil) |
| 1 | **Werkbank** in der Nähe (4 Holz + 4 Stein) | Steinboden, Steinwand, Leiter, Fackel |
| 2 | **Fundstück "Verwitterter Plan"** (in der Ruine) | Steinturm-Wand, Schieferdach |
| 3 | **Fundstück "Alte Werkzeugkiste"** (in der Ruine) | Fachwerkwand, Schräge Wand |
| 4 | **Fundstück "Zimmermannsplan"** (Werkstatt-Ruine, T68) — Zweig BAUEN | (T69/T70: Treppe, Lagerkiste, Kamin, Bett) |
| 5 | **Fundstück "Verwitterte Karte"** (Aussichtsturm, T68) — Zweig ERKUNDUNG | (T71/T72/T74: Karte, Kompass, Laterne, Ruderboot) |

## Datenmodell

Jedes Rezept trägt ein Feld `unlock`:

```gdscript
{ "art": "start" }
{ "art": "werkbank" }
{ "art": "fundstueck", "id": "verwitterter_plan" }
```

Regeln:
- `start` = immer verfügbar.
- `werkbank` = verfügbar, wenn eine Werkbank im Umkreis von 8 m steht.
- `fundstueck` = verfügbar, wenn das Fundstück einmal aufgesammelt wurde —
  danach dauerhaft, unabhängig vom Ort (ein Plan bleibt Wissen).
- Das Panel zeigt gesperrte Rezepte **grau mit Grund**: "Werkbank nötig",
  "Fundstück fehlt".

## Fundstücke

Fundstücke liegen in POIs (v1: Ruine), sind einmalig, und werden im Spielstand
unter `funde` gespeichert. Sie sind kein Material und zählen nicht ins Inventar.

## Was der Tree nicht ist

Keine Punktleiste, keine Forschung mit Zeit, keine linearen Ketten von zwanzig
Rezepten. Wenn später mehr Inhalte dazukommen, hängen sie als weitere Stufe an
dieselbe Liste — der Bau-Code ändert sich dafür nicht.

## T136 — Hinweis auf Ruinen MIT Fundstück (23.11.2026)
Nur die ersten Ruinen tragen ein Fundstück (`Funde.ruin_fund`), bei Seed 1337 sind es 4 von 14 (ruin_0 verwitterter Plan, ruin_1 alte Werkzeugkiste, workshop_0, tower_0);
die übrigen zehn sind Kulisse. `Pois.hint_from()` (Quest-Zeile „Finde die Ruine - ca. N m nach <Richtung>") überspringt jetzt Ruinen ohne Fundstück und schon geleerte (`is_looted`),
vorher zeigte es auf die nächste Ruine überhaupt (bei Dennis eine leere im Westen, der Plan lag bei ruin_0 im Osten). Kommt man einer leeren Ruine auf < 12 m, erscheint
einmal je Ruine und Sitzung „Hier ist nichts zu holen - das Fundstueck liegt woanders" (`Pois.empty_ruin_near`, nicht gespeichert).
Tests: `tools/ruin_hint_check.sh` (Hinweis == nächste Ruine mit Fundstück ±1 m, nennt nie eine leere, überspringt geleerte, leere Ruine meldet sich genau einmal),
`tools/ruin_render_check.sh` (Renders `91_ruine_leer`, `92_ruine_mit_fund`: 0 gegen 1733 goldene Pixel aus 5 m).

## T138 — Gipfelgeheimnis: Fernrohr (23.11.2026)
- **Platz:** `SummitSecret.pick()`: Gipfel je Massiv (`HeightField.summits`, Nicht-Maximum-Unterdrückung 250 m; große Welten lesen das grobe Stichprobenraster der Normierung und verfeinern bergauf auf dem echten Feld),
  der höchste mit Höhe ≥ Baumgrenze (`Vegetation.TREE_MAX_H` 140 m) + 40 m und ≥ 250 m vom Startpunkt. **Gibt es keinen, gibt es kein Fernrohr** — Seed 1337 in der kleinen Welt (der Gipfel liegt 234 m vom Start, der nächste ist nur 169 m hoch).
  Gemessen: 1337 archipel_gross bei (−2522,8; −1950,4) 243,0 m; 42 klein (−246,5; 320,1) 240,0 m; 42 archipel_gross (3120,3; 2769,4) 239,9 m. Kosten: 8–68 ms beim Start.
- **Auffinden:** Steinhaufen mit gläsernem Aufsatz und pulsierendem Glitzer-Stern (Billboard), keine Markierung, kein HUD-Hinweis. **E** in 2,5 m (3 m vertikal) nimmt es mit; es steht dann als `gipfelfernrohr` im Inventar (Spielstand, nicht im Rezept-Panel, nicht herstellbar).
- **Zielen:** **R gehalten** (nicht im Baumodus): Blickwinkel 70° → 22° in 0,2 s, Maus entsprechend langsamer, kein Sprint, Ernten/Bauen/Schlagen gesperrt, Zielentfernung als „3083 m" im Bild (Ray-Marching gegen das Gelände, gegen unabhängiges 0,5-m-Marschieren geprüft: gleich).
- **Mehrspieler:** wie die übrigen Fundstücke **je Spieler lokal** (Inventar und Aufnahme werden nicht über den Hub geteilt) — bewusste Grenze.
- **Tests:** `tools/summit_check.sh` (Gipfelwahl für zwei Seeds × zwei Weltformen, Aufnahme 2,4 m ja / 3,0 m nein, Blickwinkel 70 → 45,5 (nach 0,1 s) → 22,0, Entfernung 3083 m angezeigt = 3083 m gemessen, Spielstand-Rundlauf),
  `tools/summit_render_check.sh` (Renders `93_gipfel_geheimnis`: 53 Pixel Glitzer aus 40 m bei Sonne; `94_fernrohr_blick`: gezoomte Sicht mit Ring und „6396 m").

## T139 — Windstein auf dem zweithöchsten Gipfel (23.11.2026)
- **Platz:** `SummitSecret.pick_pair()`: der Windstein liegt auf dem nächsthöheren zulässigen Gipfel nach dem Fernrohr (Höhe ≥ Baumgrenze + 30 m, ≥ 200 m vom Start, ≥ 300 m vom Fernrohr-Gipfel; gibt es kein Fernrohr, nimmt er den höchsten zulässigen). Gleiche Auffindbarkeit wie das Fernrohr: Steinhaufen mit sechseckigem Quarz und Glitzer, **E** in 2,5 m, keine Markierung.
  Gemessen: 1337 archipel_gross (3642,6; −1770,9) 241,7 m, 6168 m vom Fernrohr; 1337 klein (117,7; 202,3) 219,7 m (234 m vom Start, kein Fernrohr dort); 42 klein (−331,1; −66,2) 180,1 m, 395 m vom Fernrohr; 42 archipel_gross (259,2; −4336,4) 239,7 m.
- **Gipfelsuche nachgebessert:** `HeightField.summits` sortiert nach der **verfeinerten** Höhe (die grobe Probe lag um bis zu 1,5 m daneben und hatte bei Seed 42 den Windstein-Gipfel verfehlt); das Fernrohr blieb an allen vier Orten unverändert.
- **HUD (`WindGauge`):** nur mit Windstein im Gepäck, oben rechts: Pfeil = Richtung, in die der Wind weht (relativ zum Blick, oben = vorwärts; die Richtung ist `Weather.CLOUD_DIR`, also konstant, die Stärke schwankt), 1–3 Striche (Wind < 0,34 / < 0,67 / sonst). Gemessen: Wind 0,1 / 0,5 / 0,9 → 1 / 2 / 3 Striche; Pfeil bei Yaw 0 1,886 rad = Windrichtung, bei Yaw 0,7 genau 0,7 rad weiter.
- **Gleitfaktor:** `WindGauge.glide_factor(inventory)` = **1,5** mit Windstein, sonst 1,0 — der Wert, den T140 für die Gleitzahl (Strecke je Höhenmeter) verwendet. Die Messung der Gleitzahl selbst gehört zu T140.
- **Einmalig, nicht herstellbar, je Spieler lokal** (`windstein` im Inventar, überlebt Speichern/Laden, nicht über den Hub).
- **Tests:** `tools/windstone_check.sh` (Platz für zwei Seeds × zwei Weltformen, Aufnahme 2,4 m ja / 3,0 m nein, Anzeige nur mit Stein, Striche, Pfeil, Faktor, Spielstand-Rundlauf); `tools/summit_render_check.sh` zusätzlich Render `95_windstein` (35 Pixel Glitzer aus 40 m, Beobachter auf Haufenhöhe, weil der Gipfel eine schmale Platte ist und man ihn vom Boden aus 40 m weiter unten nicht sieht).
  Das Glitzern ist auf **hellem Schnee** schwer zu sehen (Additiv auf Weiß); die Sterne sind deshalb 3,2 m groß.

## T140 — Flugdrachen (23.11.2026)
- **Rezept** `glider` (Verwitterter Plan = Stufe 2): 6 Holz, 4 Faser, 2 Harz. Kein Modul und kein Boot: `carry_item` legt den Drachen als Gepäckstück `drachen` ins Inventar (nur einer, „Du hast schon einen Flugdrachen"). Hinweis: Im Ticket steht „Stufe 2, Werkbank"; umgesetzt ist die Fundstück-Stufe 2 (Verwitterter Plan), eine Werkbank wird nicht zusätzlich verlangt.
- **Start (E):** nur von erhöhtem Grund — das Gelände unter dem Spieler muss mindestens **8 m** über dem niedrigsten Punkt eines 30-m-Rings (12 Proben) liegen, sonst „Zu niedrig zum Starten" (gemessen: Flachland 0,0 m, Gipfel 108 m). E gilt vorrangig für das Aufnehmen eines liegenden Drachen und für andere Ziele.
- **Flug** (`PlayerController._step_glide`, fester Schritt): Vorwärts 12 m/s, Sinkrate 1,5 m/s → **Gleitzahl 8,002** (gemessen über 10 s); mit Windstein Sinkrate 1,0 → **12,003**, also **1,500×**. W beschleunigt auf 15 m/s (Sinken 1,8 gemessen 1,80), S bremst auf 8 m/s (Sinken 1,2). A/D kurvt: Drehrate = Tempo / 40 m, gemessener Kurvenradius **40,00 m**. **Keine Thermik:** in 60 s mit wechselnder Eingabe und Wind 1,0 steigt die Höhe nie (größter Zuwachs je Schritt −0,02 m, also immer ein Verlust).
- **Wind:** `Weather.wind` (0..1) × 3 m/s in Windrichtung (`CLOUD_DIR`): bei Stärke 3 gemessen **3,00 m/s Abdrift** (30,00 m in 10 s). Windanzeige (T139) mit Windstein im HUD.
- **Ende:** Boden = **Landung** (Drachen bleibt liegen, E nimmt ihn auf, die Stelle steht im Spielstand unter `poi.gliders`), Wasser = der Spieler schwimmt, der Drachen liegt auf der Oberfläche und ist aufnehmbar, Steilwand (> 40°) = **Absturz**: Ohnmacht wie sonst (`_on_faint`), Drachen und Material bleiben (kein Verlust). Alle drei Fälle im Test belegt.
- **Nachladeprüfung 60 s bei 15 m/s über die 10-km-Welt** (`tools/glider_flight_check.sh`, echte Physikschritte, W gehalten): 901 m, **0 von 3606 Bildern ohne Kachel mit Mesh** unter dem Spieler und 30 m voraus, 300 m voraus immer schon da, keine Nullhöhe. Neue Kacheln kamen mit **kleinstem Vorlauf 490 m = 32,7 s**; Aufbauzeit einer Kachel 53,7 ms (LOD 0) / 2,6 ms (LOD 2). **Die Höchstgeschwindigkeit musste nicht gesenkt werden**, Kachelgröße unverändert.
  Auffällig: die größte Bildzeit im Lauf war **171,8 ms** (mehrere LOD-0-Kacheln im Hauptthread nacheinander); ein Loch gab es nie, ein kurzes Ruckeln beim Nachladen ist aber möglich.
- **Mehrspieler:** der Flug läuft über die vorhandene Positionsmeldung (`st: "glide"`, `y` ist Teil der Position): `tools/glider_hub_check.sh`: Ben sieht Anna **40,00 m** über dem Boden (y 103,98 gegen 103,98), im bewegten Flug liegt sein Bild höchstens **0,26 m** neben Annas Bahn der letzten 0,6 s. Der Hub kennt `glide` als Zustand (Hub-Neustart nötig, sonst erscheint der Zustand als `walk`; die Höhe stimmt trotzdem). Der Drachen selbst ist Gepäck (lokal).
- **Tests/Renders:** `tools/glider_check.sh` (Rezept, Start, Gleitzahlen, W/S, Kurve, Thermik, Wind, Landung/Wasser/Absturz, Spielstand), `tools/glider_flight_check.sh`, `tools/glider_hub_check.sh`, Render `95_drachen_flug` (`tools/glider_render_check.sh`: Fluginfo und Windanzeige mit 3 Strichen). In der Ich-Ansicht ist der Drachen selbst nicht zu sehen (kein Modell am Spieler).

## Geplant (Entwurf 05.12.2026, nicht freigegeben)
Stufen 8–12 (Schmiede, Bambus, Eis, Torf, Obsidian) und die neue Freischaltart
`{ "art": "material", "id": … }` (Rezept frei, sobald das Material einmal im Inventar war)
stehen in `docs/plan-zukunft.md` Abschnitt 6.1, Tickets T320 und T239.
