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

const KEYS := [
	{"keys": "W A S D", "text": "Gehen (Pony: A/D lenkt, W reitet, Bogen im Sattel moeglich); an der Leiter: W hinauf, S hinab, oben auf der Decke S steigt ein", "codes": ["KEY_W", "KEY_A", "KEY_S", "KEY_D"]},
	{"keys": "Shift", "text": "Rennen (mit Schild nicht moeglich)", "codes": ["KEY_SHIFT"]},
	{"keys": "Leertaste", "text": "Springen; an der Leiter: loslassen", "codes": ["KEY_SPACE"]},
	{"keys": "E", "text": "Benutzt, was im Fadenkreuz steht (der Hinweis darunter sagt was): ernten, Fundstueck oder Beute nehmen, Tuer, Boot, Pony fuettern, Bienenkorb, Wasser schoepfen am See/Brunnen/Zisterne (Schlauch fasst 3; eine Zisterne bis 8 m neben dem Brunnen fuellt bei Regen dessen Vorrat, bis 6); im Sattel/Boot: absteigen", "codes": ["KEY_E"]},
	{"keys": "Shift+E", "text": "Aufnehmen: Boot oder liegenden Flugdrachen (abgelegt wird ueber Tab - Gepaeck)"},
	{"keys": "Linke Maustaste", "text": "Schlagen / ernten mit der Axt; im Baumodus Modul setzen; mit dem Bogen: halten spannt (1,2 s), loslassen schiesst", "codes": []},
	{"keys": "Rechte Maustaste", "text": "Schild halten (blockt nur von vorn); im Baumodus Modul entfernen; im Flug: halten = umschauen (die Maus lenkt dann nicht)", "codes": []},
	{"keys": "Q", "text": "Werkzeug in der Hand wechseln (leer, Axt, Fackel)", "codes": ["KEY_Q"]},
	{"keys": "Tab", "text": "Rezepte, Gepaeck und Werkzeuge", "codes": ["KEY_TAB"]},
	{"keys": "B", "text": "Baumodus an / aus", "codes": ["KEY_B"]},
	{"keys": "V", "text": "Bauliste aus / ein (Baumodus bleibt; Wahl mit 1-9 oder Mausrad, Zeile unten nennt das Modul)", "codes": ["KEY_V"]},
	{"keys": "1 - 9", "text": "Bauplatz (Hotbar) waehlen; in Dialogen: Antwort", "codes": ["KEY_1", "KEY_2", "KEY_3", "KEY_4", "KEY_5", "KEY_6", "KEY_7", "KEY_8", "KEY_9"]},
	{"keys": "R", "text": "Modul drehen (Baumodus); gedrueckt halten: Fernrohr", "codes": ["KEY_R"]},
	{"keys": "Shift+R", "text": "Heimsprung zum gebundenen Heimkehr-Stein (Splitter im Gepaeck; nicht im Kampf, nicht im Wasser, 60 s Pause); mehrere gebundene Steine: Auswahl mit Pfeilen, Enter springt, Esc bricht ab", "codes": ["KEY_R"]},
	{"keys": "Enter", "text": "In Auswahlmenues (Heimkehr-Stein): gewaehltes Ziel nehmen; im Chat: senden", "codes": ["KEY_ENTER", "KEY_KP_ENTER"]},
	{"keys": "F", "text": "Modul unter dem Fadenkreuz aufnehmen und verschieben (Baumodus)", "codes": ["KEY_F"]},
	{"keys": "T", "text": "Chat (nur mit Hub), Enter sendet; am Steuer: Autopilot zur naechsten betretenen Insel (nochmal T: naechstes Ziel)", "codes": ["KEY_T"]},
	{"keys": "M", "text": "Karte", "codes": ["KEY_M"]},
	{"keys": "X", "text": "Im Boot auf offener See: Zeitraffer 3x (nur allein; jede Taste, Land unter 80 m, Kreatur unter 40 m oder Schaden beendet ihn)", "codes": ["KEY_X"]},
	{"keys": "In der Karte: Mausrad, Ziehen, Pfeile, C / Pos1", "text": "Zoomen (1x bis 8x), Ausschnitt verschieben, auf dich zentrieren", "codes": ["KEY_C", "KEY_HOME", "KEY_LEFT", "KEY_RIGHT", "KEY_UP", "KEY_DOWN"]},
	{"keys": "N", "text": "Ton an / aus (bei einer Abstimmung: Nein)", "codes": ["KEY_N"]},
	{"keys": "J", "text": "Bei einer Weltregie-Abstimmung: Ja", "codes": ["KEY_J"]},
	{"keys": "F1", "text": "Diese Tafel", "codes": ["KEY_F1"]},
	{"keys": "F3", "text": "Debug-Menue (im Hub: Antraege an alle)", "codes": ["KEY_F3"]},
	{"keys": "F5", "text": "Speichern", "codes": ["KEY_F5"]},
	{"keys": "F12", "text": "Bildschirmfoto", "codes": ["KEY_F12"]},
	{"keys": "Esc", "text": "Zurueck: schliesst das oberste Fenster, gibt die Maus frei", "codes": ["KEY_ESCAPE"]},
]

