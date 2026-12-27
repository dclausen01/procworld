class_name CheatSheet
extends CanvasLayer

## T157: Spickzettel. F1 blendet eine Tafel ein: Steuerung, HUD-Anzeigen, Bedeutung der Meldungen. Modal (Modals, wie T155): Bewegung und Bauen ruhen, solange sie offen ist.
## ALLE Inhalte stehen in den drei Listen KEYS, SCREEN und MESSAGES dieser Datei; tools/cheat_sheet_check.sh liest sie und vergleicht sie mit dem Quelltext:
##  - jedes in scripts/*.gd behandelte KEY_* muss in KEYS unter "codes" stehen,
##  - jede feste Meldung (notice.emit / _toast / flash / message / reason / announce) muss von einem MESSAGES-Eintrag ("match" = fester Textteil) gedeckt sein,
##  - beide Haken (PlayerSettings "hud_hints", "find_banner") stehen in der Tafel, und die HUD-Zeile wird nirgends fest sichtbar gesetzt.
## T176: dritter Haken "Hinweis in der Mitte" (PlayerSettings "center_hint", Standard an): blendet nur den Hinweis des E-Vermittlers aus. Zwischen allen Eintraegen
## (und vor jeder Gruppe) eine duenne Trennlinie ueber die volle Breite mit Luft darueber und darunter (HSeparator "Sep").
## Fehlt etwas, wird der Test rot und nennt es. Die Tafel veraltet so nicht stillschweigend.
## T260: grafisch neu: Fenster mit Reitern (Steuerung, Anzeigen, Meldungen, Einstellungen), Tastenkappen und Maus-Symbole statt Textzeilen,
## Steuerung in Gruppen, gezeichnete Symbole (ui/help_icon.gd) fuer Anzeigen, Suchfeld ueber alle Seiten. Neue Taste: "group" und "caps" mit eintragen.

const KEYS := [
	{"keys": "W A S D", "group": "bewegen", "caps": ["W", "A", "S", "D"], "text": "Gehen (Pony: A/D lenkt, W reitet, Bogen im Sattel moeglich); an der Leiter: W hinauf, S hinab, oben auf der Decke S steigt ein", "codes": ["KEY_W", "KEY_A", "KEY_S", "KEY_D"]},
	{"keys": "Shift", "group": "bewegen", "caps": ["Shift"], "text": "Rennen, solange die Ausdauer reicht (Balken unter den Herzen; mit Schild nicht moeglich)", "codes": ["KEY_SHIFT"]},
	{"keys": "Leertaste", "group": "bewegen", "caps": ["Leertaste"], "text": "Springen; an der Leiter: loslassen", "codes": ["KEY_SPACE"]},
	{"keys": "E", "group": "handeln", "caps": ["E"], "text": "Benutzt, was im Fadenkreuz steht (der Hinweis darunter sagt was): ernten, Fundstueck oder Beute nehmen, Tuer, Boot, Pony fuettern, Bienenkorb, Wasser schoepfen am See/Brunnen/Zisterne (Schlauch fasst 3; eine Zisterne bis 8 m neben dem Brunnen fuellt bei Regen dessen Vorrat, bis 6); im Sattel/Boot: absteigen", "codes": ["KEY_E"]},
	{"keys": "E am Bewohner", "group": "handeln", "caps": ["E"], "text": "E in 2 m: reden und tauschen - jeder Bewohner hat drei Angebote, je eins pro Tag (1-3 waehlen, 4 oder Esc schliesst). Vier Bewohner: auf je einer Nord-, Moor-, Tropen- und Felsinsel", "codes": ["KEY_E"]},
	{"keys": "E an der Katze", "group": "handeln", "caps": ["E"], "text": "Auf der Heimatinsel streift eine Katze: E in 1,5 m streichelt sie. Abends ab 19 Uhr sitzt sie am naechsten brennenden Feuer", "codes": ["KEY_E"]},
	{"keys": "1 - 8 mit Floete", "group": "handeln", "caps": ["1", "bis", "8"], "text": "Floete (Werkbank: 2 Holz, 1 Faser; Tab - Gepaeck - Spielen): die Ziffern spielen C bis c. Ponys in 12 m kommen naeher, Q steckt sie weg", "codes": ["KEY_1"]},
	{"keys": "E am Hund", "group": "handeln", "caps": ["E"], "text": "Auf der Heimatinsel: E in 2 m wechselt Folge mir / Bleib. Er treibt Ponys vor sich her (12 m) und knurrt, wenn ein Raubtier naeher als 25 m ist", "codes": ["KEY_E"]},
	{"keys": "E am Briefkasten", "group": "handeln", "caps": ["E"], "text": "Briefmoewe (im Hub): Mitspieler mit Briefkasten waehlen (Pfeile oder Ziffer), Text bis 250 Zeichen, Enter schickt. Ist er nicht da, wartet der Brief auf ihn; ein Brief je 60 s", "codes": ["KEY_E"]},
	{"keys": "E am Esel", "group": "handeln", "caps": ["E"], "text": "Auf der Heimatinsel: E in 2 m oeffnet den Beutel des Packesels (8 Faecher, je 30 einer Ware); 1 wechselt Folge mir / Bleib", "codes": ["KEY_E"]},
	{"keys": "Shift+E", "group": "handeln", "caps": ["Shift", "+", "E"], "text": "Aufnehmen: Boot oder liegenden Flugdrachen (abgelegt wird ueber Tab - Gepaeck)"},
	{"keys": "Linke Maustaste", "group": "handeln", "caps": ["@mouse_l"], "text": "Schlagen / ernten mit der Axt; im Baumodus Modul setzen; mit dem Bogen: halten spannt (1,2 s), loslassen schiesst", "codes": []},
	{"keys": "Rechte Maustaste", "group": "handeln", "caps": ["@mouse_r"], "text": "Schild halten (blockt nur von vorn); im Baumodus Modul entfernen; im Flug: halten = umschauen (die Maus lenkt dann nicht)", "codes": []},
	{"keys": "Q", "group": "handeln", "caps": ["Q"], "text": "Werkzeug in der Hand wechseln (leer, Axt, Fackel)", "codes": ["KEY_Q"]},
	{"keys": "Tab", "group": "handeln", "caps": ["Tab"], "text": "Rezepte, Gepaeck und Werkzeuge", "codes": ["KEY_TAB"]},
	{"keys": "A - Z im Rezeptmenue", "group": "handeln", "caps": ["A", "-", "Z"], "text": "Rezeptsuche: im Menue (Tab) einfach tippen, Name oder Kategorie, Umlaute egal (ue = ü). Enter waehlt den ersten Treffer, Pfeil runter springt zu den Karten, Esc leert die Suche (zweites Esc schliesst)", "codes": ["KEY_Z"]},
	{"keys": "B", "group": "bauen", "caps": ["B"], "text": "Baumodus an / aus", "codes": ["KEY_B"]},
	{"keys": "V", "group": "bauen", "caps": ["V"], "text": "Bauleiste ausblenden / einblenden, in jedem Modus (bleibt so bis zum naechsten V; Wahl weiter mit 1-9, im Baumodus auch Mausrad, dort nennt die Zeile unten das Modul)", "codes": ["KEY_V"]},
	{"keys": "1 - 9", "group": "bauen", "caps": ["1", "bis", "9"], "text": "Bauplatz (Hotbar) waehlen; in Dialogen: Antwort", "codes": ["KEY_1", "KEY_2", "KEY_3", "KEY_4", "KEY_5", "KEY_6", "KEY_7", "KEY_8", "KEY_9"]},
	{"keys": "R", "group": "bauen", "caps": ["R"], "text": "Modul drehen (Baumodus); gedrueckt halten: Fernrohr", "codes": ["KEY_R"]},
	{"keys": "Shift+R", "group": "unterwegs", "caps": ["Shift", "+", "R"], "text": "Heimsprung zum gebundenen Heimkehr-Stein (Splitter im Gepaeck; nicht im Kampf, nicht im Wasser, 60 s Pause); mehrere gebundene Steine: Auswahl mit Pfeilen, Enter springt, Esc bricht ab", "codes": ["KEY_R"]},
	{"keys": "Enter", "group": "system", "caps": ["Enter"], "text": "In Auswahlmenues (Heimkehr-Stein): gewaehltes Ziel nehmen; im Chat: senden", "codes": ["KEY_ENTER", "KEY_KP_ENTER"]},
	{"keys": "F", "group": "bauen", "caps": ["F"], "text": "Modul unter dem Fadenkreuz aufnehmen und verschieben (Baumodus)", "codes": ["KEY_F"]},
	{"keys": "T", "group": "unterwegs", "caps": ["T"], "text": "Chat (nur mit Hub), Enter sendet; am Steuer: Autopilot zur naechsten betretenen Insel (nochmal T: naechstes Ziel)", "codes": ["KEY_T"]},
	{"keys": "M", "group": "unterwegs", "caps": ["M"], "text": "Karte oeffnen / schliessen (Norden ist oben)", "codes": ["KEY_M"]},
	{"keys": "L", "group": "unterwegs", "caps": ["L"], "text": "Markierung an dieser Stelle setzen (Kurzname, Symbol; hoechstens 20). Liste, Aendern und Loeschen rechts neben der Karte (M)", "codes": ["KEY_L"]},
	{"keys": "Shift+V", "group": "unterwegs", "caps": ["Shift", "+", "V"], "text": "Minikarte oben rechts ausblenden / einblenden (bleibt so, auch nach dem Neustart; das Aufdecken der Karte laeuft weiter)"},
	{"keys": "P", "group": "unterwegs", "caps": ["P"], "text": "Im Boot auf offener See: Autopilot haelt den Kurs (an/aus). A/D/W/S uebernimmt sofort; aus bei Land oder Untiefe unter 40 m voraus, Segmentgrenze, Schaden, Gegner unter 20 m, Aussteigen", "codes": ["KEY_P"]},
	{"keys": "X", "group": "unterwegs", "caps": ["X"], "text": "Im Boot auf offener See: Zeitraffer 3x (nur allein; jede Taste, Land unter 80 m, Kreatur unter 40 m oder Schaden beendet ihn)", "codes": ["KEY_X"]},
	{"keys": "In der Karte: Mausrad, Ziehen, Pfeile, C / Pos1", "group": "unterwegs", "caps": ["@mouse_w", "@arrows", "C", "/", "Pos1"], "text": "In der Karte: Mausrad zoomt (1x bis 8x), Ziehen oder Pfeile verschieben den Ausschnitt, C / Pos1 zentriert auf dich", "codes": ["KEY_C", "KEY_HOME", "KEY_LEFT", "KEY_RIGHT", "KEY_UP", "KEY_DOWN"]},
	{"keys": "G", "group": "unterwegs", "caps": ["G"], "text": "In der Karte: zwischen Inselkarte und Weltkarte (besuchte Inseln mit Umriss, unbesuchte Felder leer) wechseln", "codes": ["KEY_G"]},
	{"keys": "N", "group": "system", "caps": ["N"], "text": "Ton an / aus (bei einer Abstimmung: Nein)", "codes": ["KEY_N"]},
	{"keys": "K", "group": "unterwegs", "caps": ["K"], "text": "Koerperfenster: die drei Plaetze fuer Kleidung (Kopf, Oberkoerper, Haende); noch leer", "codes": ["KEY_K"]},
	{"keys": "J", "group": "system", "caps": ["J"], "text": "Wissensbuch: Erkenntnisse, Stufe und was als naechstes frei wird (bei einer Weltregie-Abstimmung: Ja)", "codes": ["KEY_J"]},
	{"keys": "F1", "group": "system", "caps": ["F1"], "text": "Diese Tafel: Reiter oben anklicken, im Suchfeld nach einem Wort suchen (z. B. Pony, Boot, Wand)", "codes": ["KEY_F1"]},
	{"keys": "F3", "group": "system", "caps": ["F3"], "text": "Debug-Menue (im Hub: Antraege an alle)", "codes": ["KEY_F3"]},
	{"keys": "F4", "group": "system", "caps": ["F4"], "text": "FPS und Bildzeit rechts unter der Minikarte ein / aus (auch als Haken unter Einstellungen)", "codes": ["KEY_F4"]},
	{"keys": "F5", "group": "system", "caps": ["F5"], "text": "Speichern", "codes": ["KEY_F5"]},
	{"keys": "F12", "group": "system", "caps": ["F12"], "text": "Bildschirmfoto", "codes": ["KEY_F12"]},
	{"keys": "Esc", "group": "system", "caps": ["Esc"], "text": "Zurueck: schliesst das oberste Fenster; ist keins offen, oeffnet es das Pause-Menue (Weiterspielen, Speichern, Optionen, Zum Startmenue, Beenden)", "codes": ["KEY_ESCAPE"]},
]

