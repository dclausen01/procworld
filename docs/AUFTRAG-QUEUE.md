# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 17.12.2026, 08:50. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
abgeschlossenen Ticket nimmt er **selbst** das nächste aus dieser Liste.

## Regel für den Baumeister (Claude)

1. Nach dem Commit eines Tickets weitermachen: Diese Datei lesen, den **ersten offenen Eintrag**
   nehmen, zu dem es noch **keinen** Branch gibt (`git branch -a | grep -i "<nummer>"`), und ihn
   bauen.
2. Ein Eintrag gilt als erledigt, wenn er hier **nicht mehr steht** (abgenommene Tickets stehen unten).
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
| 1 | T478 | **Bogenhand (links) umdrehen: Handruecken links, Finger rechts** (Fehlerbild Dennis 19.12.) | Fehlerbild Dennis 19.12. |
| 2 | T479 | **Beim Schwimmen Blick nach unten: verzerrter Koerper aus dem Bild** (EgoBody beim Schwimmen ausblenden) | Fehlerbild Dennis 19.12. |
| 3 | T366 | **Nur noch Hinweis „Zu steil — mit Kletterausrüstung möglich"** (1×/10 s); Klettern = T78 erledigt, Kletterhaken entfällt | Entscheid Dennis 20.12. |
| 4 | T368 | Nachtlager am Feuer | aus dem Plan |
| 5 | T324 | Ein Bewohner je Insel | nur vorgemerkt |
| 6 | T396 | Feuer-Optik (Glutkern, Funken, Bodenlicht) | **freigegeben** (Dennis 19.12.) |
| 7 | T456 | **Schlittenfahren im Winter** (Idee Dennis, 16.12.; Entscheidungen im Ticket: frei am Hang, selbst bauen) | Ende der Kette |
| 8 | T469 | Schwefel 12 % / Kohle 16 % statt 6,3/9,6 beim Steinesammeln | **freigegeben** (Dennis 19.12.) |

## Erledigt (abgenommen, nicht neu bauen)

T414, T447, T430, T449, T451, T452, T448, T453, T454, T426, T462, T457, T460, T459, T455, T427,
T461, T428, T320, T463, T464, T458, T330, T331, T332, T333, T334, T465, T239, T241, T335, T466, T325, T321, T322

T467 Hand undurchsichtig, T468 Tutorial reihenfolge-frei, T473 Rezeptmenue/Widescreen (19.12.), T476 Hub-Stottern draussen (Strahl nach oben; Sichtprobe mit 3 Spielern noch offen, kein Neubau)
T475 Gelaende-Zeichnung robuster (Becken-Aufschuettung 27 m -> 3,69 m; Selbstheilung GELAENDE-WARN), T477 PvP (beidseitige Einwilligung), T367 Kartenmarkierungen (19.12.)
T472 Start-Hoehle auf der Heimatinsel (40 von 40 Welten genau eine), T471 Hand beim Schwimmen weg/Bob beim Gehen/Faust an der Maehne, T470 Minispiel 'Dungeon des Grauens' ueber leuchtenden Stein in der Start-Hoehle (19.12.)
T323 Leuchtturm (Tropen/Nord, Fernlicht 3500 m) und Aussichtsturm (Mischwald/Fels, Leiter, 600 m Aufdeckung) + Leuchttuerme im Hub (20.12.)