const SCREEN := [
	{"name": "Herzen (oben)", "text": "Leben: drei Herzen zu je vier Vierteln (das Herz fuellt sich von unten). Treffer kosten Viertel: Nachtkreatur 4, Steinlaeufer, Waechter und Wolf 8, Bergriese 12 - dunkle Varianten mehr, blasse weniger. Kurz nach einem Treffer bist du geschuetzt; 15 s ohne Treffer waechst alle 5 s ein Viertel nach."},
	{"name": "Kompass mit Norden", "text": "Band oben mit der Blickrichtung; N markiert Norden."},
	{"name": "Minimap / Karte (M)", "text": "Zeigt, wo du schon warst (aufgedeckt) und die Punkte von Ruinen und Bauten. Eine kleine Brunnen-Ruine etwa 350 m vom Start birgt den Brunnenbauer-Plan (Brunnen, Holzsteg, Zisterne); der Steinmetz-Plan liegt in einer zweiten Truhe der Werkstatt-Ruine auf der Nachbarinsel."},
	{"name": "Uhr und Jahreszeit", "text": "Tageszeit und Jahreszeit; ein Tag dauert 60 Minuten, eine Jahreszeit drei Tage."},
	{"name": "Wetterzeichen", "text": "Regen, Schnee oder Wolken; Schnee und Frost veraendern Boden und Pflanzen."},
	{"name": "Windpfeil (nur mit Windstein)", "text": "Oben rechts: Windrichtung und Staerke."},
	{"name": "Zutraulichkeit (Pony)", "text": "Beim Zielen auf ein Pony: wie sehr es dir traut. Ab 0,6 und 5 Gaben kannst du aufsteigen."},
	{"name": "Lebensbalken ueber Kreaturen", "text": "Erscheint in der Naehe; jeder Abschnitt ist ein Axttreffer."},
	{"name": "Roter Ring am Boden", "text": "Ein Bergriese holt aus: 1,5 s spaeter trifft sein Schlag jeden im Ring (6 m), auch hinter dem Schild. Raus aus dem Ring!"},
	{"name": "Schattenwolf (nur nachts)", "text": "Tags nicht zu sehen. Er verliert deine Spur, wenn du durch tiefes Wasser (ab 1,5 m) gehst - nach 3 s gibt er auf."},
	{"name": "Materialzeile oben links", "text": "Holz, Stein, Faser, Wachs (und Harz, Honig) im Gepaeck."},
	{"name": "Hotbar unten", "text": "Die Bauplaene 1 - 9; ein Schloss heisst: noch gesperrt (Werkbank oder Fundstueck noetig)."},
	{"name": "Hand unten rechts", "text": "[Q] zeigt, was du in der Hand haelst."},
	{"name": "Tasten-Hinweise (oben rechts)", "text": "Die Zeile mit den wichtigsten Tasten; unten in dieser Tafel abschaltbar."},
	{"name": "Fund-Hinweis (Mitte)", "text": "Grosse Schrift: etwas gefunden (Fundstueck, Gipfel, neue Stufe); unten abschaltbar."},
	{"name": "Hinweis unter dem Fadenkreuz", "text": "Was E (und Shift+E) beim Angeschauten tun; oben in dieser Tafel abschaltbar - die Tasten wirken dann trotzdem."},
	{"name": "Umrisse am Horizont", "text": "Ein Nachbar-Archipel: blass ab 3,5 km Abstand, ab 1,2 km steht seine echte Kueste."},
	{"name": "Eis auf den Seen", "text": "Im tiefsten Winter (Jahrestag 10,5 bis 12) tragen die Seen; man rutscht 2 - 3 m nach, kein Kaelteschaden auf dem Eis. Das Meer friert nie."},
]

