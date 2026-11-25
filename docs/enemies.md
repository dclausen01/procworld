# Gegner-Katalog (Stand 25.11.2026, nach T166)

Grundregel von Dennis: **Je stärker, desto weiter vom Startpunkt entfernt.** Die Welt zeigt die Schwierigkeit damit selbst, ohne Stufenanzeige.
Der erste Entwurf vom 21.11. hatte feste Meterzonen (700–1100 m Wächter, 1100–1800 m Wolf, über 1800 m Riese). So ist es **nicht** gebaut.
Was gilt, steht unten. Die Werte sind aus `scripts/creatures.gd` und `procworld-server/creature_sim.py` übernommen; beide rechnen mit denselben Zahlen.

## Wo die Gegner stehen

| Gegner | Lage | Regel im Code |
|---|---|---|
| Reh, Hase | überall in ihrem Lebensraum | 3–90 m über dem Wasser, keine Entfernungsregel; Atmosphäre, kein Kampf |
| Nachtkreatur | an jeder Ruine außer der Tutorial-Ruine | 5 m neben der Ruine; Revier 18 m |
| Steinläufer | Felshänge (Neigung 22–38°), bevorzugt **400–700 m** vom Start | Gibt es dort zu wenig Hänge: irgendwo ab 100 m. Je 90 m Abstand, nicht in 40 m um Ruinen. **Grenze:** gesucht wird nur im Feld ±560 m um den Weltmittelpunkt |
| Ruinenwächter | **an jeder Ruine mit Fundstück**, nicht an der Tutorial-Ruine und nicht am Plateau | Entscheid T151: Der Wächter hängt am Fundstück, nicht an der Entfernung. Zwei je Ruine, 2,5 m links und rechts vom Sockel |
| Schattenwolf | **Wolfsring**, siehe unten | 4 Wölfe, je mindestens 80 m auseinander, 40 m weg von Ruinen |
| Bergriese | **Riesenring** (außen), siehe unten | 2 Riesen, die höchsten Stellen zuerst, je mindestens 150 m auseinander |

### Die beiden äußeren Ringe (T153, `Creatures.beast_bands`)
Das trockene Land wird nach seiner Entfernung zum Start sortiert. Wie weiter gerechnet wird, hängt davon ab, wie weit das **fernste Land** vom Start liegt.

- **Unter 1 900 m** (Entscheid „Anteil der Welt“): Die Ringe skalieren mit der Welt.
  - Wolfsring: 67. bis 90. Perzentil des Landes.
  - Riesenring: die fernsten 10 %.
  - Beispiel kleine Welt, Seed 1337: fernstes Land 765 m, Wolfsring 500–596 m, Riesen bei 608 und 634 m.
- **Ab 1 900 m:** Es gelten die Meter aus dem ersten Entwurf: Wolf **1 100–1 800 m**, Riese **über 1 800 m**.
  - Das betrifft große Welten. Die vorausgewählte 10-km-Welt fällt sehr wahrscheinlich darunter; nachgemessen ist das nicht.

> Die festen Meterzonen gibt es damit nur für die Wächter **nicht** (die stehen an den Ruinen). Für Wolf und Riese gibt es sie in großen Welten weiterhin, als Rückfall der Ringrechnung. Soll auch dort ausschließlich der Anteil der Welt gelten, ist das eine Zeile im Code (`BAND_METERS_FROM`) — bitte entscheiden.

Das **Bernsteinherz** (T159) liegt auf einem Felsplateau im Riesenring, ohne Wächter.

## Werte je Typ (Variante B)

Schaden in **Vierteln** (ein Herz = 4 Viertel, der Spieler hat 12, mit Bernsteinherz 16).
Leben in Punkten. Die Axt macht 2, ein Pfeil voll gespannt 3, halb gespannt 1,5.

| Gegner | Leben | Tempo | Angriff | Schaden | Besonderheit |
|---|---|---|---|---|---|
| Nachtkreatur | 6 | Tag 0,7 / Nacht 1,8, Jagd 1,4 / 3,4 m/s | Ausholen 0,5 s, Treffer im Abstand ≤ 2,2 m | 4 | Sieht nachts 22 m weit, am Tag 5 m. Meidet Licht und greift niemanden im Licht an |
| Steinläufer | 10 | Jagd Tag 1,5 / Nacht 3,0 m/s | Ducken 0,4 s, dann Sprung bis 3,5 m in 0,5 s; Treffer bei der Landung im Umkreis 1,6 m | 8 | 1,2 s Erholung nach der Landung. Weicht Hieben zu 40 % aus. Auf flachem Boden (< 8°) verliert er den Spieler nach 8 s |
| Ruinenwächter | 14 | 1,2 m/s | Ausholen 0,9 s, Kegel 3 m (±45°) | 8 | Reglos, bis das Fundstück genommen ist; danach Aggro im 40-m-Umkreis. Nach 20 s außerhalb kehrt er zurück. Takt 2,5 s je Wächter, zwei Wächter mindestens 1,2 s versetzt. Kein Rückstoß, meidet kein Licht |
| Schattenwolf | 8 | 5,0 m/s (Jagd), 1,6 m/s (Streifen) | Ausholen 0,35 s, Biss-Kegel 2,2 m (±45°), alle 1,5 s | 8 | Nur nachts. Am Tag verborgen und nicht zu treffen. Verliert die Spur 3 s, nachdem der Spieler in tiefes Wasser (≥ 1,5 m) geht |
| Bergriese | 40 | 0,8 m/s | Vorwarnung 1,5 s, dann Flächenschlag Radius 6 m auf alle | 12 | Wittert auf 25 m. Geht durch Wasser, meidet nichts, kein Rückstoß. Das Schild hilft nicht. Wirft Felsen (T161) |

