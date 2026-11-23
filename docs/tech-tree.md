# Tech-Tree — Design v1 (Entscheidung Dennis, 18.11.2026)

Freischaltung durch **Werkbank plus Fundstücke**. Kein Grind, kein Forschungsbaum
mit Punkten: Die Werkbank öffnet die handwerkliche Stufe, Fundstücke öffnen die
interessanten Zweige.

## Stufen

| Stufe | Freischaltung | Rezepte |
|---|---|---|
| 0 | von Anfang an | Boden, Wand, Tür-Rahmen, Dachschräge |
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
