# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 10.12.2026, 21:10. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
abgeschlossenen Ticket nimmt er **selbst** das nächste aus dieser Liste.

## Regel für den Baumeister (Claude)

1. Nach dem Commit eines Tickets weitermachen: Diese Datei lesen, den **ersten offenen Eintrag**
   nehmen, zu dem es noch **keinen** Branch gibt (`git branch -a | grep -i "<nummer>"`), und ihn
   bauen. Die Liste unten enthält **nur noch offene** Tickets — abgenommene nicht neu bauen.
2. Ein Eintrag gilt als erledigt, wenn er hier **nicht mehr steht**.
3. Ein Ticket **überspringen**, wenn dort „blockiert durch <Ticket>" steht und der Blocker offen ist.
4. `docs/TICKETS.md` **nicht** ändern. Fortschritt, Messwerte und Abweichungen in die eigene
   Abschlussnachricht schreiben.
5. **Eine Godot-Prüfung gleichzeitig.** Meine Abnahme läuft im Hauptbaum (`/root/Projekte/procworld`);
   wenn dort eine Prüfung läuft, kurz warten, nicht parallel messen.
6. Neue Skripte mit `class_name` → vor der eigenen Prüfung `godot --headless --path . --import`.
7. Kein Push, kein Release, kein Deploy — das macht Hermes.

## Offen (in dieser Reihenfolge)

| # | Ticket | Kurz | Hinweis |
|---|--------|------|---------|
| 0 | T358 | Mehr Gegner: +60 % je Segment, Grenze 48 im Koop (Ticket steht, Pruefung vorhanden) | zuerst, Dennis will mehr Gegner |
| 0 | T410 | Kälte deutlicher: blauer Rand-Flash alle 2 min, Schaden 20 → 40 s | nach T408 |
| 1 | T412 | Gegenstands-System (Kategorien/Ablage/Darstellung), Fischernetz als Pilotfall | VOR T411 |
| 2 | T411 | Kleidung: Mantel/Mütze/Handschuhe, Kältegrenze −5 → −10 °C, Felle | groß, nach T410 |
| 2 | T408 | 6 Module beim Wiederverbinden stumm verloren (Log zeigt 21 -> 31 -> 42) | zuerst: Datenverlust |
| 1 | T407 | Wildkorn in der Welt + Beet ohne Holz (Faser 3 statt Holz 2) | nach T406 |
| 2 | T406 | Kornfeld als Beet mit Einfassung statt Holzkasten | klein, nach T403 |
| 2 | T404 | Welten loeschen im Startmenue (Papierkorb, Hub mit Anlege-Passwort) | nach T403 |
| 2 | T403 | Mehr Orte: Fischerhuette, Einsiedlerhuette, Signalstein, Schiffswrack | nach T358 |
| 2 | T380 | Flüsse als Einkerbungen, nur neue Welten | **läuft** (Branch `t380-fluesse`, Stufe 1) |
| 2 | T381 | Wasserfall mündet in ein Gewässer, oberer Anschluss verblendet | nach T380 |
| 3 | T398 | Gras 22 Uhr zu hell gegen den Untergrund (gemessen 5,952 statt <= 1,18) | Messung zuerst |
| 4 | T400 | Ausdauer: Sprint kostet, Sättigung wirkt (+25 %/+50 %) | nach T384 |
| 5 | T401 | Kältegrenze: gefühlte Temperatur, Stufen, Brot +5 K | nach T400 |
| 6 | T384 | Sättigung statt Hunger (Brot länger, Koop-Buff) | nach T383 — das liegt in Abnahme |
| 5 | Laubbäume | schwebende Kronen, kahle Äste, zu dunkles Grün | Ticketnummer in TICKETS.md prüfen |
| 6 | T396 | Feuer-Optik (Glutkern, Farbverlauf, Funken) | **nur wenn Dennis es freigibt** — Vorschlag |


| 9 | T413 | Ausdauer-Leiste dicker (11 px), tiefer, Schrift bündig mit Thermometer | bewusst zuletzt |


| 10 | T414 | Drachen schwimmend aufnehmen (Angebot war im Wasser abgeschaltet) | kann nach hinten |


| 5a | T415 | Grundkarte ab Start (Küstenlinie), Aussichtsturm deckt die ganze Heimatinsel auf | nach T412 |


| 4a | T416 | Tab-Menü: linke Spalte ≤ 460 px, Hinweise umbrechen, Rezeptspalten +25 % | nach T415 |


| 6 | T417 | Flüsse natürlicher: Mäander, mehr See-Abflüsse, Quellen im Hochgebirge | nach T412 |

## Abgenommen und ausgeliefert (nicht neu bauen)

T375 Kartenmeer (2944) · T376 Autopilot (2945) · T379 Pause-Menü (2946) · T393 weather_check (2947) ·
T385 Feuer animiert (2947) · T387 Saisons (2948) · T369+T386 Hinweise (2948) · T382 Erkenntnisse
(2949) · T394 Sprung ins Wasser (2949) · T395 Fokus Startbildschirm (2950) · T388 Boden-Ebenen (2943) ·
T383 Brot-Kette (in Abnahme).

## Offene Blocker (nicht bauen, bis gelöst)

- **T304 Birke**: Herbstfarbe 77° statt ≤ 65° — beim Autor, Merge zurückgerollt.
- **`grass_night_check` Mittag-Zeile**: veraltete Erwartung, Umstellung beim Autor beauftragt.