const SCREEN := [
	{"name": "Herzen (oben)", "icon": "heart", "text": "Leben: drei Herzen zu je vier Vierteln (das Herz fuellt sich von unten). Treffer kosten Viertel: Nachtkreatur 4, Steinlaeufer, Waechter und Wolf 8, Bergriese 12 - dunkle Varianten mehr, blasse weniger. Kurz nach einem Treffer bist du geschuetzt; 15 s ohne Treffer waechst alle 10 s ein Viertel nach."},
	{"name": "Kompass mit Norden", "icon": "compass", "text": "Band oben mit der Blickrichtung; N markiert Norden."},
	{"name": "Minimap / Karte (M)", "icon": "map", "text": "Zeigt, wo du schon warst (aufgedeckt) und die Punkte von Ruinen und Bauten. Eine kleine Brunnen-Ruine etwa 350 m vom Start birgt den Brunnenbauer-Plan (Brunnen, Holzsteg, Zisterne); der Steinmetz-Plan liegt in einer zweiten Truhe der Werkstatt-Ruine auf der Nachbarinsel."},
	{"name": "Uhr und Jahreszeit", "icon": "clock", "text": "Tageszeit und Jahreszeit; ein Tag dauert 60 Minuten, eine Jahreszeit drei Tage."},
	{"name": "Wetterzeichen", "icon": "cloud", "text": "Regen, Schnee oder Wolken; Schnee und Frost veraendern Boden und Pflanzen."},
	{"name": "Windpfeil (nur mit Windstein)", "icon": "wind", "text": "Oben rechts: Windrichtung und Staerke."},
	{"name": "Zutraulichkeit (Pony)", "icon": "pony", "text": "Beim Zielen auf ein Pony: wie sehr es dir traut. Ab 0,6 und 5 Gaben kannst du aufsteigen."},
	{"name": "Lebensbalken ueber Kreaturen", "icon": "bar", "text": "Erscheint in der Naehe; jeder Abschnitt ist ein Axttreffer."},
	{"name": "Roter Ring am Boden", "icon": "ring", "text": "Ein Bergriese holt aus: 1,5 s spaeter trifft sein Schlag jeden im Ring (6 m), auch hinter dem Schild. Raus aus dem Ring!"},
	{"name": "Schattenwolf (nur nachts)", "icon": "moon", "text": "Tags nicht zu sehen. Er verliert deine Spur, wenn du durch tiefes Wasser (ab 1,5 m) gehst - nach 3 s gibt er auf."},
	{"name": "Materialzeile oben links", "icon": "stack", "text": "Holz, Stein, Faser, Wachs (und Harz, Honig) im Gepaeck."},
	{"name": "Hotbar unten", "icon": "slots", "text": "Die Bauplaene 1 - 9; ein Schloss heisst: noch gesperrt (Werkbank oder Fundstueck noetig). V blendet die Leiste aus und wieder ein."},
	{"name": "Hand unten rechts", "icon": "hand", "text": "[Q] zeigt, was du in der Hand haelst."},
	{"name": "Tasten-Hinweise (oben rechts)", "icon": "text", "text": "Die Zeile mit den wichtigsten Tasten; abschaltbar im Reiter Einstellungen."},
	{"name": "Fund-Hinweis (Mitte)", "icon": "star", "text": "Grosse Schrift: etwas gefunden (Fundstueck, Gipfel, neue Stufe); abschaltbar im Reiter Einstellungen."},
	{"name": "Hinweis unter dem Fadenkreuz", "icon": "crosshair", "text": "Was E (und Shift+E) beim Angeschauten tun; abschaltbar im Reiter Einstellungen - die Tasten wirken dann trotzdem."},
	{"name": "Umrisse am Horizont", "icon": "mountains", "text": "Ein Nachbar-Archipel: blass ab 3,5 km Abstand, ab 1,2 km steht seine echte Kueste."},
	{"name": "Trinkwasser", "icon": "cloud", "text": "Wasser: Seen, Brunnen, Zisternen — Meerwasser nicht trinkbar"},
	{"name": "Eis auf den Seen", "icon": "snow", "text": "Im tiefsten Winter (Jahrestag 10,5 bis 12) tragen die Seen; man rutscht 2 - 3 m nach, kein Kaelteschaden auf dem Eis. Das Meer friert nie."},
]

