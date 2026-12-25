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
| 1 | T508 | **Koop: Feld/Muehle/Ofen/Bienenkorb behalten Inhalt; Bettschlaf-Reife; Erzader `_pending`** | Review R5/R16/R36 |
| 2 | T509 | **Ponys: Herde 10-km-Welt, zahme Heimat-Ponys bleiben, ridden zuruecksetzen** | Review R6/R13/R14/R32 |
| 3 | T510 | **Drache: Flug speichern, besiegter Drache bleibt weg, Auslegen zieht eins ab** | Review R7/R24/R30 |
| 4 | T511 | **Menue/Textfelder/Bambus: Rezept-Freischaltung, K/J/H/Esc im Textfeld, Bambus bei vollem Holz** | Review R8/R9/R17/R29 |
| 5 | T512 | **Hub-Link: nach Ablehnung weiter versuchen** | Review R10 |
| 6 | T513 | **Koop: Erz nach Segmentwechsel; lokal behaltene Module abstreissbar/resync** | Review R11/R23/R37 |
| 7 | T514 | **Gefaellte Baeume in Kachelwelten: Radius-Kopie (zuerst messen)** | Review R12 |
| 8 | T515 | **10-km-Welt: 2-4 Hoehlen Heimatinsel + mehr Erzquellen** | Review R18, Dennis 22.12. |
| 9 | T517 | **Laden auf fremder Insel: Inselklima + Bett-Aufwachpunkt** | Review R19/R28 |
| 10 | T518 | **Bauen: Abriss mit vollem Gepaeck, Verschieben umgeht Regeln/rastet ein** | Review R20/R21/R22 |
| 11 | T519 | **Turmwand-Fenster Hoehe; Fenster/Tuerfluegel im Gehege** | Review R39/R38 |
| 12 | T520 | **Koop: Lichtschutz nur fuer lichtscheue Arten** | Review R25 |
| 13 | T522 | **Spielstand: Ofen-Hitze, Kochen, kaputter Stand Rueckfall** | Review R34/R35/R46 |
| 14 | T523 | **Texte: F1-Spickzettel (31 Fehler) in test.sh, Meldungen, Eselbeutel, Doku** | Review R33/R41/R42/R51 |
| 15 | T524 | **Segmentwechsel: Asche/Pfeile, Vulkan-Silhouette, Fundstuecke sichtbar** | Review R40/R44/R43 |
| 16 | T525 | **Hoehle: unsichtbare Staemme; Gegner ohne Hoehe** | Review R45/R49 |
| 17 | T526 | **Hub-Welt ueber 2 Adressen; abgerissene Heimsteine** | Review R47/R50 |
| 18 | T491 | **Floeten-Melodien mit Wirkung** (Lockruf, Wiegenlied, Nebellied, Nachtwaechter-Lied; 1-8) | Flöte 1 |
| 19 | T492 | **Notenblaetter finden** (4 Melodien in Ruinen/Hoehlen; wirkt erst mit Blatt; F1 zeigt Tasten) | Flöte 2, braucht T491 |
| 20 | T493 | **Vogelantwort** (Vogel im Mischwald/Moor, Papagei in Tropen; 2-3 Toene) | Flöte 3, nett |
| 21 | T494 | **Duett im Koop** (Hub `note`, Note ueber dem Kopf, Spielmann-Zeile) | Flöte 4, braucht T491 |
| 22 | T495 | **Hirtenfloete aus Bambus** (G3-G4, Reichweite 20 m) | Flöte 5 |
| 23 | T496 | **Tanz der Katze, Hund Kopf schief** (bei Floetenmusik) | Flöte 6 |
| 24 | T484 | **Wanderhändler mit Boot** (jeden 3. Spieltag, seltene Ware) - braucht T324 | Vorschlag 2, nützlich |
| 25 | T487 | **Steinmännchen als Wegmarke** (Modul `cairn`, Symbol auf Karte) | Vorschlag 7 |
| 26 | T488 | **Hängematte** (Nickerchen 20 s: 1/4 Herz, volle Ausdauer) | Vorschlag 8 |
| 27 | T489 | **Sternschnuppen mit Wunsch** (nachts, 1x je Nacht eine Zeile) | Vorschlag 11, winzig |
| 28 | T501 | **Hoehlen selbst graben (Stollen mit der Spitzhacke)** (V1: 20 Hiebe oeffnen, 1 m je Hieb, max 20 m, Erzadern, im Hub sichtbar) | Idee Dennis 21.12., gross |
| 29 | T527 | **Grafik G1: kein weisser Saum um Halme/Dinge vor Wasser** | Grafik-Entwurf G1, klein |
| 30 | T528 | **Grafik G2: Schaum am flachen Strand schmal statt weisser Teppich** | Grafik G2, nach T527 |
| 31 | T529 | **Grafik G3: Baeume/Buesche wiegen sich im Wind** (Ausschlag nach Windstaerke) | Grafik G3 |
| 32 | T530 | **Grafik G4: Schattenseiten nicht fast schwarz (Bodenlicht des Himmels)** | Grafik G4 |
| 33 | T531 | **Grafik G5: Gras feiner (nicht dichter), am Fuss in Bodenfarbe** | Grafik G5, mittel |
| 34 | T532 | **Grafik G6: Rauschen aus Textur (spart Bildzeit; Messung auf Dennis' Mac)** | Grafik G6 |
| 35 | T533 | **Grafik G7: Sonnenscheibe/Schattenlicht trennen (spart; Messung auf Dennis' Mac)** | Grafik G7 |
| 36 | T534 | **Grafik G8: Felswaende ohne Schlieren** | Grafik G8, nach T532 |
| 37 | T535 | **Grafik G9: leichtes Bodenrelief im Nahbereich** | Grafik G9, nach T532 |
| 38 | T536 | **Grafik G10: Preset 'Sparsam' aufwerten (Kantenglaettung, Schattenflecken)** | Grafik G10 |
| 39 | T548 | **Alle Inseltypen mit eigener Gelaendeform/Wasser/Wald** (Nord hoch/schroff+Seen, Tropen flach/dicht, Fels schroff, Mischwald sanft, Heimat/Vulkan unveraendert) | Wunsch Dennis 23.12., gross; nach T547 |
| 40 | T558 | **Bildzeit Moorwald: +16 % llvmpipe** - erst auf dem Mac messen, dann LOD/Schatten aus Fernbaeume (Dichte >= 1,5x bleibt) | Folge T547, klein |
| 41 | T559 | **Geisterkueste nach dem Entladen (6193 Pixel alter Nachbar bleibt)** - crossing_check Zeile gruen machen | Fund T557-Abnahme, klein |
| 42 | T560 | **Boden an verdrehten Zellen 10-17 cm neben dem gerechneten** (gezeichnet vs. height_at angleichen; Spalt am Turm) | Fund T548, klein |
| 43 | T549 | **Gegner ueberall verdoppeln (Drache unveraendert)** (IslandEnemies.COUNTS x2; Zusaetze/Crowd/Cap bleiben; auch alte Welten) | Wunsch Dennis 23.12., klein |
| 44 | T550 | **Regel 2X: jede Aufgabe braucht doppelt so viel Verfuegbares (Gegner/Dinge) wie verlangt** + Pruefstand aufgaben_reserve_check | Entscheid Dennis 23.12., klein |
| 45 | T551 | **Schmelzofen: 1 Torf = 10 Holz, 1 Glutstein = 20 Holz** (PEAT_HEAT 10, EMBER_HEAT 20; Tests/Texte) | Wunsch Dennis 23.12., klein |
| 46 | T552 | **Rauchzeichen: 1 Torf aufs Feuer = dunkle Rauchsaeule 120 s** (Karte/Minikarte, im Koop sichtbar; Hub `smoke`) | Torf-Idee 1, Dennis 23.12. |
| 47 | T553 | **Raedercherfisch: 1 Fisch + 1 Torf am Feuer -> heilt sofort ALLE Herzen, 10 min satt** | Torf-Idee 2, Dennis 23.12. |
| 48 | T554 | **Torfsoden-Wand (Bauen, 3 Torf) mit Daemmung: mit Dach halb so schnelle Kaelte** | Torf-Idee 3, Dennis 23.12. |
| 49 | T555 | **Torf-Erde: Feld mit 1 Torf duengen (30 % schneller, +1 Korn)** | Torf-Idee 4, Dennis 23.12. |
| 50 | T556 | **Hoehlen leichter finden: mind. 1 je Insel (60 m/35 Grad wie Heimat), markanter Eingang, Karte/Minikarte + Ankuendigung, Bewohnertipp** | Rueckmeldung Dennis 23.12., mittel |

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
T490 Floete wird gehalten (rechte Hand greift das Rohr; Fenster/Bob/Schwimmen) (22.12.)
T497 Rezeptsuche im Rezeptmenue (filtert je Zeichen, 3 Fenstergrößen) (22.12.)
T498 Fischernetz 75 % + grosse Meldung "Fisch gefangen!"; 5 Anzeigenamen ergaenzt; Hub trade.json (22.12.)
T499 Bogen beim Spannen auf die linke Seite (zu Fuss und im Sattel) (22.12.)
T500 Briefmoewe ausgebaut (Empfaengerliste, 250 Zeichen, Briefe warten im Hub/weltweit, Kasten auf jeder Insel; mail_test 23 OK) (22.12.)
T521 'Beenden und ersetzen' speichert wie Fensterschliessen (updater_save_check 7/7 Holz; 22.12.)
T503 Mac-Updater: App vom Terminal geloest (eigene Sitzung), Fenster schliesst sich selbst (updater_mac_check OK) (22.12.)
T502 Aussichtsturm am Hang: Leiterfuss + Pfosten folgen dem Gelaende bis zum Boden (landmark_check hang/turm OK; 22.12.)
T516 Bogen auf dem Pony ungespannt links, Maehnen-Hand rechts (ego_hands_check t516 OK; 22.12.)
T504 Solo-Spielstand fuehrt gezaehmte Tiere + Erzadern (solo_save_check OK; 22.12.)
T505 Inselaufgaben zaehlen nach der echten Ueberfahrt (Vorbau; island_quest_check OK; 22.12.)
T506 Ohnmacht/ Niederlage/ Heimstein beenden Boot, Schlitten, Sattel, Leiter, Flug; Hoehle im Spielstand (travel_end_check OK; 22.12.)
T507 Koop: Beenden verliert weder Handelspfand noch offline Gesammeltes (leave_save_check OK; 22.12.)
T537 Aufgelegter Pfeil zeigt zum Fadenkreuz (Schaft 2,4 Grad statt 87; ego_hands beidseitig OK; 23.12.)
T538 Bauen am Hang: innen auf der Platte, kein Gelaende/Erdstreifen im Raum, Sockel/Wandfuss buendig (slope_room_check OK; 23.12.)
T539 Honig 10 statt 20 Echtminuten (0,25 je Spielstunde, Kappe 3 nach 30 min; 23.12.)
T540 Waffen-Veredelungen am Modell sichtbar (9 Veredelungen, Bogen Federn/Griff/Sehne/Spitzen; veredelung_look_check OK; 23.12.)
T541 Eintoepfe gleich behandelt: Ergebnis immer ins Gepaeck, Topf lehnt nicht mehr ab, Hinweise nennen das Gericht (23./24.12.)
T542 Eintopf wirkt: Ausdauer wird nicht verbraucht (Sprint/Sprung/Klettern/Schwimmen kostenlos, 20 s; 24.12.)
T543 Bogen, Sehne und Pfeil in einer Flucht (Variante C: 3,4 statt 43,4 Grad; 24.12.)
T546 Kartentitel kurz (nur Name + Tasten; Bedienung steht unter F1) (24.12.)
T545 Herzen wachsen halb so schnell nach (1 Herz in 40 s; Thymian im Sitzen 20 s) (24.12.)
T544 Hinweis-/Meldungstexte gekuerzt, zweizeilig ohne Abschneiden (Thymian 'Herzen erholen sich im Sitzen ...'; 24.12.)
T547 Moorinsel mooriger (flach 58 m, 6-16 Tuempel, Bäume 2,17x, Boden 34 % dunkler; Bildzeit +16 % offen -> T558) (24.12.)
T557 Kein Einfrieren beim Inselwechsel (Vorbau-Lock behoben; 1,68x statt 2,25x; crossing_freeze_check OK; 24./25.12.)