## "match": fester Textteil der Meldung (ohne Platzhalter), "text": was sie bedeutet.
const MESSAGES := [
	{"match": "braucht Waende darunter", "text": "Eine Decke ruht nur auf Waenden: erst Waende bauen, dann die Decke."},
	{"match": "Darunter fehlt die Stuetze", "text": "Unter der Platte stehen keine tragenden Waende."},
	{"match": "Die Decke darueber verliert ihre Wand", "text": "Wenn du diese Wand entfernst oder verschiebst, haengt die Decke darueber in der Luft."},
	{"match": "braucht eine Wand", "text": "Dieses Modul sitzt nur an einer Wandkante."},
	{"match": "braucht Wasser am Ufer", "text": "Boote setzt du nur am Ufer ab."},
	{"match": "an der Stelle", "text": "Dem Modul fehlt etwas an der Stelle (Wand, Tischplatte, Boden darunter)."},
	{"match": "Platz belegt", "text": "Hier steht schon ein Modul; die Zelle ist besetzt."},
	{"match": "Du hast schon einen", "text": "Diesen Gegenstand (z. B. Flugdrachen) kannst du nur einmal tragen."},
	{"match": "Fehlt:", "text": "Material fehlt; die Zahl sagt, wie viel."},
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
	{"match": "Bauen:", "text": "Baumodus: Linksklick setzt, Rechtsklick entfernt, R dreht, B beendet."},
	{"match": "Gemeinschaftsbau abgerissen", "text": "Das Modul hatte keinen Erbauer mehr; es gibt kein Material zurueck."},
	{"match": "Honig", "text": "Ertrag aus einem Bienenkorb: Honig."},
	{"match": "Wachs", "text": "Ertrag aus einem Bienenkorb: Wachs."},
	{"match": "Kein Flachs", "text": "Zum Fuettern eines Ponys brauchst du Flachs (Faser-Art)."},
	{"match": "Pony gefuettert", "text": "Zaehler der Gaben; ab fuenf Gaben und genug Zutraulichkeit kannst du aufsteigen."},
	{"match": "Das Pony traut dir noch nicht", "text": "Ruhig in der Naehe bleiben: nach etwa 15 s ist das Pony zahm (fuer immer). Reiten geht, wenn es einmal 5 Gaben (Flachs) bekommen hat."},
	{"match": "Das Pony braucht erst einen Flachs", "text": "Der Futterzaehler sinkt um 1 je 10 Minuten; Aufsteigen geht ab 3. Ein bis zwei Flachs genuegen - keine neue Fuenf-Runde."},
	{"match": "Im Sattel nur der Bogen", "text": "Auf dem Pony bleiben Axt und Schild weggepackt; Q waehlt den Bogen (wenn du einen hast) - spannen, zielen und schiessen gehen auch im Ritt."},
	{"match": "Das Pony ist erschrocken", "text": "Nach einem Werkzeugtreffer haelt auch ein zahmes Pony 60 s Abstand. Es bleibt zahm."},
	{"match": "Aufgestiegen", "text": "Du reitest; E steigt ab."},
	{"match": "Hier gibt es kein Wasser", "text": "Wasser gibt es am See (auch zugefroren), am Brunnen oder an der Zisterne - nicht im Meer. Verarbeitet wird es im Tab-Menue unter Verarbeiten."},
	{"match": "Kein Heimstein gebunden", "text": "Am Heimkehr-Stein mit E den Splitter herstellen und dann binden - danach bringt Shift+R dich zurueck."},
	{"match": "Zinnen brauchen eine Steinwand darunter", "text": "Der Zinnenaufsatz sitzt nur auf einer Stein- oder Turmwand (oder einem Rundbogen-Fenster)."},
	{"match": "Der Grat braucht einen Dachfirst", "text": "Den Schiefer-Dachgrat setzt du auf die obere Kante einer Dachschraege (den First)."},
	{"match": "Das Pony traut dem Eis nicht", "text": "Ponys gehen nicht aufs Eis der zugefrorenen Seen; aufsteigen geht am Ufer."},
	{"match": "Archipel", "text": "Du bist in einen anderen Archipel uebergesetzt (Gitterlage, z. B. 1 / 0); der alte Archipel steht dahinter als Umriss."},
	{"match": "Segel angebracht", "text": "Das Boot im Gepaeck hat jetzt ein Segel: 9 m/s statt 5 m/s (1,5 km Meer in knapp 3 Minuten)."},
	{"match": "Fuer ein Segel fehlt", "text": "Ein Segel kostet 3 Faser und 2 Holz (Tab - Gepaeck, Boot)."},
	{"match": "Kein Boot im Gepaeck", "text": "Das Segel kommt an das getragene Boot (Shift+E nimmt ein Boot auf)."},
	{"match": "Das Boot hat schon ein Segel", "text": "Ein Segel je Boot."},
	{"match": "Die Bruecke braucht an beiden Enden festes Ufer", "text": "Die Steinbruecke (6 m) muss mit beiden Enden auf trockenem Land liegen; die Enden duerfen hoechstens 0,6 m auseinander liegen. Quer ueber Bach oder Senke setzen, R dreht."},
	{"match": "Der Holzsteg braucht ein Ende am Ufer", "text": "Den Holzsteg (4 m) quer zum Ufer setzen: ein Ende auf flachem Strand, das andere ueber mindestens 0,3 m tiefem Wasser. R dreht."},
	{"match": "Du sitzt", "text": "Du sitzt auf dem Stuhl: Blick +-60 Grad, Essen und Trinken ueber Tab - Gepaeck. Aufstehen mit E, Leertaste oder W."},
	{"match": "Im Sitzen wird nicht gebaut", "text": "Erst aufstehen (E, Leertaste oder W), dann B fuer den Baumodus."},
	{"match": "Der Stuhl ist weg", "text": "Der Stuhl, auf dem du sassest, wurde abgerissen oder verschoben - du stehst daneben."},
	{"match": "Erst aufstehen", "text": "Im Sitzen geht der Heimsprung nicht - erst aufstehen (E, Leertaste oder W)."},
	{"match": "Der Waechter zieht sich zurueck", "text": "Ein Ruinenwaechter, der an seiner Reviergrenze steht, waehrend du draussen bist, zieht sich 2 s schnell zu seinem Posten zurueck - in der Zeit prallt jeder Treffer ab. Wer ihn besiegen will, muss ins Revier."},
	{"match": "Im Kampf - keine Ueberfahrt", "text": "Im Koop setzt jeder allein ueber - nur nicht, solange eine Kreatur dich jagt (30 m). Erst den Kampf beenden oder davonsegeln."},
	{"match": "Ueberfahrt abgelehnt", "text": "Chat-Zeile zur abgelehnten Ueberfahrt: du bist gerade im Kampf."},
	{"match": "Erst absteigen bzw. landen", "text": "Im Sattel oder im Flug wechselt der Archipel nicht."},
	{"match": "Abgestiegen", "text": "Das Pony bleibt stehen, wo du abgestiegen bist."},
	{"match": "Du traegst schon ein Boot", "text": "Nur ein Boot im Gepaeck."},
	{"match": "Boot abgesetzt", "text": "Das Boot liegt im Wasser; E steigt ein."},
	{"match": "Autopilot:", "text": "Das Boot faehrt allein zum Ufer der Insel und legt an; A/D/W/S uebernimmt sofort."},
	{"match": "Angekommen —", "text": "Der Autopilot hat angelegt und ist aus."},
	{"match": "Autopilot aus", "text": "Du steuerst wieder selbst (oder der Weg war versperrt)."},
	{"match": "Kein Ziel —", "text": "Der Autopilot faehrt nur zu Inseln, auf denen du schon gestanden hast (Heimat immer), in Sichtweite."},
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
	{"match": "Auf dem Wasser gelandet", "text": "Der Drachen treibt; Shift+E nimmt ihn auf."},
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
	{"match": "Hier ist nichts zu holen", "text": "Diese Ruine hat kein Fundstueck."},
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
	{"match": "Eine Ruine - hier liegt etwas", "text": "In dieser Ruine liegt ein Fundstueck (E nimmt es mit)."},
	{"match": "%s: %s", "text": "Rueckmeldung zu einem Werkzeug: Name, dann der Grund (z. B. \"Fehlt: Holz 2\")."},
]