## "match": fester Textteil der Meldung (ohne Platzhalter), "text": was sie bedeutet.
const MESSAGES := [
	{"match": "Netz ausgeworfen", "text": "Fischernetz in der Hand (Q): am Wasser LMB wirft es aus. Nach 20 s liegt ein Fisch im Inventar; LMB davor holt das Netz leer ein."},
	{"match": "Fisch gefangen", "text": "Der Fang aus dem Netz liegt als Fisch unter Rohstoffe im Inventar (Tab)."},
	{"match": "Nichts im Netz", "text": "Das Netz kam leer zurueck (zu frueh eingeholt, Werkzeug gewechselt oder Leine zu lang)."},
	{"match": "Netz: tiefes Wasser", "text": "Das Netz braucht tiefes Wasser 9 bis 14 m vor dir (Blickrichtung)."},
	{"match": "Im Wasser kann man kein Netz", "text": "Zum Auswerfen am Ufer stehen, nicht schwimmen."},
	{"match": "Die Leine reisst", "text": "Du hast dich mehr als 22 m vom Netz entfernt: es kommt leer zurueck."},
	{"match": "Beissende Kaelte", "text": "Unter -5 Grad gefuehlt geht alle 40 s ein Viertel Herz verloren (nie das letzte), alle 2 Minuten blitzt der Bildrand blau. Ans Feuer, unter ein Dach, oder Brot essen. Unter einem Dach mit einer Torfsoden-Wand in 3 m dauert es doppelt so lange."},
	{"match": "Ausser Atem", "text": "Die Ausdauer ist aufgebraucht: Shift loslassen, kurz gehen oder stehen bleiben. Wer satt ist, erholt sich schneller."},
	{"match": "Du bist noch satt", "text": "Bei vollen Herzen lohnt Essen erst wieder, wenn das Brotzeichen oben abgelaufen ist."},
	{"match": "Die letzte Mahlzeit wirkt noch", "text": "Warte, bis die Heilung durch ist (20 s)."},
	{"match": "teilt Brot mit dir", "text": "Wer im Koop hoechstens 6 m neben jemandem steht, der Brot isst, wird mit 20 min satt."},
	{"match": "Aufprall im flachen Wasser", "text": "Sprung aus 3 m oder mehr in Wasser, das flacher als 1,2 m ist, tut weh (1 Herz, ab 6 m 2). In tiefes Wasser nicht."},
	{"match": "Feld geduengt", "text": "Mit 1 Torf im Gepaeck duengt E ein leeres Feld: Das Korn ist nach 1,5 statt 2 Tagen reif und gibt 1 Korn mehr. Das naechste E saet. Gilt fuer eine Aussaat."},
	{"match": "Zu steil fuer ein Feld", "text": "Ein Feld braucht Boden mit hoechstens 20 Grad Hang."},
	{"match": "Windmuehle: freie Lage", "text": "Baue sie dort, wo der Boden deutlich hoeher liegt als ringsum."},
	{"match": "Wassermuehle: Fluss", "text": "Sie gehoert an fliessendes Wasser (hoechstens 4 m)."},
	{"match": "Muehle steht", "text": "Die Windmuehle mahlt erst ab Windstaerke 0,45; die Wassermuehle nicht bei Frost oder ohne fliessendes Wasser."},
	{"match": "Backofen kalt", "text": "Mach in hoechstens 3 m ein Feuer an (Lagerfeuer oder Kamin)."},
	{"match": "Kein Saatgut", "text": "Saatgut faellt ab Wissensstufe 1 beim Ernten von Faser ab."},
	{"match": "Im Winter waechst nichts", "text": "Das Korn ruht im Winter; ernte vor dem Winter Vorraete."},
	{"match": "fehlt: Stufe", "text": "Das Rezept braucht eine hoehere Erkenntnisstufe; J zeigt den Fortschritt."},
	{"match": "Wissen: Stufe", "text": "Du hast genug Erkenntnisse fuer eine neue Stufe; J zeigt, was jetzt frei ist."},
	{"match": "Speichern fehlgeschlagen - du bleibst", "text": "Die Spielstanddatei laesst sich nicht schreiben; das Spiel laeuft weiter, pruefe Platz und Rechte."},
	{"match": "Menue kommt nach dem Kochen", "text": "Das Pause-Menue wartet, bis der Eintopf fertig ist."},
	{"match": "braucht Waende darunter", "text": "Eine Decke ruht nur auf Waenden: erst Waende bauen, dann die Decke."},
	{"match": "Darunter fehlt die Stuetze", "text": "Unter der Platte stehen keine tragenden Waende."},
	{"match": "Die Decke darueber verliert ihre Wand", "text": "Wenn du diese Wand entfernst oder verschiebst, haengt die Decke darueber in der Luft."},
	{"match": "braucht eine Wand", "text": "Dieses Modul sitzt nur an einer Wandkante."},
	{"match": "braucht Wasser am Ufer", "text": "Boote setzt du nur am Ufer ab."},
	{"match": "an der Stelle", "text": "Dem Modul fehlt etwas an der Stelle (Wand, Tischplatte, Boden darunter)."},
	{"match": "Platz belegt", "text": "Hier steht schon ein Modul; die Zelle ist besetzt."},
	{"match": "Du hast schon einen", "text": "Diesen Gegenstand (z. B. Flugdrachen) kannst du nur einmal tragen."},
	{"match": "Fehlt:", "text": "Material fehlt; die Zahl sagt, wie viel, dahinter steht, woher es kommt. Jahreszeiten: Harz im Fruehling, Honig in Fruehling und Sommer, Pilz in Sommer und Herbst, Eiskristall im Winter."},
	{"match": "Gesperrt:", "text": "Das Rezept ist noch nicht freigeschaltet (Werkbank oder Fundstueck)."},
	{"match": "Werkbank noetig", "text": "In der Naehe einer Werkbank herstellen."},
	{"match": "Fundstueck fehlt", "text": "Dafuer musst du erst ein bestimmtes Fundstueck in einer Ruine finden."},
	{"match": "Dafuer fehlt die Verwitterte Karte", "text": "Dieser Fund liegt am Aussichtsturm."},
	{"match": "Schon hergestellt", "text": "Dieses Werkzeug besitzt du schon."},
	{"match": "hergestellt", "text": "Ein Werkzeug wurde gebaut; B setzt Module, Q wechselt die Hand."},
	{"match": "unbekannt", "text": "Dieses Rezept gibt es nicht."},
	{"match": "Fremdes Modul von", "text": "Nur der Erbauer darf es verschieben oder abreissen."},
	{"match": "Fahrzeuge lassen sich nicht verschieben", "text": "Boote nimmst du ueber das Gepaeck auf."},
	{"match": "Tuer klemmt", "text": "Tritt aus dem Durchgang, bevor du die Tuer bewegst."},
	{"match": "Verschieben: Klick setzt", "text": "Du traegst ein Modul: Klick setzt es, R dreht, Esc bricht ab."},
	{"match": "Ausschau gehalten", "text": "Vom Aussichtsturm (Leiter hinauf, oben E) wird der Umkreis von 600 m auf der Karte aufgedeckt."},
	{"match": "Markierungen voll", "text": "20 Markierungen sind das Maximum; in der Karte (M) rechts eine mit X loeschen."},
	{"match": "Markierung gesetzt", "text": "Sie erscheint auf der Karte mit Entfernung und auf der Minikarte (dort hoechstens die 5 naechsten)."},
	{"match": "Minikarte aus", "text": "Die Minikarte oben rechts ist ausgeblendet; Shift+V holt sie zurueck. Die grosse Karte (M) und das Aufdecken laufen weiter."},
	{"match": "Bauleiste aus", "text": "Die Leiste unten ist ausgeblendet; V holt sie zurueck. 1-9 waehlen weiter ein Bauteil."},
	{"match": "Bauen:", "text": "Baumodus: Linksklick setzt, Rechtsklick entfernt, R dreht, B beendet."},
	{"match": "Gemeinschaftsbau abgerissen", "text": "Das Modul hatte keinen Erbauer mehr; es gibt kein Material zurueck."},
	{"match": "Honig", "text": "Ertrag aus einem Bienenkorb: Honig."},
	{"match": "Wachs", "text": "Ertrag aus einem Bienenkorb: Wachs."},
	{"match": "Kein Flachs", "text": "Zum Fuettern eines Ponys brauchst du Flachs (Faser-Art)."},
	{"match": "Pony gefuettert", "text": "Zaehler der Gaben; ab fuenf Gaben und genug Zutraulichkeit kannst du aufsteigen."},
	{"match": "Das Pony traut dir noch nicht", "text": "Ruhig in der Naehe bleiben: nach etwa 15 s ist das Pony zahm (fuer immer). Reiten geht, wenn es einmal 5 Gaben (Flachs) bekommen hat."},
	{"match": "Das Pony braucht erst einen Flachs", "text": "Der Futterzaehler sinkt um 1 je 10 Minuten; Aufsteigen geht ab 3. Ein bis zwei Flachs genuegen - keine neue Fuenf-Runde."},
	{"match": "Im Sattel nur der Bogen", "text": "Auf dem Pony bleiben Axt und Schild weggepackt; Q waehlt den Bogen (wenn du einen hast) - spannen, zielen und schiessen gehen auch im Ritt."},
	{"match": "Du stupst das Pony an", "text": "Das Pony stand auf zu steilem Grund und ist ein Stueck bergab gerutscht."},
	{"match": "Das Pony kann hier nirgends hin", "text": "Beim Anstupsen war kein flacherer Platz in der Naehe."},
	{"match": "Das Pony ist erschrocken", "text": "Nach einem Werkzeugtreffer haelt auch ein zahmes Pony 60 s Abstand. Es bleibt zahm."},
	{"match": "Aufgestiegen", "text": "Du reitest; E steigt ab."},
	{"match": "Hier gibt es kein Wasser", "text": "Wasser gibt es am See (auch zugefroren), am Brunnen oder an der Zisterne - nicht im Meer. Verarbeitet wird es im Tab-Menue unter Verarbeiten."},
	{"match": "Der Topf braucht ein Feuer", "text": "Stelle Dich hoechstens 2,6 m an ein brennendes Lagerfeuer oder einen Kamin und lege den Topf aus (Tab - Gepaeck)."},
	{"match": "Auf dem Feuer ist kein Platz", "text": "Auf diesem Feuer haengt schon ein Topf."},
	{"match": "Räuchern braucht ein Feuer", "text": "Räucherfisch: 1 Fisch und 1 Torf an einem brennenden Lagerfeuer oder Kamin (höchstens 2,6 m), Tab - Verarbeiten, 8 s, ohne Topf. Gegessen macht er sofort alle Herzen voll."},
	{"match": "räuchert schon", "text": "Es liegt schon ein Fisch auf dem Feuer; der nächste geht erst, wenn er fertig ist (8 s)."},
	{"match": "Feuer ist aus", "text": "Ein Kamin im Freien geht bei Regen aus: Dach darüber bauen. Ein Lagerfeuer brennt auch im Regen."},
	{"match": " brennt (", "text": "Rauchzeichen: 1 Torf auf ein brennendes Feuer gibt 120 s eine dunkle Rauchsäule, weithin sichtbar und mit Symbol auf der Karte - auch für Mitspieler."},
	{"match": " brennt schon (", "text": "Auf diesem Feuer brennt schon ein Rauchzeichen; die Zahl ist die Restzeit."},
	{"match": "Topf steht auf dem Feuer", "text": "Zutaten im Tab-Fenster unter Verarbeiten; E nimmt Eintopf heraus, Shift+E den ganzen Topf."},
	{"match": "Den Topf nimmst Du", "text": "Der Topf ist kein Bauteil: Shift+E nimmt ihn auf, Tab - Gepaeck legt ihn aus."},
	{"match": "Wasserschlauch voll", "text": "Mehr als 3 Wasser passen nicht hinein; erst im Tab-Menue unter Verarbeiten etwas verbrauchen."},
	{"match": "Meerwasser ist salzig", "text": "Am Meer gibt es kein Trinkwasser: suche einen See, einen Brunnen oder eine Zisterne."},
	{"match": "Kein Heimstein gebunden", "text": "Am Heimkehr-Stein mit E den Splitter herstellen und dann binden - danach bringt Shift+R dich zurueck."},
	{"match": "Zinnen brauchen eine Steinwand darunter", "text": "Der Zinnenaufsatz sitzt nur auf einer Stein- oder Turmwand (oder einem Rundbogen-Fenster)."},
	{"match": "Der Grat braucht einen Dachfirst", "text": "Den Schiefer-Dachgrat setzt du auf die obere Kante einer Dachschraege (den First)."},
	{"match": "Das Pony traut dem Eis nicht", "text": "Ponys gehen nicht aufs Eis der zugefrorenen Seen; aufsteigen geht am Ufer."},
	{"match": "Archipel", "text": "Du bist in einen anderen Archipel uebergesetzt (Gitterlage, z. B. 1 / 0); der alte Archipel steht dahinter als Umriss."},
	{"match": "Segel angebracht", "text": "Das Boot im Gepaeck hat jetzt ein Segel: 9 m/s statt 5 m/s (1,5 km Meer in knapp 3 Minuten)."},
	{"match": "Fuer ein Segel fehlt", "text": "Ein Segel kostet 3 Faser und 2 Holz (Tab - Gepaeck, Boot)."},
	{"match": "Kein Boot im Gepaeck", "text": "Das Segel kommt an das getragene Boot (Shift+E nimmt ein Boot auf)."},
	{"match": "Das Boot hat schon ein Segel", "text": "Ein Segel je Boot."},
	{"match": "Bruecke: an beiden Enden festes Ufer", "text": "Die Steinbruecke (6 m) muss mit beiden Enden auf trockenem Land liegen; die Enden duerfen hoechstens 0,6 m auseinander liegen. Quer ueber Bach oder Senke setzen, R dreht."},
	{"match": "Holzsteg: ein Ende ans Ufer", "text": "Den Holzsteg (4 m) quer zum Ufer setzen: ein Ende auf flachem Strand, das andere ueber mindestens 0,3 m tiefem Wasser. R dreht."},
	{"match": "Du sitzt", "text": "Du sitzt auf dem Stuhl: Blick +-60 Grad, Essen und Trinken ueber Tab - Gepaeck. Aufstehen mit E, Leertaste oder W."},
	{"match": "Im Sitzen wird nicht gebaut", "text": "Erst aufstehen (E, Leertaste oder W), dann B fuer den Baumodus."},
	{"match": "Der Stuhl ist weg", "text": "Der Stuhl, auf dem du sassest, wurde abgerissen oder verschoben - du stehst daneben."},
	{"match": "Erst aufstehen", "text": "Im Sitzen geht der Heimsprung nicht - erst aufstehen (E, Leertaste oder W)."},
	{"match": "Der Waechter zieht sich zurueck", "text": "Ein Ruinenwaechter, der an seiner Reviergrenze steht, waehrend du draussen bist, zieht sich 2 s schnell zu seinem Posten zurueck - in der Zeit prallt jeder Treffer ab. Wer ihn besiegen will, muss ins Revier."},
	{"match": "Im Kampf - keine Ueberfahrt", "text": "Im Koop setzt jeder allein ueber - nur nicht, solange eine Kreatur dich jagt (30 m). Erst den Kampf beenden oder davonsegeln."},
	{"match": "Ueberfahrt nicht moeglich", "text": "Der Wechsel in den Nachbar-Archipel wurde abgelehnt; steht \"Kampf\" dabei, jagt dich gerade eine Kreatur. Eine gewoehnliche Meldung (z. B. Gespeichert) verdraengt sie nicht."},
	{"match": "Ueberfahrt abgelehnt", "text": "Chat-Zeile zur abgelehnten Ueberfahrt: du bist gerade im Kampf."},
	{"match": "Erst absteigen bzw. landen", "text": "Im Sattel oder im Flug wechselt der Archipel nicht."},
	{"match": "Abgestiegen", "text": "Das Pony bleibt stehen, wo du abgestiegen bist."},
	{"match": "Du traegst schon ein Boot", "text": "Nur ein Boot im Gepaeck."},
	{"match": "Boot abgesetzt", "text": "Das Boot liegt im Wasser; E steigt ein."},
	{"match": "Autopilot:", "text": "Das Boot faehrt allein zum Ufer der Insel und legt an; A/D/W/S uebernimmt sofort."},
	{"match": "Angekommen —", "text": "Der Autopilot hat angelegt und ist aus."},
	{"match": "Autopilot aus", "text": "Du steuerst wieder selbst (Hand am Ruder, Weg versperrt, bei P auch: Land, Untiefe, Segmentgrenze, Schaden, Gegner)."},
	{"match": "Kein Ziel —", "text": "Der Autopilot faehrt nur zu Inseln, auf denen du schon gestanden hast (Heimat immer), in Sichtweite."},
	{"match": "Autopilot an:", "text": "P: das Boot haelt den Kurs, den es gerade hat (Peilung in Grad, Anzeige oben in der Mitte). A/D/W/S oder P beendet ihn."},
	{"match": "Kein Autopilot:", "text": "Der Kurs darf nicht gehalten werden: Land oder Untiefe voraus oder Segmentgrenze zu nah."},
	{"match": "Autopilot nur auf offener See", "text": "Auf Seen gibt es keinen Autopiloten."},
	{"match": "Zeitraffer 3×", "text": "Die Zeit laeuft dreifach (drei echte Schritte je Bild); jede Taste beendet ihn."},
	{"match": "Zeitraffer aus —", "text": "Zurueck auf normale Zeit; der Grund steht dabei."},
	{"match": "Kein Zeitraffer —", "text": "Nur auf offener See: kein Land unter 80 m, keine Kreatur unter 40 m, kein Mitspieler unter 100 m."},
	{"match": "Im Koop kein Zeitraffer", "text": "Im Koop laeuft die Welt fuer alle - dort bleibt die Zeit normal."},
	{"match": "Zeitraffer nur im Boot", "text": "X wirkt nur am Steuer eines Bootes."},
	{"match": "Boot aufgenommen", "text": "Das Boot ist im Gepaeck (Tab: ins Wasser setzen)."},
	{"match": "Das Boot liegt nicht im Wasser", "text": "Das Boot muss auf dem Wasser liegen, um einzusteigen."},
	{"match": "Kein Wasser in Reichweite", "text": "Zum Absetzen brauchst du freies Wasser am Ufer."},
	{"match": "Im Boot:", "text": "Steuerung im Boot: WASD rudert, E steigt aus."},
	{"match": "Ausgestiegen", "text": "Du bist aus dem Boot gestiegen."},
	{"match": "Zu weit vom Ufer", "text": "Im tiefen Wasser kannst du nicht aus dem Boot steigen."},
	{"match": "Drachen aufgenommen", "text": "Der Flugdrachen ist im Gepaeck (Tab - Gepaeck - Auslegen legt ihn wieder hin)."},
	{"match": "Drachen ausgelegt", "text": "Der Flugdrachen liegt 1,5 m vor dir; Shift+E nimmt ihn wieder auf."},
	{"match": "Hier nicht auslegbar", "text": "Im Wasser laesst sich der Flugdrachen nicht auslegen; an Land geht es ueberall, auch am Steilhang (dort startet man)."},
	{"match": "Hang zu flach in Flugrichtung", "text": "Flugdrachen starten nur talwaerts: in Blickrichtung mindestens 4 m Gefaelle auf 25 m. Dreh dich zum Hang hin."},
	{"match": "Flug:", "text": "Im Gleitflug: Maus oder A/D kurven, W schneller, S bremsen, Maus hoch/runter schaut; rechte Maustaste halten schaut frei."},
	{"match": "Im Wasser kein Klettern", "text": "An die Leiter geht es nur vom trockenen Boden aus."},
	{"match": "In der Luft kein Klettern", "text": "An die Leiter greift man nur im Stehen, nicht im Sprung oder Fall."},
	{"match": "Erst den Bogen wegstecken", "text": "Mit gespanntem Bogen kann man nicht klettern."},
	{"match": "Gelandet", "text": "Gelandet; Shift+E nimmt den Drachen auf."},
	{"match": "Im Wasser gelandet", "text": "Der Drachen treibt; Shift+E nimmt ihn auf."},
	{"match": "Absturz", "text": "Zu steil aufgesetzt: kostet ein Herz, der Drachen bleibt liegen."},
	{"match": "Harter Sturz", "text": "Ab 10 m Fallhoehe kostet ein Sturz ein Viertelherz je volle 10 m (hoechstens zwei Herzen); ins Wasser, an der Leiter und auf der Treppe nichts."},
	{"match": "Eiskaltes Wasser!", "text": "Im Winter kostet Schwimmen ein Viertel Herz je 5 s (das erste nach 1 s, auch direkt nach einem Treffer). Einen Bach queren geht, einen See nicht - raus aus dem Wasser!"},
	{"match": "Bernsteinherz gefunden", "text": "Das Bernsteinherz gibt dir dauerhaft ein viertes Herz (16 Viertel). Es liegt einmal je Welt auf einem Felsplateau ganz aussen, wo Wolf und Riese leben."},
	{"match": "Ein Felsplateau - hier liegt etwas", "text": "Auf dem Plateau liegt ein Fundstueck auf einem Sockel - geh hin und nimm es (E)."},
	{"match": "Keine Pfeile", "text": "Ohne Pfeile spannt der Bogen nicht. Pfeile im Panel (Tab) herstellen: 2 Holz + 1 Faser ergeben 4."},
	{"match": "aufgenommen", "text": "Beute eines besiegten Gegners (Schattenzahn, Wolfsfell, Steinsplitter, Alte Muenze, Felsenherz): nur fuer Trophaeen und Raeucherwerk im Baumodus, nichts davon ist noetig."},
	{"match": "Schon genommen", "text": "Ein anderer Spieler war schneller: die Beute gehoert dem, der sie zuerst aufnimmt."},
	{"match": "Pfeil aufgesammelt", "text": "Jeder zweite Pfeil bleibt am Einschlagort liegen; im Vorbeigehen sammelst du ihn wieder ein (hoechstens 12 liegen herum)."},
	{"match": "Pfeile hergestellt", "text": "4 Pfeile aus 2 Holz und 1 Faser - geht ueberall, sobald du einen Bogen hast."},
	{"match": "Erst einen Bogen herstellen", "text": "Pfeile gibt es erst mit Bogen (Bogen: 4 Holz + 2 Faser an der Werkbank)."},
	{"match": "Schild oben", "text": "Solange das Schild gehoben ist, sind Werkzeuge und Ernten gesperrt."},
	{"match": "Im Wasser bleibt die Hand leer", "text": "Im tiefen Wasser steckst du das Werkzeug weg."},
	{"match": "Inventar voll", "text": "Von dieser Sorte passt nichts mehr ins Gepaeck; eine Lagerkiste schafft Platz."},
	{"match": "Hier ist nichts - das Fundstueck", "text": "Diese Ruine hat kein Fundstueck."},
	{"match": "Eine Fischerhuette - hier liegen Vorraete", "text": "In der Fischerhuette liegen ein Fischernetz und Trockenfleisch oder Salz (E nimmt sie mit)."},
	{"match": "Eine Einsiedlerhuette - hier liegt etwas", "text": "Bei der Einsiedlerhuette liegen Kraeuter und eine Notiz (E nimmt sie mit)."},
	{"match": "Ein Signalstein - hier liegt etwas", "text": "Am Signalstein liegt Kohle; sein Feuer brennt nachts und zeigt die Karte der Umgebung (E)."},
	{"match": "Ein Schiffswrack - hier liegt etwas", "text": "Im Wrack liegen Bretter, Tau und eine Kiste mit Material (E nimmt sie mit)."},
	{"match": "Wildkorn: ", "text": "Goldene Aehrenbueschel im Gras (Sommer und Herbst): E gibt 1 Korn und 1 Saatgut, nach 2 Tagen waechst es nach. Im Fruehling sind sie noch gruen, im Winter nicht da. Ein Feld kostet nur 3 Faser."},
	{"match": "Genommen: ", "text": "Die vier neuen Orte (Fischerhuette, Einsiedlerhuette, Signalstein, Schiffswrack) geben ihre Vorraete mit E ins Gepaeck. Trockenfleisch und Salz wachsen nach 2 Spieltagen nach."},
	{"match": "Notiz: ", "text": "Ein Zettel aus der Einsiedlerhuette - nur zum Lesen, er bleibt nicht im Gepaeck."},
	{"match": "Ein Fernrohr", "text": "Du hast das Fernrohr vom Gipfel: R haelt es vors Auge."},
	{"match": "Ein Windstein", "text": "Der Windstein zeigt oben rechts Windrichtung und Staerke."},
	{"match": "Gut geschlafen", "text": "Das Bett ist jetzt dein Aufwachpunkt."},
	{"match": "Ohnmaechtig geworden", "text": "Du bist ohnmaechtig geworden; Gepaeck bleibt, du wachst am Bett oder am Start auf."},
	{"match": "Spielstand geladen", "text": "Ein gespeicherter Stand wurde geladen."},
	{"match": "Neue Welt", "text": "Eine neue Welt mit diesem Seed wurde angelegt."},
	{"match": "Gespeichert", "text": "F5 (oder Autosave): gespeichert."},
	{"match": "Spickzettel offen", "text": "Solange die Tafel offen ist, ruhen Bewegung und Bauen."},
	{"match": "Foto", "text": "F12: Bildschirmfoto gespeichert oder fehlgeschlagen."},
	{"match": "Auf Server hochgeladen", "text": "Der Spielstand liegt auf dem Welt-Server."},
	{"match": "Hochladen fehlgeschlagen", "text": "Der Server hat den Stand nicht angenommen; lokal ist er gesichert."},
	{"match": "Hub nicht erreichbar", "text": "Keine Verbindung zum Mehrspieler-Hub."},
	{"match": "Hub nimmt dich nicht mehr an", "text": "Passwort, Spielversion oder Welt passen nicht mehr. Du spielst allein weiter; zum Verbinden ins Hauptmenue und neu beitreten."},
	{"match": "Hub offline", "text": "Verbindung weg: du spielst lokal weiter, Bauten wirken nur bei dir."},
	{"match": "Hub-Stand wurde neu geladen", "text": "Der Hub hat seinen Stand neu geschickt."},
	{"match": "Verbindung zur Welt verloren", "text": "Die Welt-Verbindung ist weg; lokal weiter."},
	{"match": "Wieder verbunden", "text": "Verbindung steht wieder; Offline-Bauten gehen an den Hub."},
	{"match": "Antrag gestellt", "text": "Du hast eine Aenderung von Zeit, Jahreszeit oder Wetter beantragt; alle muessen zustimmen."},
	{"match": "Angenommen:", "text": "Alle haben der Weltregie zugestimmt."},
	{"match": "Abgelehnt:", "text": "Jemand hat abgelehnt oder nicht geantwortet; nichts wurde geaendert."},
	{"match": "gefunden", "text": "Fund-Hinweis: Fundstueck, Fernrohr oder Windstein aufgenommen."},
	{"match": "Neue Stufe", "text": "Eine neue Stufe der Werkzeug- und Baurezepte ist freigeschaltet."},
	{"match": "Gipfel erreicht", "text": "Du stehst auf einem Gipfel."},
	{"match": "bis zum Morgen", "text": "Nachts (21 bis 5 Uhr) E am brennenden Feuer: es wird 06:00, ein Viertel Herz und volle Ausdauer. Im Regen ohne Dach wacht man nass auf und erholt sich nicht."},
	{"match": "Kein Schlaf im Kampf", "text": "Schlafen geht erst, wenn kein Gegner in 20 m ist und keiner jagt."},
	{"match": "Zu steil - mit", "text": "Hang ueber 45 Grad: ohne Kletterausruestung kommt man nicht hinauf (mit ihr bis 65 Grad, langsam). Der Hinweis erscheint hoechstens alle 10 s."},
	{"match": "Hier kein Schnee", "text": "Der Schlitten faehrt nur auf Schnee (Schneedecke mindestens zur Haelfte)."},
	{"match": "Kein Schnee auf dem Wasser", "text": "Der Schlitten rutscht nicht ins Wasser: er bleibt am Ufer stehen."},
	{"match": "Zu steil zum Rutschen", "text": "Ab 30 Grad Hang rutscht der Schlitten nicht mehr: er steht, E steigt ab."},
	{"match": "Aufgeprallt - der Schlitten steht", "text": "Baum oder Klippe stoppen den Schlitten auf der Stelle."},
	{"match": "Schlitten: A/D lenkt", "text": "Schlitten: A/D lenkt, S bremst, W schiebt an (kostet Ausdauer), E steigt ab."},
	{"match": "Abgestiegen - der Schlitten bleibt", "text": "Der Schlitten bleibt stehen; Shift+E nimmt ihn mit."},
	{"match": "Schlitten ausgelegt", "text": "Schlitten (Tab - Gepaeck - Auslegen): E setzt Dich drauf, Shift+E nimmt ihn auf."},
	{"match": "Miau", "text": "Die Katze mag dich. Sie streift um den Heimathafen und sitzt abends am Feuer."},
	{"match": "Der Hund", "text": "Der Huetehund: E wechselt zwischen Folgen und Bleiben. Knurrt er, ist ein Raubtier in der Naehe."},
	{"match": "Kein Mitspieler mit Briefkasten", "text": "Die Briefmoewe fliegt nur zu Mitspielern, die im Hub einen Briefkasten gebaut haben."},
	{"match": "Die Moewe", "text": "Briefmoewe: ein Brief je 60 Sekunden, hoechstens 250 Zeichen."},
	{"match": "Der Brief ist zu lang", "text": "Ein Brief hat hoechstens 250 Zeichen; der Zaehler unter dem Text wird rot."},
	{"match": "Der Briefkasten von", "text": "20 Briefe warten schon auf ihn; er holt sie beim naechsten Beitritt ab."},
	{"match": "Der Esel", "text": "Der Packesel folgt auf 4 m, geht nicht ins Wasser und keine Steilhaenge hinauf; ueber 40 m Abstand laeuft er an seinen Platz zurueck."},
	{"match": "Schlitten aufgenommen", "text": "Der Schlitten liegt im Gepaeck (Tab - Gepaeck - Auslegen)."},
	{"match": "Du hast schon einen Schlitten", "text": "Es passt nur ein Schlitten ins Gepaeck."},
	{"match": "Eine Ruine - hier liegt etwas", "text": "In dieser Ruine liegt ein Fundstueck (E nimmt es mit)."},
	{"match": "%s: %s", "text": "Rueckmeldung zu einem Werkzeug: Name, dann der Grund (z. B. \"Fehlt: Holz 2\")."},
]

