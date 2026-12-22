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

8. **Seit 22.12.2026 arbeitest Du mit Claude Opus 5.6.** Dieses Modell denkt und plant besser als 5.5 — nutze
   das: vor jedem groesseren Ticket kurz selbst einen Plan machen (Zerlegung, Risiken, Pruefungen), bei
   Bedarf Teilaufgaben an **Subagents** auslagern (nur lesende Suche/Analyse und Prueflaeufe; **eine
   Godot-/Renderpruefung gleichzeitig**, keine Subagents, die parallel rendern oder committen), und
   Pruefungen, die sich unabhaengig fahren lassen, an einen Subagent geben statt alles selbst hintereinander
   zu machen. Regeln 1-7 gelten weiter (der letzte Commit je Ticket bleibt bei Dir im Hauptbaum).

## Offen (in dieser Reihenfolge)













| # | Ticket | Kurz | Hinweis |
|---|--------|------|---------|
| 1 | T490 | **Floete wird gehalten** (rechte Hand greift das Rohr; Fehlerbild Dennis 21.12.) | Fehlerbild Dennis 21.12. |
| 2 | T497 | **Rezeptsuche oben im Rezeptmenue** (tippen filtert Rezepte sofort) | Wunsch Dennis 21.12. |
| 3 | T498 | **Fischernetz 75 % Fangchance + grosse Meldung „Fisch gefangen!"** | Wunsch Dennis 21.12. |
| 4 | T499 | **Bogen beim Spannen links** (Bogenhand+Bogen links der Mitte, Zughand rechts; Sattel und zu Fuss) | Fehlerbild Dennis 21.12. |
| 5 | T500 | **Briefmoewe ausbauen** (Empfaenger waehlen, 250 Zeichen, Briefe speichern/zustellen wenn offline, Kasten auf jeder Insel) | Dennis 21.12. |
| 6 | T502 | **Aussichtsturm am Hang besteigbar** (Leiterfuss folgt dem Gelaende bis 1,2 m; Leiter sichtbar bis zum Boden) | Fehlerbild Dennis 21.12. |
| 7 | T503 | **Mac-Updater: Terminalfenster schliesst sich** (App vom Terminal abkoppeln + Fenster selbst schliessen) | Wunsch Dennis 21.12. |
| 8 | T491 | **Floeten-Melodien mit Wirkung** (Lockruf, Wiegenlied, Nebellied, Nachtwaechter-Lied; 1-8) | Flöte 1 |
| 9 | T492 | **Notenblaetter finden** (4 Melodien in Ruinen/Hoehlen; wirkt erst mit Blatt; F1 zeigt Tasten) | Flöte 2, braucht T491 |
| 10 | T493 | **Vogelantwort** (Vogel im Mischwald/Moor, Papagei in Tropen; 2-3 Toene) | Flöte 3, nett |
| 11 | T494 | **Duett im Koop** (Hub `note`, Note ueber dem Kopf, Spielmann-Zeile) | Flöte 4, braucht T491 |
| 12 | T495 | **Hirtenfloete aus Bambus** (G3-G4, Reichweite 20 m) | Flöte 5 |
| 13 | T496 | **Tanz der Katze, Hund Kopf schief** (bei Floetenmusik) | Flöte 6 |
| 14 | T484 | **Wanderhändler mit Boot** (jeden 3. Spieltag, seltene Ware) - braucht T324 | Vorschlag 2, nützlich |
| 15 | T487 | **Steinmännchen als Wegmarke** (Modul `cairn`, Symbol auf Karte) | Vorschlag 7 |
| 16 | T488 | **Hängematte** (Nickerchen 20 s: 1/4 Herz, volle Ausdauer) | Vorschlag 8 |
| 17 | T489 | **Sternschnuppen mit Wunsch** (nachts, 1x je Nacht eine Zeile) | Vorschlag 11, winzig |
| 18 | T501 | **Hoehlen selbst graben (Stollen mit der Spitzhacke)** (V1: 20 Hiebe oeffnen, 1 m je Hieb, max 20 m, Erzadern, im Hub sichtbar) | Idee Dennis 21.12., gross |

## Erledigt (abgenommen, nicht neu bauen)

T414, T447, T430, T449, T451, T452, T448, T453, T454, T426, T462, T457, T460, T459, T455, T427,
T461, T428, T320, T463, T464, T458, T330, T331, T332, T333, T334, T465, T239, T241, T335, T466, T325, T321, T322

T467 Hand undurchsichtig, T468 Tutorial reihenfolge-frei, T473 Rezeptmenue/Widescreen (19.12.), T476 Hub-Stottern draussen (Strahl nach oben; Sichtprobe mit 3 Spielern noch offen, kein Neubau)
T475 Gelaende-Zeichnung robuster (Becken-Aufschuettung 27 m -> 3,69 m; Selbstheilung GELAENDE-WARN), T477 PvP (beidseitige Einwilligung), T367 Kartenmarkierungen (19.12.)
T472 Start-Hoehle auf der Heimatinsel (40 von 40 Welten genau eine), T471 Hand beim Schwimmen weg/Bob beim Gehen/Faust an der Maehne, T470 Minispiel 'Dungeon des Grauens' ueber leuchtenden Stein in der Start-Hoehle (19.12.)
T323 Leuchtturm (Tropen/Nord, Fernlicht 3500 m) und Aussichtsturm (Mischwald/Fels, Leiter, 600 m Aufdeckung) + Leuchttuerme im Hub (20.12.)
T478 Bogenhand (links) richtig herum (Handruecken links, Finger rechts), T479 EgoBody beim Schwimmen ausgeblendet (20.12.)
T366 Hinweiszeile 'Zu steil - mit Kletterausruestung moeglich' (1x/10 s; Klettern selbst = T78), T368 Nachtlager am Feuer (E schlaeft bis 06:00) + Turm-Hinweis 'E - E' korrigiert (21.12.)
T396 Feuer-Optik (Farbverlauf weiss/gelb/orange/rot, 3 Funken, Glutbett rot), T456 Schlitten (bauen, auslegen, fahren auf Schnee, im Hub sichtbar) (21.12.)
T469 Schwefel 12 % / Kohle 16 % beim Steinesammeln (gemessen 12,54 / 15,38 % ueber 10 000 Steine; 21.12.)
T324 Bewohner je Insel (4 Leute, Dialog, 12 Tausch-Angebote, Karten-Tipps), T480 Katze, T481 Floete, T482 Wetterfahne (Modul weathervane), T483 Huetehund; PR #28 (Till: support_of-Zwischenspeicher, Minimap-Scheiben, Knotenprofil) (21.12.)
T485 Briefmoewe (Briefkasten, ein Brief je 60 s, Hub mail), T486 Packesel (Beutel 8 Faecher, folgt) (21.12.)
