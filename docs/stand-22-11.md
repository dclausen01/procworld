# Stand 22.11.2026

Alles unten ist committet; `tools/test.sh` ist grün. Details und Messzahlen stehen je Ticket in `docs/TICKETS.md` (Abschnitt „Umsetzung und Bericht“).

## Fertig

| Ticket | Inhalt |
|---|---|
| T64 | Hoskins-Hash statt `fract(p*123.34)` in Wasser, Gelände, Wolken (Kachelmuster) |
| T65 | Bienenkorb folgt den Jahreszeiten (Winter 0, Sommer ×2), HUD-Hinweis |
| T66 | Gelände unter Bodenplatten per Shader ausgeblendet |
| T67 | Jahreszeitsprung taut/baut die Schneedecke |
| T68 | Werkstatt-Ruine (Zimmermannsplan) und Aussichtsturm (Verwitterte Karte) |
| T69 | Zweig BAUEN: Treppe, Lagerkiste (neues Inventarlimit), Kamin |
| T70 | Bett: Aufwachpunkt, Schlafen bis 06:00 |
| T71 | Karte (M) und Kompass |
| T72 | Handlaterne |
| T73 | Blumen im Winter aus, ungleichmäßiger verteilt |
| T74 | Ruderboot |
| T75 | Fenster ersetzt eine Wand |
| T76 | Saisonale Rohstoffe (Harz, Honig, Pilz, Eiskristall) und vier Rezepte |
| T77 | Gelände sanfter (`ridge_soft`) |
| T78 | Kletterausrüstung (bis 65°) |
| T79 | Ruinen und Boote mit der Bauteil-Maserung |
| T80 | Schnee haftet zusammenhängend bis ~54°, weiche Kanten (Teilbefund, siehe unten) |
| T81 | Werkzeug beim Schwimmen wegstecken |
| T82 | Bodenplatten: Unterbau und Schnittwand |
| T83 | Fotos nach `~/ProcWorld` |
| T84 | Randschürze am Weltrand (kein Durchblick mehr) |
| T85 | Instanzfarben, grobe Geländefarbe, geglättete Normalen, Fase der Bau-Module (Schattierung) |
| T86 | Weiche Tierbewegung |
| T89 | Tür sofort, Zielkegel, Sperrzeit, Knauf |

## Entscheidungen, die ich getroffen habe und die Dennis prüfen sollte

- **Inventarlimit (T69):** Das Spiel hatte keins. Jetzt 60 je Holz/Stein/Faser, jede Lagerkiste +40; Zusatzstoffe zählen nicht. Die Werte sind meine Annahme.
- **Taste M (T71):** Gehört jetzt der Karte; „Ton aus/an“ liegt auf **N**.
- **Geländeform (T77):** `ridge_soft` 0,30 (Land > 45°: 55,4 % → 31,4 %). Alte Spielstände laden mit 1,0 (altes Gelände), „Neue Welt“ mit dem sanften.
- **Unterbau (T82):** gratis (siehe Begründung im Ticket).
- **Saisonale Rezepte (T76):** je ein einfaches Rezept; die Verwendungen aus der Ticket-Tabelle (Bootsanstrich, längere Fackel, Tinktur, klares Fenster, hellere Laterne) sind nicht umgesetzt.
- **Steile Flanken (T80):** > 54° bleiben jetzt häufiger schneefrei als vorher.

## Grenzen (bekannt, nicht behoben)

- **T80:** Die Ticketthese „schneefreie Fläche unter der Schneegrenze sinkt“ ließ sich nicht messen (der alte Shader hatte im Messausschnitt unter 53° kaum welche). Messbar besser sind nur die Kanten (Median unter 3 m → 5,5–8,5 m). Die Screenshot-Flecken von Dennis kenne ich nicht; die rechteckigen Uferstreifen an Seen sind unverändert.
- **T78 / T2:** An **diagonalen** Flanken von ~55° lässt die Achsen-Rutschbewegung ein Hochlaufen ohne Ausrüstung zu (Altfehler). Fix würde das Laufverhalten ändern.
- **T74:** Der Spieler hat kein Körpermodell; im Boot-Render sieht man nur das Boot. Kein Abbauen eines abgesetzten Boots.
- **T77:** Die Erreichbarkeitsprobe trennt alt/neu schwach (die ganze Insel war schon vorher erreichbar); Wasserstand 28,1 → 29,9 m, Seen verschieben sich leicht.
- **T82:** Sockel und Schnittwand werden nicht neu berechnet, wenn sich das Gelände ändert (es ist statisch); die Schnittwand ist einfarbig.
- **T84:** Bildzeit des Randrings nicht gemessen; Spieler können weiter nicht über den Rand laufen (nur schwimmen).
- **T85:** Der Effekt von Instanzfarben und Geländefarbe ist im Messblick klein (+3,6 % lokal, +0,4 % großflächig). Die Fase ist reine Schattierung (dezent, 22 % der Modulpixel ändern sich leicht).
- **T86:** Tiere weiter als 120 m werden nur jedes 4. Bild fortgeschrieben (nicht sichtbar); Wende um 180° dauert ~0,6 s; Auf-und-Ab und Neigung sind reine Pose.
- **Messrauschen:** Bildzeitmessungen auf llvmpipe schwanken um ±4 %; die „+5 %“-Grenzen sind damit nur grob prüfbar.
- **Plattformen:** Foto-Ordner (T83) nur unter Linux getestet.

## Offen

- **T70:** Render `53_bed_night` und ein Durchlauf in der echten Szene (E am Bett → 06:00, Ohnmacht → Aufwachen am Bett) fehlen; belegt ist nur die Logik per Test.
- **T76:** Pilzbett-Heilung nur als Flag und Weg in `world.gd` geprüft, nicht in der Szene.
- **T81:** Wegstecken nur im Test mit gesetztem Schwimm-Flag, nicht in der echten Szene.
- **T83:** `tools/photo_check.sh` ist rot (Prüfung „Foto ohne HUD“, schon vor T83; 1484 Pixel außerhalb der UI-Rechtecke, Quelle nicht gefunden).
- **T87, T88** (Chunking, große Welt): bewusst liegen gelassen, bis Dennis wach ist.
- Keine neuen Tickets begonnen.