const TICK_HUD := "Tasten-Hinweise im HUD"
const TICK_FINDS := "Funde melden"
const TICK_COLD := "Kaeltewarnung: Flash"
const TICK_PVP := "PvP erlauben"
const TICK_CENTER := "Hinweis in der Mitte"
const TICK_FPS := "FPS und Bildzeit anzeigen"
const TICK_GFX := "Grafik sparsam (Schatten aus, Sichtweite 60 %, ohne Kantenglaettung, 60 Bilder/s)"
const GFX_HINT := "Bei Grafikabsturz (Spiel endet ploetzlich): die Datei ProcWorld-OpenGL.bat starten."
const SEP_COLOR := Color(0.62, 0.62, 0.70, 0.75)
const SEP_GAP := 14   ## Hoehe der Trennzeile (Luft ober- und unterhalb der 1-px-Linie)

## T260: Gruppen der Steuerung und Reiter. Jeder KEYS-Eintrag nennt seine Gruppe ("group") und die Tastenkappen ("caps"):
## eine Kappe je Taste; "+", "/", "bis" sind Verbinder; "@mouse_l", "@mouse_r", "@mouse_w", "@arrows" sind gezeichnete Symbole (HelpIcon).
const GROUPS := [
	{"id": "bewegen", "title": "Bewegen", "icon": "walk"},
	{"id": "handeln", "title": "Handeln und Werkzeug", "icon": "hand"},
	{"id": "bauen", "title": "Bauen", "icon": "hammer"},
	{"id": "unterwegs", "title": "Unterwegs: Karte, Boot, Heimkehr", "icon": "boat"},
	{"id": "system", "title": "System und Dialoge", "icon": "system"},
]
const TABS := [
	{"id": "keys", "title": "Steuerung", "icon": "keyboard"},
	{"id": "screen", "title": "Anzeigen", "icon": "eye"},
	{"id": "msgs", "title": "Meldungen", "icon": "bubble"},
	{"id": "settings", "title": "Einstellungen", "icon": "gear"},
]
const CONNECTORS := ["+", "/", "bis"]
const ACCENT := Color(1.0, 0.86, 0.5)
const TEXT_COL := Color(0.92, 0.92, 0.95)
const MUTED := Color(0.68, 0.70, 0.76)
const PANEL_BG := Color(0.075, 0.085, 0.115, 0.96)

