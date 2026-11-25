# Stand 25.11.2026 (Abend)

**Client-Repo** `procworld` bis zum **T166-Nachtrag** (Commit `e3323e1`; das ist der Stand des Builds für Dennis). **Server-Repo** `procworld-server` bis `1f524b5`.
Alles ist nur lokal committet, nichts gepusht. Diese Datei ist reine Doku: Seit `e3323e1` wurde am Code nichts geändert.
Die ausführlichen Notizen je Ticket stehen in `docs/TICKETS.md`. Hier steht das Wichtigste: je Ticket die Messwerte, dazu die Grenzen.

## Überblick

| Block | Tickets | Kern |
|---|---|---|
| Bauen und Haus | T141–T144 | Module verschieben; Treppenhaus über vier Geschosse begehbar; Bauen auf nicht tragender Decke abgelehnt |
| Bedienung | T145–T148 | Hub als Standard im Startmenü; Weltregie nur mit Zustimmung aller; Zeitraffer (Tag 60 min); Ponys größer als Rehe |
| Kampf | T149–T154 | Schild; Steinläufer; Ruinenwächter; Bogen mit Koop-Sync; Schattenwolf und Bergriese; vier Farbvarianten |
| Bedienung II | T155–T157 | Dialoge bekommen ihre Tasten; Fund-Hinweis in der Bildmitte; Spickzettel (F1) |
| Gesundheit | T158–T160 | Herzen in Vierteln; Bernsteinherz (viertes Herz); kaltes Wasser im Winter |
| Gegner antworten | T161–T166 | Ausweichen und Felswurf; Bogensehne; leiserer Ring; deutlicheres Ausholen; Auflösen beim Tod; Beute und Trophäen; Baumodus-Layout |

## Je Ticket: Messwerte

### T141 — Module verschieben
Im Baumodus nimmt **F** ein Modul auf, **R** dreht es, ein Klick setzt es ab, **Esc** stellt es zurück. Im Hub ist das eine einzige Operation `move` mit derselben uid; auch das Offline-Journal kennt sie.
- Gemessen (`move_check`): Wand um 4 m verschoben, Material vorher und nachher gleich (Holz 57 → 57).
- Eine Kiste mit 3 Holz behält ihren Inhalt (Lagerbonus 40 → 40), der Bienenkorb sein Wachs.
- Abgelehnt werden: eine Deckenstütze, ein fremdes Modul, ein belegter Platz. Esc lässt das Modul am alten Platz.
- Hub-Test `t141_test.py`: 17 Prüfungen. Render 96: grüner Geist, 1 164 Pixel.

### T142–T144 — Haus mit vier Geschossen (Befunde aus T128)
- **T143:** Stufen sind 0,25-m-Platten, das Treppenloch endet bei z 1,55, und der Spieler wird höchstens 0,6 m auf einmal aus einer Wand geschoben (`MAX_PUSH`). Zu Fuß kommt man oben auf Y 137,75 / 141,00 / 144,25 an (Soll ±0).
- **T142:** Zielt man ins Treppenloch, setzt der Bau die Treppe auf die Ebene des Zielpunkts: Treppe 2 und 3 landen auf 137,75 / 141,00. Die Gegenprobe auf Erdgeschosshöhe bleibt bei 134,50.
- **T144:** Bauen auf einer nicht tragenden Platte wird abgelehnt mit „Darunter fehlt die Stuetze (Decke ohne Waende)“.

### T145 — Hub ist der Standard
- Im Startmenü ist „Mit anderen spielen (Hub)“ vorausgewählt; die Adresse ist mit `tls://…` vorbelegt.
- „Passwort merken“ ist optional. Das Passwort steht dann im Klartext im Spielordner, und die Oberfläche sagt das.
- Stufe 1 ist nur noch unter „Erweitert“ zu erreichen.
- `hub_menu_check`: 10 Prüfungen, Render 97. Zahlen gibt es hier keine, es sind Zustandsprüfungen.

