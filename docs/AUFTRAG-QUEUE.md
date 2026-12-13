# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 12.12.2026, 19:15. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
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
| 1 | T421 | **Weltobjekt-Register** — ein Ort für alles Platzierte | Etappe „Tragende Strukturen" |
| 1a | T433 | Kreaturen ins Register (nach T421) | Teil 2 der Umstellung |
| 1b | T434 | Baumodule ins Register (nach T433) | Teil 3 der Umstellung |
| 6 | T437 | Ausweich-Regel mit zwei benannten Ausnahmen (Wolf 45 %, Riese 5 %), docs/KREATUREN.md | genehmigt |
| 6a | T436 | Bildzeit-Prüfungen: Median aus 5 Paaren statt Einzelpaar | Messgüte, klein |
| 2 | T422 | **Autoritätsregel** — Client was er allein kann, Hub was sync-relevant ist | Etappe „Tragende Strukturen" |
| 3 | T423 | **save_version + Migration** | Etappe „Tragende Strukturen" |
| 4 | T424 | **Interaktions-Register** für Angebote (Shift+E & Co.) | Etappe „Tragende Strukturen" |
| 5 | T425 | **Kreaturen als Datentabelle** | Etappe „Tragende Strukturen" |
| 6 | T412 | Gegenstands-System: Kategorien, Ablage, Darstellung; Fischernetz als Pilotfall | **fertig, Abnahme läuft** |
| 7 | T415 | Karte ab Start, Verwitterte Karte = „reveal all" der Heimatinsel | klein |
| 8b | T432 | Netz-Leine: hält den Spieler bei 12 m, ruhig statt zitternd | Fehler, klein |
| 8a | T431 | Fischernetz als Netzstruktur (Speichen, Ringe, durchscheinend) statt blauer Blob | Optik, klein |
| 8 | T416 | Tab-Menü: linke Spalte ≤ 460 px, Hinweise umbrechen, Rezeptspalten +25 % | klein |
| 9 | T417 | Flüsse natürlich: Mäander, mehr See-Abflüsse, Quellen im Hochgebirge | nur neue Welten |
| 10 | T325 | Veredelungen (Obsidian, Glutklinge, Federn, Echsenhaut, Frostsehne, Panzerplatte, Feuerschild) | Etappe „Beute" |
| 11 | T330–T335 | Neue Gegner: Krabbenpanzer, Frostwolf-Rudel, Sumpfechse, Klippenadler, Glutgeist, Drache | Etappe „Beute" (T425 macht sie zu Datenzeilen) |
| 12 | T411 | Kleidung: Mantel/Mütze/Handschuhe, Kältegrenze −5 → −10 °C, Felle | braucht T412 |
| 13 | T418 | Höhlen im Hochgebirge: Eingang ab 120 m, Erz (Eisen, Kohle, Kristall), dunkel | nutzt T421 |
| 14 | T419 | Tierzucht: Huhn, Ziege, Schaf — zähmen, Ertrag je Tag, Trog, kein Schlachten | nutzt T421/T422 |
| 15 | T420 | Koop-Handel: Tauschfenster, hub-autoritativ, kein Duplizieren | nutzt T421/T422/T424 |
| 16 | T404 | Welten löschen (Papierkorb, Hub mit Anlege-Passwort) | Sicherheit |
| 17 | T406 | Kornfeld als Beet mit Einfassung statt Holzkasten | Optik |
| 18 | T413 | Ausdauer-Leiste dicker (11 px), tiefer, Schrift bündig mit Thermometer | Feinschliff |
| 19 | T414 | Drachen schwimmend aufnehmen | Fehler |
| 20 | T321 | Kräuter aus Blumen, je Jahreszeit und Insel | aus dem Plan |
| 21 | T322 | Inselquests mit Belohnung | aus dem Plan |
| 22 | T366 / T367 / T368 | Klettern über 45° · eigene Kartenmarkierungen · Nachtlager am Feuer | aus dem Plan |
| 23 | T396 | Feuer-Optik (Glutkern, Funken, Bodenlicht) | **nur auf Freigabe von Dennis** |
| 28 | T430 | Update aus der App auf macOS wirklich ersetzen (kein falsches Versprechen) | Fehler, wichtig für Dennis' Mac |
| 27 | T429 | Mühlen animiert: Flügelrad dreht mit dem Wind, Wasserrad mit dem Fluss | **Vorschlag** |
| 26 | T428 | Hub-Katalog (modules.json) beim Release mitliefern + Wächter | Fehlerbehebung, klein |
| 25 | T427 | Dach-Fixing: Rechteck → Walmdach, L-Form → zwei Satteldächer mit Kehle | genehmigt |
| 24 | T426 | Wege **sparsam**, Landmarken, Kleinkram (auch Nutzloses; altes Lagerfeuer → 2 Schießpulver) | genehmigt, hinten |

## Abgenommen und ausgeliefert (nicht neu bauen)

T304 Birke (2952) · T358 Gegnerdichte (Hub) · T375 Kartenmeer (2944) · T376 Autopilot (2945) ·
T379 Pause-Menü (2946) · T380 Flüsse (2953) · T381 Wasserfall-Mündung (2954) · T383 Brot (2951) ·
T384 Sättigung (2956) · T385 Feuer animiert (2947) · T387 Saisons (2948) · T388 Boden-Ebenen (2943) ·
T389 Regen an der Wasserfläche (2942) · T393 weather_check (2947) · T394 Sprung ins Wasser (2949) ·
T395 Fokus Startbildschirm (2950) · T398 Gras 22 Uhr (2955) · T400 Ausdauer (2957) ·
T401 Kältegrenze (2958) · T402/T409 Ausdauer-Anzeige (2958/2961) · T403 Orte (2960) ·
T407 Wildkorn (2963) · T408 Modul-Nachzug (2962) · T410 Kältewarnung (2964)

## Blockiert (nicht bauen)

- **`grass_night_check` Mittag-Zeile**: erledigt in T398, Zeile vergleicht jetzt dieselbe Stelle.
- **Laubbäume**: T354 ist grün (`leaf_tree_check` RESULT fails=0), kein Ticket mehr offen.
