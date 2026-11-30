# Stand 30.11.2026 — Build 2916

Abnahme durch mich (Läufe in `/root/pw-t224` bzw. `/root/Projekte/procworld`), jeweils mit
Gegenprobe am Stand 2915.

## Diese Nacht gebaut und gemessen

| Ticket | Was | Kernzahlen |
|---|---|---|
| **T225** | Im Flug hoch/runter schauen | 200 px senkrecht → pitch **28,65°**, Flugrichtung **0,00°**, seitlich **0,000 m**; 400 px waagerecht → Kurs **17,19°**; Gegenprobe 2915: **0,00°** |
| **T226** | Drachen-Geist in Delta-Form, Bau sichtbar | Geist **3,20 / 2,40 m**, **0** alte Quader; Drache liegt **2,00 m** vor dem Spieler, **62 056 px** sichtbar, Gepäck **0**; Gegenprobe: 7 Fehler |
| **T227** | Bogen vom Pony | Pfeil **21,2 m** in 1 s, Ziel in 15 m **−1,5 Leben**; beim Spannen **5,53 m** geritten; Axt **0**, Schild **0**, eigenes Pony ungetroffen |
| **T228** | Zwei Prüfungen ehrlich gemacht | Landung nach **1,05 s** (vorher flog der Test 10 s über einen Rücken), danach **1** liegende Figur; Tempo über **W/S** 15,00 / 8,00 m/s statt toter Maus-Achse |
| **T229** | Boot-Autopilot zu betretenen Inseln | 60 s Kursabweichung **0,00°**, Ankunft **1,50 m**, Boot steht **0,000 m**; A aus nach **0,017 s**; ohne Besuch **0** Zielfahrten; Gegenprobe: 8 Fehler |
| **T230** | Zeitraffer 3× auf offener See | 60 s Spielzeit in **20,00 s** Bildzeit, Strecke **3,000 ×**; Abbruch Land **1 Bild**, Kreatur **0,017 s**, Schaden **1 Bild**, Taste sofort; Koop Faktor **1,000** + Meldung |
| **T231** | Spannprüfung vergleicht statt rät | im Sattel **0,50** gegen zu Fuß **0,50** (**0,0 %**), Zuwachs 0,3 → 0,9 s: **0,50**; Gegenprobe halbe Rate: rot |

## Prüfkette

`TESTS OK` nach dem Merge; Export Linux **72 M**, Windows **106 M**, macOS **59 M**; Start ohne
Script- oder Parse-Fehler. Beide Repos gepusht (`8dbee04`).

## Offene Fäden

- **T220** Fall von der Decke: gemessen **3,25 m in 0,050 s** — kein Fall, ein Sprung. Ursache
  noch nicht behoben; T218 (Fallschaden ab 10 m, ein Viertelherz) hängt daran.
- **T219/T221/T222** stehen in `docs/TICKETS.md` und sind nicht gebaut.
- `glide_speed` wird in den Prüfungen als `0,000 m/s` mitgeschrieben — die Anzeige taugt nicht
  als Messwert (nur informativ, keine Abnahme darauf).
- Issue #11 (Hub-Teil nicht gepusht) geprüft und geschlossen: `modules.json` auf GitHub hat
  **49 Module**, `seg_modules.py`, `t206/t209_test.py` sind da.