### T146 — Weltregie mit Zustimmung aller
Ein Antrag braucht die Zustimmung aller Spieler; es gilt eine Frist von 30 s, die Dialoge beantwortet man mit J/N. `world_vote_check` hat 20 Prüfungen, der Hub-Test `t146_test` 11.
- Allein: 20:00 Uhr wird sofort gesetzt.
- Gegenstimme: abgelehnt, die Zeit bleibt (Drift 0,007 h/s).
- Niemand antwortet: Ablauf nach 3,3 s im Test (Frist dort 2 s).
- Doppelantrag: „Es laeuft schon eine Abstimmung“.
- Grenze: Ein erzwungenes Wetter speichert der Hub nicht.

### T147 — Zeitraffer
- Ein Tag dauert 3 600,0 s, ein Jahr 43 200,0 s, eine Jahreszeit 3 Spieltage.
- Wachs: die erste Einheit nach 600 s, die Kappe nach 3 000 s. Honig nach 1 200 s.
- Ein Wetterabschnitt dauert 15 min.
- Alte Spielstände: Die Jahreszeit kann springen (Jahrestag = Tag mod 12).

### T148 — Ponys größer als Rehe
- Pony: Schulter 1,05 m, Kopf 1,52 m. Reh: Schulter 0,72 m, Kopf 1,15 m.
- Pixelprobe aus 10 m: Pony 228 px, Reh 165 px, also 1,38-mal so hoch.
- Ein Axthieb auf die Mitte trifft, auf Kniehöhe nicht.

### T149 — Schild
Halten mit der **rechten Maustaste**. Q bleibt der Werkzeugwechsel; das weicht vom Ticket ab.
- Es blockt einen Kegel von ±15° vor dem Blick. Mit Schild geht man 2,00 m/s statt 5,04, Rennen ist gesperrt.
- Gemessen: Ein Schlag aus 10° wird geblockt, aus 20° nicht, von hinten trifft er.
- Hub mit zwei Clients: Anna blockt und nimmt 0 Schaden, Ben im selben Kegel nimmt 5.
- `shield_check`: 39 Prüfungen (Godot 19 + Hub 20).

### T150 — Steinläufer
Er lebt an Felshängen 400–700 m vom Start. Leben 10, Tempo 1,5 m/s am Tag und 3,0 m/s in der Nacht.
- Sprung: 3,50 m in 0,52 s, bei der Landung 2 Schaden. Danach 1,2 s Erholung, in der jeder Hieb trifft (12 von 12).
- Außerhalb der Erholung weicht er einem Hieb mit 40 % aus.
- Auf flachem Boden verliert er den Spieler nach 8,02 s. Im Hub landet der Sprung bei beiden Clients am gleichen Punkt (Abweichung 0,000 m).
- `runner_check`: 36 Prüfungen.

### T151 — Ruinenwächter
Zwei Wächter stehen an jeder Ruine mit Fundstück, nicht an der Tutorial-Ruine (Entscheid Dennis).
- Bis das Fundstück genommen ist, bleiben sie reglos: 60 s plus Vorbeilaufen ergaben 0 Angriffe.
- Danach greifen sie im Umkreis von 40 m an: Kegel 3 m, Schaden 8 Viertel. Jeder Wächter schlägt alle 2,50 s (Hub 2,51 s), zwei Wächter mindestens 1,20 s versetzt.
- Ist man 20 s außer Reichweite, kehren sie zurück: gemessen 19,98 s, im Hub 20,12 s.
- `guard_check`: 38 Prüfungen.

### T152 — Bogen
Volle Spannung nach 1,200 s. Ein Satz Pfeile: 2 Holz + 1 Faser ergibt 4.
- Reichweite bei 15°: 39,7 m voll gespannt, 19,8 m ungespannt.
- Schaden: 3 voll gespannt, 1,5 halb gespannt.
- Von 200 Schüssen bleiben genau 100 Pfeile liegen, nie mehr als 12 gleichzeitig.
- Ein Reh überlebt einen Volltreffer und flieht.
- Koop: Bei Anna und Ben stimmen die Leben überein (3,0 / 3,0), der Flug startet bei Ben 0,005 m versetzt.
- `bow_check`: 42 Prüfungen.

### T153 — Schattenwolf und Bergriese
**Schattenwolf:** Leben 8, Tempo 5,00 m/s, Biss 2,2 m für 8 Viertel. Am Tag ist er unsichtbar und nicht zu treffen. Gerät man in tiefes Wasser (ab 1,5 m), verliert er die Spur nach 3,02 s (Hub 3,14 s).

