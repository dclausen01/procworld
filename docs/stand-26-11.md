# Stand 26.11.2026

Build `ProcWorld-2711` (mac / linux) aus Commit `42f52da`. Alle Punkte unten sind von
mir selbst gemessen; was ich nicht prüfen konnte, steht unter „Grenzen".

## Neu in diesem Build

| Ticket | Was | Beleg |
|---|---|---|
| T174/1 | Archipel-Segmente: ein Segment im Speicher, Gitter 13 km, Seed aus dem Grund-Seed | Modul in A fehlt in B, nach Rückkehr wieder da; Aufdeckung getrennt (0 gegen 4 Zellen); RSS 1,01×/1,03×, nach zwei Runden 1,06× |
| T174/2 | Übergang und Silhouette (ab 3,5 km, echte Küste ab 1,2 km) | 3 699 Pixel Differenz bei 3,5 km (3 114 echte Silhouette), 0 Pixel Geisterküste, 1 922 Dreiecke, Bildpause 39,2 ms (ohne Rasterung) |
| T174/3 | Segelboot (3 Faser + 2 Holz), Gruppenüberfahrt, Spielstand je Segment, Karte | 9,00 m/s → 1,5 km in 166,7 s (Ruderboot 5,00 m/s); Ben 200 m weg → „nicht an Bord: Ben"; 20 m daneben → beide wechseln; im Boot 600 m weg zählt |
| T175 | Wintereis: Seen zu ab Jahrestag 10,5, auf bei 12,0 | 10,49 offen (3 %) → 10,51 zu (100 %); Rutschen 2,46 m, aus dem Stand 0,000 m; kein Kälteschaden auf Eis (3 → 3), offenes Wasser 3 → 2; Meer bleibt offen; Pony: „Das Pony traut dem Eis nicht" |
| T176 | F1: Haken „Hinweis in der Mitte" (Standard an), Trennlinien | an 3 033 Pixel, aus 0 Pixel und E wirkt weiter (Flachs 5 → 4); nach Neustart erhalten; 17 Trennlinien, 0 Überlappung |
| T177 | Rauchfahne über der Werkstatt | sichtbar ab 600 m (40+ Pixel), bei 700 m 0, zieht mit dem Wind |
| T178 | Rehe bleiben in ihrem Revier, nicht am Ufer | Zeitanteil am Ufer 92 % → **1 %**, mittlerer Uferabstand 4,1 → 23,4 m, Drift ohne Spieler +0,1 m in 5 min, 0 Rehe 120 s am Ufer, Flucht unverändert |
| T179 | Türrahmen nimmt die Wandart an, Türblatt bleibt gleich | drei Rahmen, drei Farben (Abstand 19 %), jeder im Farbton seiner Wand, Türblatt 0 Pixel Unterschied |
| T180 | Fünf Steinteile für „Verwitterter Plan" | Dachgrat: 0 nasse Zellen unter dem First, Deckhöhe steigt; Rundbogen-Fenster: deckt, blockt (Türrahmen lässt durch); Zinnen nur auf Steinwand; Kosten 3/6/4/2 |

## Was ich in dieser Runde zurückgegeben habe

- **T174/2** hatte keine Pixel-Abnahme — nur Daten. Nachgeholt (Bilddifferenz, Bildpause).
- **T178** erster Versuch: der Prüfstein „20 s untätig am Ufer" war **auch im alten Stand 0**,
  konnte den Fehler also nicht zeigen. Erst die Drift ohne Spieler (5 min, Spieler 500 m weg)
  und der Uferanteil (92 % → 1 %) trennen alt und neu wirklich.
- **T180 Dachgrat**: meine Vorgabe „ohne Grat regnet es durch" war falsch — die Schrägen sind
  am First längst dicht. Der Grat ist First-Abschluss (Optik, Kollision, dichtet selbst).

## Grenzen (ehrlich)

- **Bildpause 39,2 ms** gilt ohne Rasterung. Der Prüfrechner hat keine GPU (llvmpipe,
  Median 300–800 ms je Bild) — auf dem Mac läuft es mit Karte, gemessen habe ich das nicht.
- **Koop nur für die Heimatwelt geteilt.** In fremden Segmenten laufen Kreaturen, Ponys und
  Module lokal; ein Hub-Zustand je Segment ist ein eigener Umbau.
- **Segelboot mit Wind** ist nicht simuliert — das Segel ist Optik, die Fahrt ist konstant 9 m/s.
- **Eis** gilt für Binnenseen, nicht für Flüsse; Ponys bleiben am Ufer (kein Rutschen für Tiere).
- **Zinnen** sind nicht begehbar (Optik + Kollision), nur auf Stein-/Turmwand.

## Offen

- Hub-Zustand je Segment (Koop in fremden Archipelen) — eigenes Ticket, wenn gebraucht.
- Wiederholte Schäden/Feinheiten aus dem Spielbetrieb: offen für Dennis' Beobachtungen.