const TICK_HUD := "Tasten-Hinweise im HUD"
const TICK_FINDS := "Funde melden"
const TICK_CENTER := "Hinweis in der Mitte"
const TICK_GFX := "Grafik sparsam (Schatten aus, Sichtweite 60 %, ohne Kantenglaettung, 60 Bilder/s)"
const GFX_HINT := "Bei Grafikabsturz (Spiel endet ploetzlich): die Datei ProcWorld-OpenGL.bat starten."
const SEP_COLOR := Color(0.62, 0.62, 0.70, 0.75)
const SEP_GAP := 14   ## Hoehe der Trennzeile (Luft ober- und unterhalb der 1-px-Linie)

var ui: GameUi
var _root: Control
var _hud_check: CheckBox
var _find_check: CheckBox
var _center_check: CheckBox
var _gfx_check: CheckBox
var _scroll: ScrollContainer
var _left: Control
var _right: Control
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
	_root = Control.new()
	_root.name = "Sheet"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(vp.x * 0.04) if side in ["left", "right"] else int(vp.y * 0.05))
	_root.add_child(margin)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", int(vp.x * 0.03))
	margin.add_child(cols)
	# linke Spalte: Steuerung, Anzeigen, Haken
	var lscroll := ScrollContainer.new()
	lscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.size_flags_stretch_ratio = 1.0
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(lscroll)
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.add_child(_left)
	_head(_left, "Spickzettel  (F1 oder Esc schliesst)", fs + 6)
	_head(_left, "Einstellungen", fs + 2)
	_hud_check = CheckBox.new()
	_hud_check.name = "TickHudHints"
	_hud_check.text = TICK_HUD
	_hud_check.add_theme_font_size_override("font_size", fs)
	_hud_check.button_pressed = PlayerSettings.get_bool("hud_hints")
	_hud_check.toggled.connect(func(on): PlayerSettings.set_bool("hud_hints", on))
	_left.add_child(_hud_check)
	_find_check = CheckBox.new()
	_find_check.name = "TickFinds"
	_find_check.text = TICK_FINDS
	_find_check.add_theme_font_size_override("font_size", fs)
	_find_check.button_pressed = PlayerSettings.get_bool("find_banner")
	_find_check.toggled.connect(func(on): PlayerSettings.set_bool("find_banner", on))
	_left.add_child(_find_check)
	_center_check = CheckBox.new()
	_center_check.name = "TickCenterHint"
	_center_check.text = TICK_CENTER
	_center_check.add_theme_font_size_override("font_size", fs)
	_center_check.button_pressed = PlayerSettings.get_bool("center_hint")
	_center_check.toggled.connect(func(on): PlayerSettings.set_bool("center_hint", on))
	_left.add_child(_center_check)
	_gfx_check = CheckBox.new()   # T235
	_gfx_check.name = "TickGfxLow"
	_gfx_check.text = TICK_GFX
	_gfx_check.add_theme_font_size_override("font_size", fs)
	_gfx_check.button_pressed = PlayerSettings.get_bool("gfx_low")
	_gfx_check.toggled.connect(func(on):
		PlayerSettings.set_bool("gfx_low", on)
		Graphics.apply(get_tree().get_first_node_in_group(&"pw_world")))
	_left.add_child(_gfx_check)
	var gh := Label.new()
	gh.name = "GfxHint"
	gh.text = GFX_HINT
	gh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gh.add_theme_font_size_override("font_size", fs)
	_left.add_child(gh)
	_build_update(fs)
	_sep(_left)
	_head(_left, "Steuerung", fs + 2)
	for i in KEYS.size():
		if i > 0:
			_sep(_left)
		_row(_left, KEYS[i]["keys"], KEYS[i]["text"], fs)
	_sep(_left)
	_head(_left, "Anzeigen", fs + 2)
	for i in SCREEN.size():
		if i > 0:
			_sep(_left)
		_row(_left, SCREEN[i]["name"], SCREEN[i]["text"], fs)
	# rechte Spalte: Meldungen (scrollt, damit nichts abgeschnitten wird)
	_scroll = ScrollContainer.new()
	_scroll.name = "MessagesScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(_scroll)
	_right = VBoxContainer.new()
	_right.name = "Messages"
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_right)
	_head(_right, "Meldungen und was sie bedeuten", fs + 2)
	var first := true
	for m: Dictionary in MESSAGES:
		if str(m["text"]) == "":
			continue
		if not first:
			_sep(_right)
		first = false
		_row(_right, str(m["match"]).strip_edges() if str(m["match"]).length() > 2 else "(%s)" % m["match"], m["text"], fs)