**Bergriese:** Leben 40, Tempo 0,80 m/s, er wittert auf 25 m. Vor dem Schlag warnt er 1,50 s vor, dann trifft der Flächenschlag alle im Radius 6 m mit 12 Vierteln; das Schild hilft nicht. Er geht durch Wasser.

`beast_check`: 36 Prüfungen. Lage der Ringe: siehe `docs/enemies.md`.

### T154 — Farbvarianten
| Variante | Leben | Schaden |
|---|---|---|
| A | ×0,7 | ×0,7 |
| B | ×1,0 | ×1,0 |
| C | ×1,4 | ×1,3 |
| D | ×2,0 | ×1,6 |

- Verteilung über 77 Kreaturen in drei Welten: in den ersten 400 m 0 C und 0 D; D gibt es nur im äußersten Ring.
- Pixelprobe: A grünlich, C rot, D am dunkelsten mit glühenden Augen.
- `variant_check`: 20 Prüfungen.

### T155 — Dialoge bekommen ihre Tasten
Ziffern, Tab und Esc gehen an einen offenen Dialog, nicht an die Hotbar. Esc schließt nur den obersten Dialog. `modal_check`: 21 Prüfungen.

### T156 — Fund-Hinweis
- Großer Hinweis in der Bildmitte (48 px): 0,2 s Einblenden, 2,2 s Halten, 0,6 s Ausblenden.
- Bis zu 3 Hinweise warten in einer Schlange. Jeder Fund meldet sich einmal je Spielstand und nur beim Finder.
- Gemessen: nach 0,25 s 3 404 Pixel Unterschied, weg nach 3,02 s.
- Koop mit zwei getrennten Prozessen: A 0 → 809 helle Pixel, B 0.
- `finds_check`: 31 Prüfungen.

### T157 — Spickzettel (F1)
- Alle 29 Tasten und 74 festen Meldungen stehen in einer Datei; ein Selbsttest beweist, dass die Prüfung anschlägt.
- Zwei Haken: „Tasten-Hinweise im HUD“ und „Funde melden“.
- `cheat_sheet_check` ist grün. Zwei FAIL-Zeilen darin gehören zum gewollten Selbsttest.

### T158 — Herzen in Vierteln
- 12 Viertel. Eine Kreatur macht ihren Grundschaden × 4 × Variantenfaktor (gerundet).
- Viertel je Variante A/B/C/D:
  - Nachtkreatur 3/4/5/6
  - Steinläufer, Wächter und Wolf 6/8/10/13
  - Bergriese 8/12/16/19
- Ohne Treffer wächst nach 15 s alle 5 s ein Viertel nach.
- Gemessen: Ein Wächterschlag bringt 12 → 4, die Ohnmacht kommt genau einmal.
- `hearts_check`: 12 Prüfungen.

### T159 — Bernsteinherz
- Das fünfte Fundstück liegt auf einem Felsplateau im äußersten Ring, ohne Wächter. Bei Seed 1337 sind das 599 m vom Start, der Wolfsring endet bei 596 m.
- Wer es nimmt, hat 16 Viertel statt 12, auch nach Speichern und Laden.
- Koop: Anna hat vier Herzen, Ben drei.

### T160 — Kaltes Wasser
- Im Winter kostet Schwimmen ein Viertel alle 5 s, das erste nach 1 s. 30 s ergeben genau 6 Viertel.
- Im Sommer und an Land: 0.
- Das Band „Eiskaltes Wasser!“ erscheint einmal je Sitzung.
- `cold_check`: 9 Prüfungen.

### T161 — Gegner reagieren auf den Bogen
**Ausweichen**, gemessen über je 200 echte Pfeile:

| Gegner | Ausgewichen | Quote |
|---|---|---|
| Nachtkreatur | 50 | 25,0 % |
| Steinläufer | 66 | 33,0 % |
| Wächter | 50 | 25,0 % |
| Wolf | 90 | 45,0 % |
| Riese | 0 | 0 % |

- Im Schlaf und in der Erholung weicht niemand aus (0 von 50).
- Ausweichen ist ein Seitschritt von 0,8 m, der Pfeil fliegt weiter.

