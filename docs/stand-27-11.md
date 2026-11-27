# Stand 27.11.2026

Build `ProcWorld-2811` (mac / linux) aus Commit `1b6118f`. Alle Zahlen sind von mir
selbst gemessen.

## Neu in diesem Build

| Ticket | Was | Beleg |
|---|---|---|
| T181 | Winzige Rauchsäule über dem Räucherwerk | 1,20 m hoch, 3 Schwaden, Deckkraft ≤ 0,32; bei 5 m **4 615 Pixel**, ab 40 m **0** (Gegenprobe ohne Sichtgrenze 8 px); Wind: Schwerpunkt wandert **46,3 px** zwischen zwei Richtungen; ohne Räucherwerk 0 Säulen |
| T182 | Tab-Menü kompakt und gegliedert | Materialien als 3-Spalten-Raster: feste Liste 6 Einträge in **2 Reihen**, volle Liste 12 in **4**; Inhalt **637 px statt 1 001 px (64 %)**; **4 Trennlinien** an den Blockgrenzen; Überschriften Materialien/Gepäck/Werkzeuge/Funde, 0 Überlappung; kein abgeschnittener Text (auch „Schattenzahn", „Eiskristall") |
| T183 | Treffer-Rückmeldung: roter Schleier + Kamera-Wackler | Rot während des Treffers **99,9 %** der Fläche, nach 200 ms **0 %**; Ausschlag **0,055 m**, nach 0,30 s **0,000 m**, Blickwinkel **0,000°**; geblockt: 0 % Rot, 0,000 m; Baumodus ohne Rückmeldung |
| T184 | Treppe benutzen statt durchs Loch fallen | Abstieg über die Treppe **2,32 s**, größter Abfall je Bild **0,025 m** (Grenze 0,4), kein Fall; seitlich ins Loch → auf die Stufe gesetzt (2,00 m über Erdgeschoss); hinauf Endhöhe **+0,000 m**; Gegenprobe ohne Treppe: Fall **3,25 m** in einem Bild |

## Grenzen

- Roter Schleier: 99,9 % „rotverschoben" heißt *über die ganze Fläche gelegt*, nicht
  „knallrot" — Alpha 0,20 wie gewünscht, Bildvergleich mit Schwelle 0,25.
- Kamera-Wackler ist eine reine Positionsverschiebung; bei gehaltener Maus bleibt der
  Blickwinkel unverändert (0,000° gemessen), das Zielen wird also nicht verstellt.
- Treppenfang greift nur über `ceiling_hole` **mit** `stairs` darunter; andere Löcher
  bleiben Löcher (so gewollt).
- Wie zuvor: Bildzeitangaben gelten ohne Rasterung (Prüfrechner ohne GPU).

## Offen

- Nichts aus dem Auftrag. Beobachtungen aus dem Spielbetrieb nehme ich laufend auf.