var ui: GameUi
var _root: Control
var _hud_check: CheckBox
var _find_check: CheckBox
var _cold_check: CheckBox
var _pvp_check: CheckBox
var _center_check: CheckBox
var _fps_check: CheckBox
var _gfx_check: CheckBox
var _scroll: ScrollContainer   ## Seite "Meldungen" (fuer right_edge_x)
var _search: LineEdit
var _pages: Array[ScrollContainer] = []
var _tab_buttons: Array[Button] = []
var _empty: Array[Label] = []
var _rows: Array[Dictionary] = []   ## {node, sep, page, group(Node oder null), q}
var _tab := 0
var _fs := 16
var is_open := false
var _was_captured := true

func _init() -> void:
	layer = 50   # ueber dem Fund-Hinweis (10), unter der Abstimmung (60)
	name = "CheatSheet"

func _ready() -> void:
	_build()
	_root.visible = false

func _font(h: float) -> int:
	return maxi(16, int(round(16.0 * h / 1080.0)))

func _build() -> void:
	var vp := get_viewport().get_visible_rect().size
	var fs := _font(vp.y)
	_fs = fs
	_root = Control.new()
	_root.name = "Sheet"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(vp.x * 0.04) if side in ["left", "right"] else int(vp.y * 0.05))
	_root.add_child(margin)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	var psb := StyleBoxFlat.new()
	psb.bg_color = PANEL_BG
	psb.border_color = Color(ACCENT, 0.45)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(14)
	psb.shadow_color = Color(0, 0, 0, 0.5)
	psb.shadow_size = 12
	psb.set_content_margin_all(18)
	psb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", psb)
	margin.add_child(panel)
	var frame := VBoxContainer.new()
	frame.name = "Frame"
	frame.add_theme_constant_override("separation", 10)
	panel.add_child(frame)
	frame.add_child(_build_header(fs))
	frame.add_child(_build_tabs(fs))
	var line := ColorRect.new()
	line.color = Color(ACCENT, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(line)
	var stack := Control.new()
	stack.name = "Pages"
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(stack)
	for i in TABS.size():
		var sc := ScrollContainer.new()
		sc.name = "Page_" + str(TABS[i]["id"])
		sc.set_anchors_preset(Control.PRESET_FULL_RECT)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		stack.add_child(sc)
		var box := VBoxContainer.new()
		box.name = "List"
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 0)
		sc.add_child(box)
		_pages.append(sc)
		var e := _label("", fs, MUTED)
		e.name = "Empty"
		e.visible = false
		box.add_child(e)
		_empty.append(e)
	_scroll = _pages[2]
	_scroll.name = "MessagesScroll"
	_build_keys(_pages[0].get_child(0), fs)
	_build_screen(_pages[1].get_child(0), fs)
	_build_messages(_pages[2].get_child(0), fs)
	_build_settings(_pages[3].get_child(0), fs)
	_show_tab(0)

