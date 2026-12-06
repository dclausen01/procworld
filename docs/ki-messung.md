# KI-Messung — alter Stand (T310)

Ausgangswerte der Gegner-KI, gegen die T311–T314 ihre Gegenprobe führen. Erzeugt mit
`procworld-server/tools/ai_metrics.py --md` (Hub `295fcb5`, Stand nach T254), Seed 1,
je Art 20 Begegnungen, Nacht, keine Module. Laufzeit 0,5 s, zwei Läufe byte-gleich.

**Bot-Muster je Begegnung:** anlaufen (3 m/s bis 10 m vor die Heimat) → seitlich (3 m/s, 4 s)
→ zurückweichen (2 m/s, 4 s) → stehen (5 s) → wegsprinten (7 m/s, 2 s) → Sichtverlust (Sprung
auf die Gegenseite, 58 m von der Heimat) → 10 s beobachten. Je Begegnung 3 Kreaturen um eine
Heimat (Wächter: die 2 einer Ruine).

| Art | Geradheit Anlauf (Weg/Luftlinie) | direkte Linie (< 10°) | davon abseits des Revierrands | Zeit zwischen Angriffen | Zeit im Nahkampfabstand | kleinster Winkel zweier Angreifer | zur letzten Sichtung |
|---|---|---|---|---|---|---|---|
| Nachtkreatur (`-`) | 1,028 (n=58) | **56,2 %** | 100,0 % | 2,76 s (n=137) | 26,9 % | 7,1° (n=3108 Takte) | 0 von 20 |
| Steinlaeufer (`runner`) | 1,014 (n=59) | **99,2 %** | 100,0 % | 2,57 s (n=301) | 64,7 % | 7,0° (n=3269 Takte) | 0 von 20 |
| Waechter (`guard`) | 1,001 (n=40) | **100,0 %** | 100,0 % | 13,07 s (n=40) | 20,3 % | 24,3° (n=2797 Takte) | 0 von 20 |
| Schattenwolf (`wolf`) | 1,009 (n=60) | **100,0 %** | 100,0 % | 1,64 s (n=481) | 60,8 % | 6,9° (n=3468 Takte) | 0 von 20 |
| Bergriese (`giant`) | 1,001 (n=17) | **100,0 %** | 100,0 % | - s (n=0) | 2,8 % | 9,5° (n=621 Takte) | 0 von 20 |

## Was die Zahlen sagen

- **Mechanischer Anlauf bestätigt:** Abseits des Revierrands laufen alle fünf Arten zu
  **100 %** in direkter Linie, die Geradheit liegt bei **1,001–1,028**. Die 56 % der
  Nachtkreatur kommen nur vom Gleiten an der 18-m-Reviergrenze (krumm, aber kein Bogen).
  T311 sollte deshalb „direkte Linie abseits des Revierrands" prüfen.
- **Keine Abstimmung:** Zwei Angreifer stehen im Mittel **7°** auseinander (Wächter 24°), sie
  drängen sich also auf derselben Seite. Das ist der Ausgangswert für T313 (Soll ≥ 90°).
- **Kein Suchen:** In **0 von 20** Begegnungen läuft eine Kreatur zur letzten Sichtung
  (T312). Gesucht wird heute nur nach einem Pfeiltreffer (T224).
- **Angriffstakt:** Wolf **1,64 s**, Nachtkreatur 2,76 s, Steinläufer 2,57 s. Der Wächter
  kommt an den ausweichenden Bot kaum heran (13 s), der Riese nie (0,8 m/s).
- **Hinweis für T311:** Die Abnahme „Wolf ≥ 1,4 s zwischen zwei Angriffen" ist heute schon
  erfüllt (1,64 s) und taugt so nicht als Gegenprobe. Mit 0,6–1,2 s Pause ergeben sich etwa
  2,2–2,8 s; die Schwelle sollte bei **≥ 2,2 s** liegen.

## Gegenprobe des Messstands

`ai_metrics.py --selbsttest` rc=0: Ein künstlicher Bogen (+25° auf jeden Schritt) senkt die
direkte Linie bei allen Arten von **100 %** auf **0 %** und hebt die Geradheit, zum Beispiel
bei der Nachtkreatur von 1,028 auf 1,125. Danach ist die Tabelle wieder byte-gleich. Der Stand
misst also, was er messen soll.

## Nachtrag T313/T314 (06.12.2026)

`ai_metrics.py` misst zusätzlich (Seed 1, 20 Begegnungen je Art):

| Art | Winkel der drei (alt → neu) | höchstens Kreaturen je Sekunde (alt → neu) | Rollenwechsel |
|---|---|---|---|
| Nachtkreatur | 14,5° → **93,9°** | 3 → **1** | 4,3–5,8 s |
| Steinläufer | 9,7° → 64,5° | 3 → 1 | 4,3–5,8 s |
| Schattenwolf | 21,4° → 111,1° | 3 → 2 | 4,1–5,8 s |

„Winkel der drei" = kleinster Winkelabstand zweier Kreaturen um den Spieler, nur Takte mit allen drei jagend in ≤ 8 m
und dem Spieler im Revier. Flankierer zählen nicht als Anlauf (Geradheit/direkte Linie gelten für Angreifer).