## T252: Update-Zeile (Zustand aus dem Updater-Knoten der Welt) mit Knoepfen.
var _upd_label: Label
var _upd_btn: Button
var _upd_dl: Button
var _upd_cancel: Button

func _updater() -> Updater:
	return get_tree().get_first_node_in_group("pw_updater") as Updater

func _build_update(fs: int) -> void:
	_upd_label = Label.new()
	_upd_label.name = "UpdateText"
	_upd_label.add_theme_font_size_override("font_size", fs)
	_upd_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left.add_child(_upd_label)
	var row := HBoxContainer.new()
	_left.add_child(row)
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
		_upd_cancel.visible = false
		return
	var t := "Build %d - %s" % [Updater.build(), u.message if u.message != "" else "noch nicht geprueft"]
	if u.state == "available" or u.state == "downloading" or u.state == "ready":
		t += "\n" + str(u.info.get("notes", ""))
	if u.state == "downloading":
		t += "\n%d %%" % int(u.progress * 100.0)
	_upd_label.text = t
	_upd_dl.visible = u.state == "available"
	_upd_cancel.visible = u.state == "downloading"
	_upd_btn.disabled = u.state == "checking" or u.state == "downloading"

## T176: duenne Trennlinie ueber die volle Spaltenbreite, SEP_GAP hoch (Luft ober- und unterhalb).
func _sep(parent: Control) -> void:
	var s := HSeparator.new()
	s.name = "Sep"
	var line := StyleBoxLine.new()
	line.color = SEP_COLOR
	line.thickness = 1
	s.add_theme_stylebox_override("separator", line)
	s.add_theme_constant_override("separation", SEP_GAP)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)

func _head(parent: Control, t: String, size: int) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)

func _row(parent: Control, a: String, b: String, size: int) -> void:
	var l := Label.new()
	l.text = "%s  -  %s" % [a, b]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)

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
		_gfx_check.set_pressed_no_signal(PlayerSettings.get_bool("gfx_low"))
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	else:
		Modals.close(&"cheat_sheet")
	if ui != null:
		ui._set_blocked(open)
		ui._set_mouse(not open)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

## F1 und Esc. Vor GameUi und GUI-Fokus (wie die anderen Modale).
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.physical_keycode
	if k == KEY_F1:
		toggle()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and is_open and Modals.top() == &"cheat_sheet":
		set_open(false)
		get_viewport().set_input_as_handled()
	elif k == KEY_B and is_open:
		if ui != null:
			ui.flash("Spickzettel offen - F1 oder Esc schliesst ihn, dann kannst du bauen")
		get_viewport().set_input_as_handled()

## Fuer Tests: wie viele Zeilen und wo die rechte Spalte endet.
func right_edge_x() -> float:
	var r := _scroll.get_global_rect() if _scroll != null else Rect2()
	return r.end.x