# ---------------------------------------------------------------- Kopf und Reiter

func _build_header(fs: int) -> Control:
	var head := HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override("separation", 12)
	head.add_child(HelpIcon.new(&"help", fs * 2.0, ACCENT))
	var title := _label("Hilfe", fs + 12, ACCENT)
	title.name = "Title"
	head.add_child(title)
	var sub := _label("Spickzettel", fs, MUTED)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	# Suchfeld mit Lupe
	var sbox := PanelContainer.new()
	sbox.name = "SearchBox"
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(1, 1, 1, 0.07)
	ssb.border_color = Color(1, 1, 1, 0.22)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(8)
	ssb.content_margin_left = 8
	ssb.content_margin_right = 4
	sbox.add_theme_stylebox_override("panel", ssb)
	sbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sbox)
	var srow := HBoxContainer.new()
	sbox.add_child(srow)
	srow.add_child(HelpIcon.new(&"search", fs * 1.2, MUTED))
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = "Suchen: Pony, Boot, Wand ..."
	_search.custom_minimum_size = Vector2(fs * 16, 0)
	_search.add_theme_font_size_override("font_size", fs)
	_search.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_search.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_search.clear_button_enabled = true
	_search.text_changed.connect(_apply_filter)
	srow.add_child(_search)
	var close := HBoxContainer.new()
	close.add_theme_constant_override("separation", 6)
	close.add_child(_cap("F1", fs))
	close.add_child(_label("oder", fs, MUTED))
	close.add_child(_cap("Esc", fs))
	close.add_child(_label("schliesst", fs, MUTED))
	head.add_child(close)
	return head

func _build_tabs(fs: int) -> Control:
	var bar := HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := Button.new()
		b.name = "Tab_" + str(TABS[i]["id"])
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.text = str(TABS[i]["title"])
		b.add_theme_font_size_override("font_size", fs + 1)
		b.custom_minimum_size = Vector2(0, fs * 2.4)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(9)
			sb.content_margin_left = fs * 2.6
			sb.content_margin_right = fs * 1.0
			if st.begins_with("pressed") or st == "hover_pressed":
				sb.bg_color = Color(ACCENT, 0.22)
				sb.border_color = Color(ACCENT, 0.8)
				sb.set_border_width_all(2)
			elif st == "hover":
				sb.bg_color = Color(1, 1, 1, 0.10)
			else:
				sb.bg_color = Color(1, 1, 1, 0.04)
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", TEXT_COL)
		b.add_theme_color_override("font_pressed_color", ACCENT)
		b.add_theme_color_override("font_hover_pressed_color", ACCENT)
		var ic := HelpIcon.new(StringName(TABS[i]["icon"]), fs * 1.5, ACCENT)
		ic.position = Vector2(fs * 0.7, fs * 0.45)
		ic.size = Vector2(fs * 1.5, fs * 1.5)
		b.add_child(ic)
		var idx := i
		b.pressed.connect(func(): _show_tab(idx))
		bar.add_child(b)
		_tab_buttons.append(b)
	return bar

func _show_tab(i: int) -> void:
	_tab = clampi(i, 0, _pages.size() - 1)
	for k in _pages.size():
		_pages[k].visible = k == _tab
		_tab_buttons[k].set_pressed_no_signal(k == _tab)

# ---------------------------------------------------------------- Seiten