**Schild (T149):** Es blockt nur einen Kegel von ±15° vor dem Blick und hilft gegen alles außer den Flächenschlag des Riesen und dessen Felswurf. Mit Schild geht man 2,0 m/s.

**Nach einem Treffer:** 1 s Schonzeit. Ohne weitere Treffer wächst nach 15 s alle 5 s ein Viertel nach (T158).

## Farbvarianten (T154)

| Variante | Farbe | Leben | Schaden |
|---|---|---|---|
| A | blass, grünlich | ×0,7 | ×0,7 |
| B | normal | ×1,0 | ×1,0 |
| C | dunkel, rot | ×1,4 | ×1,3 |
| D | fast schwarz, glühende Augen | ×2,0 | ×1,6 |

Schaden = Grundschaden × 4 × Faktor, auf Viertel gerundet, mindestens 1.

| Typ | Viertel A / B / C / D |
|---|---|
| Nachtkreatur | 3 / 4 / 5 / 6 |
| Steinläufer, Wächter, Wolf | 6 / 8 / 10 / 13 |
| Bergriese | 8 / 12 / 16 / 19 |

**Verteilung nach Entfernung des Platzes zum Start** (Gewichte A / B / C / D):

| Zone | A / B / C / D |
|---|---|
| unter 400 m | 45 / 55 / 0 / 0 |
| dazwischen | 20 / 45 / 35 / 0 |
| ab dem Riesenring | 10 / 35 / 35 / 20 |

## Antworten auf den Bogen (T161)

### Ausweichen
Ein Gegner weicht einem Pfeil mit einem **Seitschritt von 0,8 m** quer zur Schussrichtung aus. Der Pfeil fliegt weiter und kann denselben Gegner nicht noch einmal treffen; es gibt also höchstens ein Ausweichen je Pfeil.

| Gegner | Ausweichen |
|---|---|
| Nachtkreatur | 25 % |
| Steinläufer | 33 % |
| Ruinenwächter | 25 % |
| Schattenwolf | 45 % |
| Bergriese | 0 % (er wirft) |

- **Nur wer den Schützen sieht:** Der Gegner ist wach, nicht verborgen und nicht benommen; ein Steinläufer ist nicht in der Erholung. Der Schütze steht in Sichtweite (Nachtsicht der Art, Wächter 40 m), oder der Gegner verfolgt schon.
- Im Schlaf (Wächter vor dem Nehmen) und in der Erholung ist der Treffer sicher.
- **Wie die Quote zustande kommt:** Jeder Gegner hat einen gemischten Beutel aus 100 Losen mit genau der Quote. Über je 100 Pfeile stimmt sie damit genau; es gibt keine langen Pech- oder Glückssträhnen. Gemessen über je 200 Pfeile: 25,0 / 33,0 / 25,0 / 45,0 / 0 %.
- Das Ausweichen des Steinläufers vor **Hieben** (40 %, T150) bleibt ein freier Wurf.
- **Im Koop** entscheidet der Hub über das Ausweichen. Beide Clients sehen denselben Schritt (Abweichung 0,000 m).

### Felswurf des Bergriesen
- **Auslöser:** Er wird aus **mehr als 12 m bis 30 m** getroffen. Unter 12 m kämpft er im Nahkampf wie bisher. Zwischen 30 m und der Bogenreichweite (~40 m) wirft er nicht, er kommt näher.
- **Ablauf:** Am Ort des Schützen zur Zeit des Treffers erscheint ein Ring mit 2,5 m Radius. Der Fels liegt zuerst über dem Kopf des Riesen und fliegt die letzten 0,9 s × Abstand / 30 m. Er schlägt **1,2 s** nach dem Treffer ein.
- **Schaden:** 8 Viertel (2 Herzen × Variante) für alle näher als 2,5 m; das Schild hilft nicht. Wer zur Seite geht, nimmt nichts.
- **Takt:** höchstens ein Wurf je **4 s**. Ein weiterer Treffer unterbricht den Wurf nicht.
- **Im Koop:** Der Hub schickt das Ziel im Zustandsstrom, den Schaden als `cdamage` mit `rock`.

## Anzeige

### Warnringe (T153, zurückgenommen in T162)
Der Flächenschlag des Riesen (6 m) und der Felswurf (2,5 m) zeigen dieselbe Form:
- eine **0,30 m breite Linie** auf dem Radius, keine gefüllte Fläche;
- die Punkte liegen auf Bodenhöhe plus 6 cm und folgen dem Gelände, ohne über Kanten zu schweben;
- Tiefentest an: hinter einer Kuppe ist der Ring verdeckt;
- Deckkraft stetig von **0,22 auf 0,35** über die Vorwarnung, ohne Pulsieren.