**Felswurf des Riesen:**
- Wird er aus mehr als 12 m getroffen, wirft er. Der Einschlag kommt nach 1,18 s (Hub 1,13 s) und kostet 8 Viertel.
- Gegenprobe: Wer 2,5 m zur Seite geht, nimmt 0.
- Höchstens ein Wurf je 4 s: Würfe bei 0,0 und 4,0 s.
- Koop: Beide Clients sehen denselben Sprung und denselben Einschlag (0,000 m).
- `dodge_check`: 42 Prüfungen.

### T164 — Bogensehne
Auch der Bogen selbst war verkehrt herum gebogen; das ist mit behoben.
- Ungespannt liegt die Sehne gerade (1,98 px Abweichung auf 527 px) und 106 px vom Holz entfernt.
- Gespannt wandert ihre Mitte 0,220 m zum Schützen, die Enden bleiben auf 0,4 px an den Nocken. Der Pfeil liegt 1 px an der Sehne.
- `bowstring_check`, Render 115.

### T162 — Ring des Riesen leiser
- Er ist eine 0,30 m breite Linie auf dem Gelände.
- Rote Pixel: 18 019 → 2 181 (−88 %). Spitzenhelligkeit in Rot: +0,73 → +0,44. Deckkraft: 0,58 → 0,35.
- 62 von 66 Bodenpunkten liegen auf dem Ring. Radius 6,00 m und Vorwarnung 1,50 s sind unverändert.
- Render 113 mit Vergleichsbild.

### T163 — Ausholen deutlicher
- Trefferzeitpunkte vorher/nachher unverändert:

  | Gegner | Zeit bis zum Treffer |
  |---|---|
  | Nachtkreatur | 0,517 s |
  | Steinläufer | 0,933 s |
  | Wächter | 0,900 s |
  | Wolf | 0,350 s |
  | Riese | 1,500 s |

  Abweichung jeweils 0,000 s.
- Silhouette auf halber Ausholzeit: +60 % bis +174 % mehr Pixel.
- Render 114.

### T165 — Auflösen beim Tod
- Pixel der Auflösung: 11 624 → 0 nach 0,9 s, fallend.
- Helligkeit der Würfel: Variante D 0,252, Variante A 0,692.
- Nach 2 s liegt nichts mehr da. Im Koop erscheint der Effekt bei beiden am selben Ort (0,000 m).
- `dissolve_check`: 13 Prüfungen, Render 116.

### T166 — Beute, Trophäen, Räucherwerk
- **Beute je Gegner:** Schattenzahn, Wolfsfell, 2 Steinsplitter, Alte Münze, Felsenherz.
- Sie erscheint nach 0,8 s 0,20 m über dem Boden. Höchstens 20 liegen.
- Koop: Bei gleichzeitigem Zugriff bekommt sie einer, der andere sieht „Schon genommen“. Aus 30 m Entfernung heißt es „zu weit weg“.
- **Räucherwerk:** 59 s lang 0 Schläge; der erste Schlag danach kam bei 63,4 s.
- Gegenprobe: 0 bestehende Rezepte geändert, genau 5 neu.
- `loot_check`: 39 Prüfungen, Render 117.

### T166-Nachtrag — Baumodus-Layout
- Klebende Gruppenköpfe über dem Scrollbereich; jede Gruppe ist ein- und ausklappbar.
- „Trophäen“ ist beim ersten Öffnen eingeklappt.
- Alle Karten erreichbar: 31/31 eingeklappt, 36/36 aufgeklappt.
- Bei 6 Scrollstellen trägt jede sichtbare Gruppe ihren Titel. Pixelprobe des Streifens: 1 279 Pixel.
- Der Zähler steht gegen `Funde.ALL.size()`: 1/5, Gegenprobe 2/5.
- `tree_check` grün mit 14 Prüfungen, Render 118.

## Grenzen

### Prüfungen, die rot sind (nicht durch diese Tickets, jeweils auf älterem Stand nachgemessen)
- **`ui_check`**, „T32 Hinweiszeile überdeckt weder Hotbar noch Panel“:
  - Bei offenem Panel beginnt die Tasten-Hinweiszeile oben rechts bei y 14, das Panel schon bei y 11.
  - Auf Stand `ff326ad` (vor T161) dieselben Maße.
- **`save_load_check`**, „Laden unter 10 s“:
  - Hier 20,5 s, auf `c55741e` 21,8 s, vor T161 21,2 s.
  - Grund: Software-Rendering auf dieser Maschine. Alle anderen Prüfungen darin sind grün.
