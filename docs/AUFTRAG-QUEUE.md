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
| 1 | T515 | **10-km-Welt: 2-4 Hoehlen Heimatinsel + mehr Erzquellen** | Review R18, Dennis 22.12. |
| 2 | T517 | **Laden auf fremder Insel: Inselklima + Bett-Aufwachpunkt** | Review R19/R28 |
| 3 | T518 | **Bauen: Abriss mit vollem Gepaeck, Verschieben umgeht Regeln/rastet ein** | Review R20/R21/R22 |
| 4 | T519 | **Turmwand-Fenster Hoehe; Fenster/Tuerfluegel im Gehege** | Review R39/R38 |
| 5 | T520 | **Koop: Lichtschutz nur fuer lichtscheue Arten** | Review R25 |
| 6 | T522 | **Spielstand: Ofen-Hitze, Kochen, kaputter Stand Rueckfall** | Review R34/R35/R46 |
| 7 | T523 | **Texte: F1-Spickzettel (31 Fehler) in test.sh, Meldungen, Eselbeutel, Doku** | Review R33/R41/R42/R51 |
| 8 | T524 | **Segmentwechsel: Asche/Pfeile, Vulkan-Silhouette, Fundstuecke sichtbar** | Review R40/R44/R43 |
| 9 | T525 | **Hoehle: unsichtbare Staemme; Gegner ohne Hoehe** | Review R45/R49 |
| 10 | T526 | **Hub-Welt ueber 2 Adressen; abgerissene Heimsteine** | Review R47/R50 |
| 11 | T491 | **Floeten-Melodien mit Wirkung** (Lockruf, Wiegenlied, Nebellied, Nachtwaechter-Lied; 1-8) | Flöte 1 |
| 12 | T492 | **Notenblaetter finden** (4 Melodien in Ruinen/Hoehlen; wirkt erst mit Blatt; F1 zeigt Tasten) | Flöte 2, braucht T491 |
| 13 | T493 | **Vogelantwort** (Vogel im Mischwald/Moor, Papagei in Tropen; 2-3 Toene) | Flöte 3, nett |
| 14 | T494 | **Duett im Koop** (Hub `note`, Note ueber dem Kopf, Spielmann-Zeile) | Flöte 4, braucht T491 |
| 15 | T495 | **Hirtenfloete aus Bambus** (G3-G4, Reichweite 20 m) | Flöte 5 |
| 16 | T496 | **Tanz der Katze, Hund Kopf schief** (bei Floetenmusik) | Flöte 6 |
| 17 | T484 | **Wanderhändler mit Boot** (jeden 3. Spieltag, seltene Ware) - braucht T324 | Vorschlag 2, nützlich |
| 18 | T487 | **Steinmännchen als Wegmarke** (Modul `cairn`, Symbol auf Karte) | Vorschlag 7 |
| 19 | T488 | **Hängematte** (Nickerchen 20 s: 1/4 Herz, volle Ausdauer) | Vorschlag 8 |
| 20 | T489 | **Sternschnuppen mit Wunsch** (nachts, 1x je Nacht eine Zeile) | Vorschlag 11, winzig |
| 21 | T501 | **Hoehlen selbst graben (Stollen mit der Spitzhacke)** (V1: 20 Hiebe oeffnen, 1 m je Hieb, max 20 m, Erzadern, im Hub sichtbar) | Idee Dennis 21.12., gross |
| 22 | T527 | **Grafik G1: kein weisser Saum um Halme/Dinge vor Wasser** | Grafik-Entwurf G1, klein |
| 23 | T528 | **Grafik G2: Schaum am flachen Strand schmal statt weisser Teppich** | Grafik G2, nach T527 |
| 24 | T529 | **Grafik G3: Baeume/Buesche wiegen sich im Wind** (Ausschlag nach Windstaerke) | Grafik G3 |
| 25 | T530 | **Grafik G4: Schattenseiten nicht fast schwarz (Bodenlicht des Himmels)** | Grafik G4 |
| 26 | T531 | **Grafik G5: Gras feiner (nicht dichter), am Fuss in Bodenfarbe** | Grafik G5, mittel |
| 27 | T532 | **Grafik G6: Rauschen aus Textur (spart Bildzeit; Messung auf Dennis' Mac)** | Grafik G6 |
| 28 | T533 | **Grafik G7: Sonnenscheibe/Schattenlicht trennen (spart; Messung auf Dennis' Mac)** | Grafik G7 |
| 29 | T534 | **Grafik G8: Felswaende ohne Schlieren** | Grafik G8, nach T532 |
| 30 | T535 | **Grafik G9: leichtes Bodenrelief im Nahbereich** | Grafik G9, nach T532 |
| 31 | T536 | **Grafik G10: Preset 'Sparsam' aufwerten (Kantenglaettung, Schattenflecken)** | Grafik G10 |
| 32 | T558 | **Bildzeit Moorwald: +16 % llvmpipe** - erst auf dem Mac messen, dann LOD/Schatten aus Fernbaeume (Dichte >= 1,5x bleibt) | Folge T547, klein |
| 33 | T561 | **Hoehleneingang: schwarze Tuerflaeche steht als schwarzer Block frei vor dem Berg** - Felsrahmen/Steinbogen, buendig am Hang (zusammen mit T556) | Fehlerbild Dennis 28.12. |
| 34 | T562 | **Blick aus der Hoehle zeigt Meer/Ufer durch Wandluecke** - Gaenge dicht (Ecken, Decke), Aussenwelt drinnen aus, nur Eingang nach draussen | Fehlerbild Dennis 28.12. |
| 35 | T563 | **Hoehlengaenge gewundener**: 2-4 Knicke je Gang, wechselnde Breite/Hoehe, Nischen; dicht & begehbar | Wunsch Dennis 28.12. |
| 36 | T564 | **Esel folgt ueberall hin (Steigung 45 Grad, Hoehlen, Segmentwechsel) - nur nicht durchs Wasser** (bleibt am Ufer) | Wunsch Dennis 28.12. |
| 37 | T565 | **Hund folgt ueberall hin (auch Wasser/Hoehlen) - nur nicht ueber schneebedeckte Berge** (wartet am Schneerand) | Wunsch Dennis 28.12. |
| 38 | T566 | **Hund ist Quest-Ergebnis** (Heimat-Quest 'Der Huetehund', z.B. Zaun-Pferch) - neues Spiel ohne Hund | Wunsch Dennis 28.12. |
| 39 | T556 | **Hoehlen leichter finden: mind. 1 je Insel (60 m/35 Grad wie Heimat), markanter Eingang, Karte/Minikarte + Ankuendigung, Bewohnertipp** | Rueckmeldung Dennis 23.12., mittel |
| 40 | T567 | **world_vote_check: Testbots melden sich (Hub wirft Stumme nach 60 s)** - Flake unter Last; nur Test | Fund T511, klein |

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
T548 Jeder Inseltyp eigene Form/Wasser/Wald (Nord 270-288 m, Tropen 50 m + Lagunen, Fels 290-300 m, Mischwald 153-160 m); Umriss/Karte/Fundorte ueber config_of; 25.12.
T559 Geisterkueste war Einblendetext im Test, keine alte Insel - crossing_check/silhouette_check/umriss gehaertet, kein Spielcode geaendert, kein Release (25.12.)
T560 Rechenboden = Zeichenboden (gezeichnete Dreiecke; Abstand <= 0,3 cm statt bis 11,5 m; Turm am Hang 0,5 statt 10,7 cm; 25.12.)
T549 Doppelt so viele Gegner je Inseltyp, Drache bleibt 1, nie ueber 48; Hub neu gestartet (25.12.)
T550 Aufgaben-Reserve wird geprueft (aufgaben_reserve_check.sh in test.sh; Spiel unveraendert, T549 deckt es; 26.12.; kein Release)
T508 Modulinhalt ueberlebt Neuladen vom Hub (Ofen/Backofen/Feld/Bienenkorb/Brunnen/Topf), Bettschlaf zaehlt einmal, Erzader verfaellt nach 4 s und ist nach Inselfahrt verdrahtet (26.12.)
T509 Ponys bleiben, wo und wie sie sind (Herden um Start, Abstellort Heimat/Floete, Weiterreiten nach Abriss, Niederlage im Sattel; Hub 5122ed6) (26.12.)
T551 1 Torf = 10 Holz, 1 Glutstein = 20 (heat_e getrennt im Spielstand; Abbau nur ganze Stuecke) (26.12.)
T552 Rauchzeichen (1 Torf aufs Feuer, 120 s dunkle Saeule, Karte/Minikarte, Koop smoke; Hub b1d163a ausgerollt) (26.12.)
T553 Raeucherfisch (1 Fisch + 1 Torf am Feuer, 8 s, alle Herzen sofort, 10 min satt, handelbar; Hub e1398e1 ausgerollt) (26.12.)
T510 Drache: Flugdrache ueberlebt Speichern im Flug, besiegter Feuerdrache bleibt tot, Auslegen zieht 1 ab (Flugdrache/Schlitten) (26.12.)
T554 Torfsoden-Wand (Modul peatwall 4x3 m, 3 Torf; unter Dach + <=3 m: Frost-Uhr halb so schnell, 80 statt 40 s; Hub modules.json 68) (26.12.)
T555 Torf-Erde (1 Torf duengt leeres Feld: reif nach 37,2 statt 48,3 h, 4-6 statt 3-5 Korn; fert im Spielstand/Hub) (26.12.)
T512 Hub-Link: nach einer Ablehnung nicht mehr endgueltig aufgeben (3 Versuche, danach wieder online; endgueltig nur Passwort/Protokoll/unbekannte Welt/Name) (27.12.)
T513 Koop: Erzabbau nach der Ueberfahrt wieder verdrahtet; lokal behaltene Module immer abstreissbar (kein Material, Merkliste bereinigt), resync zeigt sie (27.12.)
T514 Gefaellte Baeume in Kachelwelten kein unsichtbares Hindernis mehr (Stammradius 0,00 statt 0,32 m; 28.12.)
T511 Tasten gehoeren dem Textfeld, Bambus-Rezepte waehlbar, Bambus auch bei vollem Holz; Interactions._same_target (28.12.)