func _build_keys(box: VBoxContainer, fs: int) -> void:
	for g: Dictionary in GROUPS:
		var head := _group_head(box, str(g["title"]), StringName(g["icon"]), fs)
		var first := true
		for e: Dictionary in KEYS:
			if str(e.get("group", "system")) != str(g["id"]):
				continue
			var sep := _sep(box) if not first else null
			first = false
			var row := HBoxContainer.new()
			row.name = "KeyRow"
			row.set_meta("help_row", "key")
			row.add_theme_constant_override("separation", 16)
			var caps := HBoxContainer.new()
			caps.name = "Caps"
			caps.custom_minimum_size = Vector2(fs * 13, 0)
			caps.add_theme_constant_override("separation", 5)
			caps.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			for c in e.get("caps", [e["keys"]]):
				caps.add_child(_cap(str(c), fs))
			row.add_child(caps)
			var t := _label(str(e["text"]), fs, TEXT_COL)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(t)
			box.add_child(row)
			_add_row(row, sep, 0, head, "%s %s" % [e["keys"], e["text"]])

func _build_screen(box: VBoxContainer, fs: int) -> void:
	var first := true
	for e: Dictionary in SCREEN:
		var sep := _sep(box) if not first else null
		first = false
		var row := HBoxContainer.new()
		row.name = "ScreenRow"
		row.set_meta("help_row", "screen")
		row.add_theme_constant_override("separation", 14)
		var badge := PanelContainer.new()
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(1, 1, 1, 0.06)
		bsb.set_corner_radius_all(8)
		bsb.set_content_margin_all(5)
		badge.add_theme_stylebox_override("panel", bsb)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		badge.add_child(HelpIcon.new(StringName(e.get("icon", "info")), fs * 2.0, ACCENT))
		row.add_child(badge)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		col.add_child(_label(str(e["name"]), fs + 1, ACCENT))
		var t := _label(str(e["text"]), fs, TEXT_COL)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(t)
		row.add_child(col)
		box.add_child(row)
		_add_row(row, sep, 1, null, "%s %s" % [e["name"], e["text"]])

func _build_messages(box: VBoxContainer, fs: int) -> void:
	var intro := _label("Was eine Meldung unten im Bild bedeutet. Links steht ein Stueck des Meldungstexts, rechts die Erklaerung.", fs, MUTED)
	intro.name = "Intro"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	var first := true
	for m: Dictionary in MESSAGES:
		if str(m["text"]) == "":
			continue
		var sep := _sep(box) if not first else _gap(box, 8)
		first = false
		var row := HBoxContainer.new()
		row.name = "MsgRow"
		row.set_meta("help_row", "msg")
		row.add_theme_constant_override("separation", 16)
		var chip := PanelContainer.new()
		chip.name = "Chip"
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.42, 0.31, 0.10, 0.45)
		csb.border_color = Color(ACCENT, 0.35)
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(6)
		csb.content_margin_left = 8
		csb.content_margin_right = 8
		csb.content_margin_top = 2
		csb.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", csb)
		chip.custom_minimum_size = Vector2(fs * 19, 0)
		chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var match_text := str(m["match"]).strip_edges() if str(m["match"]).length() > 2 else "(%s)" % m["match"]
		var ml := _label(match_text, fs, ACCENT)
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chip.add_child(ml)
		row.add_child(chip)
		var t := _label(str(m["text"]), fs, TEXT_COL)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(t)
		box.add_child(row)
		_add_row(row, sep if sep is HSeparator else null, 2, null, "%s %s" % [m["match"], m["text"]])

func _build_settings(box: VBoxContainer, fs: int) -> void:
	_group_head(box, "Anzeige im Spiel", &"eye", fs)
	_hud_check = _tick(box, "TickHudHints", TICK_HUD, "hud_hints", fs, "Die Zeile mit den wichtigsten Tasten oben rechts.")
	_sep(box)
	_find_check = _tick(box, "TickFinds", TICK_FINDS, "find_banner", fs, "Grosse Schrift in der Mitte, wenn du etwas findest.")
	_sep(box)
	_center_check = _tick(box, "TickCenterHint", TICK_CENTER, "center_hint", fs, "Was E beim Angeschauten tut (die Taste wirkt auch ohne Hinweis).")
	_sep(box)
	_cold_check = _tick(box, "TickColdFlash", TICK_COLD, "cold_flash", fs, "Blauer Bildrand-Flash alle 2 Minuten bei beissender Kaelte (das Thermometer bleibt).")   # T410
	_sep(box)
	_fps_check = _tick(box, "TickFps", TICK_FPS, "fps_anzeige", fs, "Rechts unter der Minikarte: Bilder je Sekunde, Bildzeit und das laengste Bild. Auch mit F4.")   # T476
	_group_head(box, "Mehrspieler", &"gear", fs)
	_pvp_check = _tick(box, "TickPvp", TICK_PVP, "pvp", fs, "Nur im Hub-Spiel: Axt und Pfeile treffen andere Spieler - nur, wenn beide es an haben. Das Gepaeck bleibt.")   # T477
	_group_head(box, "Grafik", &"gear", fs)
	_gfx_check = _tick(box, "TickGfxLow", TICK_GFX, "gfx_low", fs, "")   # T235
	_gfx_check.toggled.connect(func(_on): Graphics.apply(get_tree().get_first_node_in_group(&"pw_world")))
	_build_form_style(box, fs)   # T341
	var gh := _label(GFX_HINT, fs, MUTED)
	gh.name = "GfxHint"
	gh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(gh)
	_group_head(box, "Version und Update", &"star", fs)
	_build_update(box, fs)

## T341: Formstufe (Kloetzchen / Mittel / Glatt) als Auswahl; wirkt sofort, in der Spieler-Datei gesichert (PlayerSettings "form_style").
## T346: vier Zeilen (Baeume, Tiere, Steine, Buesche), jede sofort wirksam und gespeichert; die Zeile "Alle auf ..." setzt alle vier.
const FORM_LABEL := "Alle Formen auf ..."
const FORM_STEPS := ["Kloetzchen (eckig)", "Mittel (facettiert)", "Glatt (rund)"]
var _form_option: OptionButton
var _kind_options := {}

func _build_form_style(box: VBoxContainer, fs: int) -> void:
	var row := HBoxContainer.new()
	row.name = "FormStyleRow"
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label(FORM_LABEL, fs, TEXT_COL))
	_form_option = OptionButton.new()
	_form_option.name = "FormStyleOption"
	_form_option.add_theme_font_size_override("font_size", fs)
	_form_option.add_item("waehlen ...")
	for nm in FORM_STEPS:
		_form_option.add_item(nm)
	_form_option.select(0)
	_form_option.item_selected.connect(func(i: int):
		if i <= 0:
			return
		var w := get_tree().get_first_node_in_group(&"pw_world")
		if w != null and w.has_method("set_form_style"):
			w.set_form_style(i - 1)
		else:
			FormStyle.save_all(i - 1)
		_form_sync()
		_form_option.select(0))   # Schnellumschalter: zeigt danach wieder "waehlen"
	row.add_child(_form_option)
	box.add_child(row)
	for kind in FormStyle.KINDS:
		var kr := HBoxContainer.new()
		kr.name = "FormKindRow_" + String(kind)
		kr.add_theme_constant_override("separation", 12)
		kr.add_child(_label("Formen: " + String(FormStyle.KIND_NAMES[kind]), fs, TEXT_COL))
		var ob := OptionButton.new()
		ob.name = "FormKindOption_" + String(kind)
		ob.add_theme_font_size_override("font_size", fs)
		for nm in FORM_STEPS:
			ob.add_item(nm)
		ob.select(FormStyle.of(kind))
		ob.item_selected.connect(func(i: int):
			var w := get_tree().get_first_node_in_group(&"pw_world")
			if w != null and w.has_method("set_form_kind"):
				w.set_form_kind(kind, i)
			else:
				FormStyle.save_kind(kind, i))
		_kind_options[kind] = ob
		kr.add_child(ob)
		box.add_child(kr)

## Anzeige der vier Zeilen an die Stufen angleichen (nichts schreiben).
func _form_sync() -> void:
	for kind in _kind_options:
		(_kind_options[kind] as OptionButton).select(FormStyle.of(kind))