- **Schon seit T147 bekannt:**
  - `wildlife_check`: nur die 1-ms-Grenze, gemessen 1,9 ms.
  - `weather_check`: T46.
  - `season_switch_check`.
  - `pony_hub_check`: Toleranz 0,53 gegen 0,5 m, schwankt zwischen den Läufen.

### Absichtlich so entschieden (bitte prüfen)
- **T151 Hieb auf schlafenden Wächter:** Er weckt beide.
- **T151 Licht:** Wächter meiden kein Licht.
- **T151 Koop:** Wenn einer das Fundstück nimmt, sind die Wächter für alle wach.
- **T153:** 40 Leben brauchen 20 Axthiebe; 14 sind es mit vollen Pfeilen. Die Axt bleibt bei 2.
- **T158, Ticketzeile Wächter:** Ein Wächtertreffer bringt 12 → 4 (die Ticketzeile ist inzwischen berichtigt).
- **T158, Wolf D:** 13 Viertel, weil auf den Schaden ×1,6 wirkt.
- **T160:** Wer kurz auftaucht, startet die 5-s-Frist neu. Theoretisch kann man sich so durchmogeln.
- **T161:** Die Ausweichquote kommt aus einem gemischten Beutel von 100 Losen je Gegner, nicht aus einem freien Wurf.
- **T161:** Zwischen 30 m und der Bogenreichweite (~40 m) wirft der Riese nicht, er kommt näher.
- **T165:** Der Bodenschatten beginnt mit dem Tod. Sonst wäre „2 s nach dem Tod nichts“ nicht erfüllbar.
- **T166:** Der Münzenhaufen kostet 3 Münzen.
- **T166:** Das Räucherwerk wirkt einmal 60 s und bleibt danach als Deko stehen. Es steht in der Gruppe „Trophäen“.
- **T166:** Das Felsenherz leuchtet nicht.
- **T166:** Liegende Beute wird nicht gespeichert, nur die aufgenommene.
- **T166-Nachtrag:** Der Klappzustand gilt für die Sitzung, nicht je Öffnen.

### Weitere Grenzen
- **Steinläufer:** Sie werden nur in einem Feld von ±560 m um den Weltmittelpunkt gesucht. In großen Welten liegen sie damit immer nahe der Mitte.
- **Pfeile im Koop:** Der Schütze entscheidet, ob er trifft. Das ist für Freunde gedacht, nicht für ein offenes Netz.
- **Räucherwerk und Laden:** Beim Laden eines Spielstands brennt ein Räucherwerk nicht neu. Im Hub gilt der Zeitpunkt des Setzens, auch nach einem Neustart des Hubs; das ist nicht eigens geprüft.

## Betrieb (wichtig für den Build)
- **Der Produktions-Hub muss den neuen Server-Stand bekommen (`1f524b5`)**, sonst passiert Folgendes:
  - Trophäen-Module und Räucherwerk lehnt er als „Unbekanntes Modul“ ab (neue `modules.json`).
  - Es gibt keine Beute (`chit.loot`, `loot_take`).
  - Kein Ausweichen und kein Felswurf im Koop.
  - Kein Räucherwerk im Hub.
- Neustart nur mit Dennis' OK. Vorher `tools/modules_check.sh` im Client laufen lassen.
- **Neue Umgebungsvariable** `PW_DODGE`: Sie skaliert die Ausweichchancen und ist nur für Prüfstände gedacht. Im Betrieb nicht setzen.
- Die Zweige `t150-wip` liegen in beiden Repos noch und sind überflüssig. Sie werden nur auf Zuruf gelöscht.

## Neue Prüfskripte
| Ticket | Skripte |
|---|---|
| T161 | `dodge_check.sh` (mit `dodge_hub_check.sh`) |
| T162 | `ring_check.sh` (vorher/nachher über eine eigene Arbeitskopie) |
| T163 | `windup_check.sh` (ebenso) |
| T164 | `bowstring_check.sh` |
| T165 | `dissolve_check.sh` (mit `dissolve_hub_check.sh`) |
| T166 | `loot_check.sh` (mit `loot_hub_check.sh` und `recipe_dump.gd`) |

Server: `tools/t161_test.py`, `tools/t166_test.py`.