Gegenüber vorher: 88 % weniger rote Pixel, Spitzenhelligkeit in Rot +0,73 → +0,44.

### Ausholen (T163)
Alle Typen erreichen den vollen Ausschlag nach **70 %** der Ausholzeit und halten ihn bis zum Schlag. Die Zeiten sind unverändert (siehe Tabelle oben, gemessene Abweichung 0,000 s).

| Gegner | Ausholpose |
|---|---|
| Nachtkreatur, Wächter | Neigung 0,75 rad zurück, 8 % Streckung |
| Steinläufer | tief geduckt (0,55), 0,3 rad zurück |
| Wolf | tief geduckt (0,62), Kopf hoch, 0,15 m zurück |
| Riese | Neigung 0,45, Streckung 0,20 |

### Tod (T165)
- Der Gegner zerfällt in **24 Würfel** (0,08–0,16 m) in der Körperfarbe seiner Variante.
- Sie driften 0,8 s nach außen und oben, schrumpfen und blenden aus. Darunter liegt ein dunkler Bodenschatten, der ab dem Tod in 1,5 s verblasst. Danach bleibt nichts liegen.
- Der Gegner ist ab dem Treffer tot; der Effekt ist reine Anzeige.
- Im Koop läuft der Effekt aus der bestehenden Todesmeldung, ohne neue Nachricht.

## Beute (T166)

Die Beute ist fest je Art, ohne Zufall je Client. Sie erscheint nach dem Auflösen (0,8 s) an der Todesstelle, 0,2 m über dem Boden. **E** nimmt sie (2 m Reichweite).
Höchstens **20** liegen je Welt, dann verschwindet die älteste. Liegende Beute wird nicht gespeichert, aufgenommene steht im Gepäck und im Spielstand.

| Gegner | Beute | Wofür |
|---|---|---|
| Nachtkreatur | Schattenzahn | Räucherwerk |
| Schattenwolf | Wolfsfell | Fellteppich |
| Steinläufer | 2 Steinsplitter | Steinsäule |
| Ruinenwächter | Alte Münze | Münzenhaufen (3 Münzen) |
| Bergriese | Felsenherz | Trophäe Felsenherz (an der Wand) |

- **Freiwillig:** Kein bestehendes Rezept, kein Fundstück und kein Fortschritt hängt daran.
- **Wildtiere** lassen nichts fallen.
- **Koop:** Die Kennung kommt mit der Todesmeldung (`chit.loot`). Der Hub führt das Beutebuch. Nur einer bekommt die Beute (`loot_take`), ein zweiter Versuch meldet „Schon genommen“, aus der Ferne heißt es „zu weit weg“.

**Baumodus, Gruppe „Trophäen“** (immer frei, beim ersten Öffnen eingeklappt):
- Fellteppich (1 Wolfsfell)
- Steinsäule (2 Steinsplitter)
- Münzenhaufen (3 Alte Münzen; steht auch auf Tischen)
- Trophäe Felsenherz (1 Felsenherz, an der Wand)
- **Räucherwerk** (1 Schattenzahn + 1 Holz)

**Räucherwerk:**
- Wirkung: Es hält **Nachtkreaturen** (nur diese) ab dem Setzen **60 s** lang in **12 m** fern. Sie weichen aus wie vor Licht und greifen dort niemanden an.
- Gemessen: 59 s ohne Schlag, der nächste Schlag nach 63,4 s.
- Einmal verwendbar: Danach steht es nur noch als Deko.

## Nicht geplant
Fliegende Gegner, Wellen in der Nacht, Fernangriffe außer dem Felswurf des Riesen.
Beute gibt es seit T166, aber bewusst ohne Einfluss auf den Fortschritt: Erkundung bleibt der Kern, Kampf ist freiwillig.

## Bogen und Schild (umgesetzt in T149, T152, T164)
**Schild:**
- Rechte Maustaste, Kegel ±15°.
- Rezept 3 Holz + 1 Faser.

**Bogen:**
- Rezept 4 Holz + 2 Faser, Werkbank.
- Linke Maustaste halten spannt, 1,2 s bis voll gespannt.
- Pfeil 35 m/s mit Fall; bei 15° etwa 40 m weit.
- Pfeile: 2 Holz + 1 Faser ergibt 4. Jeder zweite Pfeil bleibt liegen, höchstens 12 gleichzeitig.
- **Koop:** Der Schütze entscheidet über den Treffer (`arrow_hit`), der Hub führt die Leben. Das ist für Freunde gedacht, nicht für ein offenes Netz.

**Modell (T164):** Der Bogenrücken zeigt zum Ziel, die Sehne spannt gerade zwischen den Nocken. Gespannt bildet sie ein V, dessen Mitte 0,22 m zum Schützen wandert.

Die Sorge aus dem Entwurf („ein Bogen macht jeden Nahkämpfer nutzlos“) beantwortet T161: Gegner weichen aus, und der Riese wirft zurück.