## Haken mit Erklaerung darunter; schreibt sofort in PlayerSettings (wie T157).
func _tick(box: VBoxContainer, nm: String, text: String, key: String, fs: int, note: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.name = nm
	cb.text = text
	cb.add_theme_font_size_override("font_size", fs)
	cb.button_pressed = PlayerSettings.get_bool(key)
	cb.toggled.connect(func(on): PlayerSettings.set_bool(key, on))
	box.add_child(cb)
	if note != "":
		var n := _label(note, fs, MUTED)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var mc := MarginContainer.new()
		mc.add_theme_constant_override("margin_left", 32)
		mc.add_child(n)
		box.add_child(mc)
	return cb

## T252: Update-Zeile (Zustand aus dem Updater-Knoten der Welt) mit Knoepfen.
var _upd_label: Label
var _upd_btn: Button
var _upd_dl: Button
var _upd_apply: Button
var _upd_cancel: Button

func _updater() -> Updater:
	return get_tree().get_first_node_in_group("pw_updater") as Updater

func _build_update(box: VBoxContainer, fs: int) -> void:
	_upd_label = Label.new()
	_upd_label.name = "UpdateText"
	_upd_label.add_theme_font_size_override("font_size", fs)
	_upd_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_upd_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_upd_btn = Button.new()
	_upd_btn.name = "UpdateCheck"
	_upd_btn.text = "Nach Update suchen"
	_upd_btn.pressed.connect(func(): if _updater() != null: _updater().check())
	row.add_child(_upd_btn)
	_upd_dl = Button.new()
	_upd_dl.name = "UpdateDownload"
	_upd_dl.text = "Herunterladen"
	_upd_dl.pressed.connect(func(): if _updater() != null: _updater().download())
	row.add_child(_upd_dl)
	_upd_apply = Button.new()   # T430: macOS ersetzt ueber ProcWorld-Update.command
	_upd_apply.name = "UpdateApply"
	_upd_apply.text = "Beenden und ersetzen"
	_upd_apply.pressed.connect(func(): if _updater() != null: _updater().replace_and_quit())
	row.add_child(_upd_apply)
	_upd_cancel = Button.new()
	_upd_cancel.name = "UpdateCancel"
	_upd_cancel.text = "Abbrechen"
	_upd_cancel.pressed.connect(func(): if _updater() != null: _updater().cancel())
	row.add_child(_upd_cancel)
	_update_refresh()

func _process(_d: float) -> void:
	if is_open:
		_update_refresh()

func _update_refresh() -> void:
	var u := _updater()
	if u == null:
		_upd_label.text = "Build %d (keine Update-Pruefung in diesem Lauf)" % Updater.build()
		_upd_dl.visible = false
		_upd_apply.visible = false
		_upd_cancel.visible = false
		return
	var t := "Build %d - %s" % [Updater.build(), u.message if u.message != "" else "noch nicht geprueft"]
	if u.state == "available" or u.state == "downloading" or u.state == "ready":
		t += "\n" + str(u.info.get("notes", ""))
	if u.state == "downloading":
		t += "\n" + u.progress_text()   # T445: mit Groesse "37 % - 12,4 MB von 62,1 MB", ohne "12,4 MB geladen" (nie 0 % bei fliessenden Bytes)
	_upd_label.text = t
	_upd_dl.visible = u.state == "available"
	_upd_apply.visible = u.state == "ready" and u.prepare_ready()
	_upd_cancel.visible = u.state == "downloading"
	_upd_btn.disabled = u.state == "checking" or u.state == "downloading"

# ---------------------------------------------------------------- Suche

func _add_row(node: Control, sep: Control, page: int, group: Control, q: String) -> void:
	_rows.append({"node": node, "sep": sep, "page": page, "group": group, "q": q.to_lower()})

## T260: Suchwort filtert alle Seiten gleichzeitig. Reiter zeigen die Trefferzahl; hat der offene Reiter keinen Treffer,
## springt die Ansicht zum ersten Reiter mit Treffern. Trennlinien und Gruppenkoepfe folgen den sichtbaren Zeilen.
func _apply_filter(q: String) -> void:
	var words := q.strip_edges().to_lower().split(" ", false)
	var hits := []
	hits.resize(_pages.size())
	hits.fill(0)
	var seen_in := {}   # Gruppe (oder Seite) -> schon eine sichtbare Zeile
	var group_hits := {}
	for r: Dictionary in _rows:
		var ok := true
		for wd in words:
			if not str(r["q"]).contains(wd):
				ok = false
				break
		(r["node"] as Control).visible = ok
		var key: Variant = r["group"] if r["group"] != null else r["page"]
		if r["sep"] != null:
			(r["sep"] as Control).visible = ok and seen_in.has(key)
		if ok:
			seen_in[key] = true
			hits[r["page"]] += 1
			if r["group"] != null:
				group_hits[r["group"]] = true
	for r: Dictionary in _rows:
		if r["group"] != null:
			(r["group"] as Control).visible = words.is_empty() or group_hits.has(r["group"])
	for k in _pages.size():
		var searchable := k < 3
		_tab_buttons[k].text = str(TABS[k]["title"]) + (("   %d" % hits[k]) if not words.is_empty() and searchable else "")
		_empty[k].visible = searchable and not words.is_empty() and hits[k] == 0
		_empty[k].text = "Nichts gefunden fuer \"%s\"." % q.strip_edges()
	if not words.is_empty() and (_tab >= 3 or hits[_tab] == 0):
		for k in 3:
			if hits[k] > 0:
				_show_tab(k)
				break

func hit_count(page: int) -> int:
	var n := 0
	for r: Dictionary in _rows:
		if r["page"] == page and (r["node"] as Control).visible:
			n += 1
	return n

# ---------------------------------------------------------------- Bausteine

## Tastenkappe: helle Taste mit dunklerer Unterkante; "+", "/", "bis" sind Verbinder; "@..." ein gezeichnetes Symbol.
func _cap(t: String, fs: int) -> Control:
	if t in CONNECTORS:
		var l := _label(t, fs, MUTED)
		l.name = "Join"
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return l
	var p := PanelContainer.new()
	p.name = "Cap"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.86, 0.84, 0.78)
	sb.border_color = Color(0.50, 0.47, 0.41)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	if t.begins_with("@"):
		sb.bg_color = Color(0.26, 0.28, 0.34)
		sb.border_color = Color(0.13, 0.14, 0.18)
		sb.content_margin_left = 3
		sb.content_margin_right = 3
		sb.content_margin_right = 8
		p.add_theme_stylebox_override("panel", sb)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		hb.add_child(HelpIcon.new(StringName(t.substr(1)), fs * 1.5, Color(0.93, 0.93, 0.95)))
		var word: String = {"@mouse_l": "Links", "@mouse_r": "Rechts", "@mouse_w": "Rad", "@arrows": "Pfeile"}.get(t, "")
		if word != "":
			var wl := _label(word, fs, Color(0.93, 0.93, 0.95))
			wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(wl)
		p.add_child(hb)
	else:
		p.add_theme_stylebox_override("panel", sb)
		var l := _label(t, fs, Color(0.12, 0.12, 0.15))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(fs * 0.9, 0)
		p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _group_head(box: VBoxContainer, title: String, icon: StringName, fs: int) -> Control:
	var mc := MarginContainer.new()
	mc.name = "GroupHead"
	mc.add_theme_constant_override("margin_top", 14 if box.get_child_count() > 1 else 2)
	mc.add_theme_constant_override("margin_bottom", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(HelpIcon.new(icon, fs * 1.6, ACCENT))
	row.add_child(_label(title, fs + 4, ACCENT))
	mc.add_child(row)
	box.add_child(mc)
	return mc

func _gap(box: VBoxContainer, h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(c)
	return c

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## T176: duenne Trennlinie ueber die volle Spaltenbreite, SEP_GAP hoch (Luft ober- und unterhalb).
func _sep(parent: Control) -> HSeparator:
	var s := HSeparator.new()
	s.name = "Sep"
	var line := StyleBoxLine.new()
	line.color = SEP_COLOR
	line.thickness = 1
	s.add_theme_stylebox_override("separator", line)
	s.add_theme_constant_override("separation", SEP_GAP)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)
	return s

func toggle() -> void:
	set_open(not is_open)

func set_open(open: bool) -> void:
	if open == is_open:
		return
	if open and ((ui != null and ui.panel_open) or (Modals.any_open() and not Modals.is_open(&"cheat_sheet"))):
		return   # ein anderer Dialog hat Vorrang
	is_open = open
	_root.visible = open
	if open:
		Modals.open(&"cheat_sheet")
		_hud_check.set_pressed_no_signal(PlayerSettings.get_bool("hud_hints"))   # Anzeige angleichen, nichts schreiben
		_find_check.set_pressed_no_signal(PlayerSettings.get_bool("find_banner"))
		_center_check.set_pressed_no_signal(PlayerSettings.get_bool("center_hint"))
		_fps_check.set_pressed_no_signal(PlayerSettings.get_bool("fps_anzeige"))
		_cold_check.set_pressed_no_signal(PlayerSettings.get_bool("cold_flash"))
		_pvp_check.set_pressed_no_signal(PlayerSettings.get_bool("pvp"))
		_gfx_check.set_pressed_no_signal(PlayerSettings.get_bool("gfx_low"))
		_form_sync()   # T341/T346
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	else:
		_search.release_focus()
		Modals.close(&"cheat_sheet")
	if ui != null:
		ui._set_blocked(open)
		ui._set_mouse(not open)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

## F1 und Esc. Vor GameUi und GUI-Fokus (wie die anderen Modale).
## T260: Steht der Cursor im Suchfeld, gehen Buchstaben (auch B) und Pfeile ans Feld; Esc leert erst das Feld, dann schliesst es.
## Sonst wechseln Pfeil links / rechts den Reiter.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.physical_keycode
	var typing := is_open and _search != null and _search.has_focus()
	if k == KEY_F1:
		toggle()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and is_open and Modals.top() == &"cheat_sheet":
		if typing and _search.text != "":
			_search.text = ""
			_apply_filter("")
		else:
			set_open(false)
		get_viewport().set_input_as_handled()
	elif typing:
		return
	elif k == KEY_B and is_open:
		if ui != null:
			ui.flash("Spickzettel offen - F1 oder Esc schliesst ihn, dann kannst du bauen")
		get_viewport().set_input_as_handled()
	elif (k == KEY_LEFT or k == KEY_RIGHT) and is_open and Modals.top() == &"cheat_sheet":
		_show_tab(wrapi(_tab + (1 if k == KEY_RIGHT else -1), 0, _pages.size()))
		get_viewport().set_input_as_handled()

## Fuer Tests: wo die Seiten (rechts) enden.
func right_edge_x() -> float:
	var r := _scroll.get_global_rect() if _scroll != null else Rect2()
	return r.end.x
