# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 15.12.2026, 14:23. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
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
| 1 | T414 | Drachen schwimmend aufnehmen | Fehler, klein |
| 2 | T447 | **Echte Koerper** — Figur fuer Mitspieler, eigener Koerper in Ego-Sicht (keine dritte Person) | gross |
| 3 | T430 | Update aus der App auf macOS wirklich ersetzen | Fehler, wichtig fuer Dennis' Mac |
| 4a | T449 | Segelboot: kein Ruderschlag-Ton ohne Ruder (dumpfer Schlag im Takt) | Ton, klein |
| 4b | T451 | **Koerper-Nachbesserung**: Fuesse im Hang, Haende bei leerer Hand/Bogen | Nachbesserung zu T447 |
| 4c | T452 | **Autopilot ueber Segmentgrenzen** (Meerueberquerung) | Fehler, Dennis 15.12. |
| 4 | T448 | **Nachbarinseln abwechslungsreich** — neue Version types2, alte Welten bleiben | neu genehmigt |
| 4d | T453 | **Mac-Download 0 Bytes**: Protokoll + Download ueber curl | Fehler, Dennis 15.12. |
| 4e | T454 | Moor-Nebel: Kreatur auf 10 m sichtbar, T306-Zeile rot | Fehler, vorbestehend |
| 5 | T426 | Wege **sparsam**, Landmarken, Kleinkram | genehmigt, hinten |
| 5t | T462 | **Mac-Update Ende-zu-Ende** (wie T453/T430 auf dem Mac ankommen; updater.log) | Fehler, Dennis 16.12. |
| 5a | T457 | Hieb trifft durch Fenster/Waende hindurch (Sichtlinie fehlt) | Fehler, Dennis 16.12. |
| 5f | T460 | Startabfrage zaehlt Weltaufbau in die 2-s-Grenze (Nebenbefund T455) | Fehler, klein |
| 5e | T459 | Steinstufe nicht begehbar (stone_parts_check rot, vorbestehend) | Fehler, vorbestehend |
| 5b | T455 | Update-Suche haengt im Pausenmenue (Updater tickt nicht bei pausiertem Baum) | Fehler, gemeldet |
| 6 | T427 | Dach-Fixing: Walmdach, L-Form → zwei Satteldächer | Optik |
| 6b | T461 | **Wassermuehle baubar machen** (Rezept in HIDDEN, Fluss-Abfrage fehlt im Spiel) | Nebenbefund T429 |
| 7 | T429 | Mühlen animiert: Flügelrad und Wasserrad drehen | Optik |
| 8 | T320 | Ortsgebundene Ressourcen je Inseltyp (Frostkristall, Torf, Obsidian, …) | Etappe 3, braucht Material-Unlock |
| 9 | T330–T335 | **Neue Gegner**: Krabbenpanzer, Frostwolf, Sumpfechse, Klippenadler, Glutgeist, Drache | Etappe Beute (braucht T425) |
| 10 | T325 | Veredelungen (Obsidian, Glutklinge, Federn, Echsenhaut, Frostsehne, Panzerplatte, Feuerschild) | Etappe Beute, braucht T330–T335 |
| 11 | T321 | Kräuter aus Blumen, je Jahreszeit und Insel | aus dem Plan |
| 12 | T322 | Inselquests mit Belohnung | aus dem Plan |
| 13 | T323 | Ein Bauwerk je Insel als Ziel: Leuchtturm, Aussichtsturm | aus dem Plan |
| 14 | T366 | Klettern über 45° | aus dem Plan |
| 15 | T367 | Eigene Kartenmarkierungen | aus dem Plan |
| 16 | T368 | Nachtlager am Feuer | aus dem Plan |
| 17 | T428 | Hub-Katalog (modules.json) beim Release mitliefern + Wächter | Fehlerbehebung, klein |
| 18 | T324 | Ein Bewohner je Insel | nur vorgemerkt |
| 19 | T396 | Feuer-Optik (Glutkern, Funken, Bodenlicht) | **nur auf Freigabe von Dennis** |
| 19b | T458 | **Gatter in den Zaun** (Idee Dennis 16.12.) | neu, mittel |
| 20 | T456 | **Schlittenfahren im Winter** (Idee Dennis, 16.12.; zwei offene kleine Fragen im Ticket) | neu, Ende der Kette |
