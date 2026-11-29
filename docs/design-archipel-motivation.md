# Motivation je Archipel (Entwurf, 27.11.2026)

Dennis: Die bisher geplanten Pläne auf die **ersten zwei Inseln** verteilen. Für die
weiteren Inseln braucht es **andere Motivationen**, damit das Spiel spannend bleibt.

## Grundsatz

Ein Plan ist eine **Einmal-Belohnung**: Hat man ihn, ist die Insel für diesen Zweig
erledigt. Deshalb tragen nur die ersten Inseln Pläne — ab der dritten Insel braucht es
Ziele, die **wiederholbar** sind oder **an den Ort gebunden**.

## Verteilung der Pläne (Vorschlag)

| Segment | Insel | Pläne / Fundstücke |
|---|---|---|
| (0,0) | Heimat | Verwitterter Plan (Stufe 2), Alte Werkzeugkiste (Stufe 3), Bernsteinherz (viertes Herz) |
| (1,0) | Nachbarinsel | Zimmermannsplan (Werkstatt-Ruine), Verwitterte Karte (Aussichtsturm) |
| später | — | Steinmetz, Brunnenbauer (T190) wandern auf die Insel, die als **dritte** erschlossen wird |

Regel: **jeder Plan genau einmal pro Welt**, Stelle deterministisch aus dem Segment-Seed,
„gefunden" je Spieler (T189). Wer einen Plan schon hat, verliert ihn durch eine
Neuverteilung nicht — er bleibt in seinem Spielerstand.

## Motivationsarten für die weiteren Inseln

1. **Ortsgebundene Schätze** — Ressourcen, die es nur dort gibt (Eiskristall, Bernstein,
   seltene Hölzer). Sie liegen in der Insel, nicht im Spieler: Wer mehr will, muss
   wiederkommen.
2. **Bewohner mit Aufgabe** — ein einzelner NSC je Insel (Einsiedler, Leuchtturmwärter),
   der etwas will: drei Wolfsfelle, zehn Fische, einen Weg. Belohnung: Wissen, Rezept,
   Kartenaufdeckung des Nachbarn.
3. **Bauwerke als Ziel** — pro Insel ein Bauwerk, das nur mit dem Material der Insel
   fertig wird (Leuchtturm, Aussichtsturm, Bootssteg). Effekt: die Insel wird dauerhaft
   hell / sichtbar / schnell erreichbar.
4. **Rätsel im Gelände** — Steinkreise, Zeichen an Klippen, ein Weg aus drei Teilen
   (wie die drei Trophäen für den Heimstein): Wer ihn geht, bekommt etwas Einmaliges,
   aber die Insel bleibt danach „leer" — deshalb sparsam einsetzen.
5. **Gefahr mit Beute** — eine stärkere Kreatur, die nur dort lebt, mit einem Material,
   das nur sie fallen lässt (für Werkzeuge, nicht für den Tech-Tree).

## Reihenfolge, wenn wir es bauen

1. Verteilung der Pläne (T198) — billig, macht die zweite Insel sofort interessant.
2. Ortsgebundene Schätze (1) — nutzt vorhandene Ernte- und Biomlogik.
3. Bewohner mit Aufgabe (2) — braucht Dialoge; größerer Schritt, gute Geschichte.
4. Bauwerke als Ziel (3) — braucht die neuen Pläne aus T190.
5. Rätsel (4) und Gefahr (5) — zuletzt, weil sie am meisten Balancierung brauchen.

## Was ich nicht empfehle

- **Pläne als Füllmaterial** für jede Insel: Dann wird die Welt zur Checkliste, und der
  Moment „ich habe etwas gefunden, das ich noch nicht kannte" ist verbraucht.
- **Zeitdruck** („Insel versinkt in 10 Minuten"): passt nicht zum ruhigen Erkunden, das
  Dennis gerade Spaß macht.


## Freigaben Dennis (27.11.2026)

Alle fünf Arten sind **freigegeben** (1–5). Zusätzlich:

- **Segelboot muss auf der Heimatinsel baubar sein** — und die Verwitterte Karte
  (Ruderboot) bleibt deshalb zu Hause (siehe T198, Sackgassen-Korrektur).
- **Klima-Themen** für tropisch / nordisch / gemäßigt: eigene Überlegung nötig (siehe
  unten).
- **Lokale Quests je Insel**, modifizierbar, mit Belohnungen: **neuer Plan**, eine
  **Waffe** (Schwert o. ä.) oder ein **weiteres Herz**.

### Klima-Themen (Vorschlag zum Weiterdenken)

| | nordisch | gemäßigt | tropisch |
|---|---|---|---|
| Bäume | Fichte, Birke, wenig Laub | Eiche, Buche, Mischwald | Palme, Liane, Farne, Mangrove |
| Boden | Fels, Moos, Schnee länger | Gras, Acker, Herbstlaub | Sand, roter Lehm, dichter Dschungel |
| Wasser | kalt, Eis im Winter länger | Seen, Flüsse | warme Lagunen, Riffe |
| Tiere | Reh, Wolf (häufiger), Hase | wie heute | Papagei, Echse, Affe |
| Gefahr | Kälte nachts | mild | Hitze mittags, Krankheit im Sumpf |
| Ertrag | Beeren, Harz, Fell | Flachs, Holz, Honig | Früchte, Gewürz, Bambus |

Technisch: alles **Parameter** aus dem Segment-Seed (Baumanteile, Farbton, Schneegrenze,
Temperaturkurve) — kein neues System, siehe T188b.

### Lokale Quests: Form

Ein Quest gehört zur **Insel**, nicht zum Spieler: Er wird beim Betreten angeboten, ist
beim zweiten Besuch erledigt (Zustand im Spielerstand), und die Belohnung ist einmalig.
Belohnungsarten in der Reihenfolge, in der ich sie bauen würde:
1. **Plan** (neue Baukategorie — wir können weitere erfinden)
2. **Waffe** (Schwert: 3 Schaden, Reichweite 2,2 m, langsamer als die Axt)
3. **Herz** (fünftes, sechstes … Herz — pro Insel höchstens eines, sonst wird es beliebig)


## Vorgemerkt: ein Drache als Gegner (Dennis, 29.11.2026 — ausdrücklich „später")

Nicht auf der Heimatinsel. Sondern auf einer der ferneren Inseln, als **Boss**:
- **extrem viele Lebenspunkte** (Größenordnung 20–30× Bergriese, also ~600–900)
- **weiter Feuerschaden**: Flammenstrahl oder Feuerschlag mit Flächenwirkung, Radius
  8–10 m, Vorwarnung ≥ 1,8 s (länger als beim Riesen, T153), Rüstung/Schild hilft nicht
  gegen Feuer
- **Flugphasen**: landet, hebt ab, greift aus der Luft an — nur in der Luft verwundbar
  wäre gemein, also: am Boden verwundbar, in der Luft nur mit dem Bogen
- **Lebensraum**: eine einzige Insel, dort sichtbar an Rauch/Glut über dem Gipfel
  (dieselbe Idee wie die Rauchfahne der Werkstatt)
- **Beute**: ein Material, das nur er gibt (Drachenschuppe) — für etwas Großes: ein
  Schild mit Feuerwiderstand oder ein zweiter Flugdrache, der schneller ist

Offene Fragen, bevor es gebaut wird: Wie kommt man hin (Segelboot/Heimstein), wie kämpft
man ihn mit Bogen und Schild (Balance gegen T149/T152), und ob er im Koop gemeinsam
bekämpft wird (Hub je Segment steht seit T188a).


## Vorgemerkt: Ideen nach dem Stabilitätsblock (Dennis, 29.11.2026)

Reihenfolge ist mein Vorschlag, nicht seine Vorgabe. Nichts davon wird gebaut, bevor der
Stand stabil ist.

### A. Kräuter und Rezepte (mein Favorit, weil es das bestehende System erweitert)
Eintopf gibt es (T191: ein Viertel je 5 s, 1 Herz über 20 s). Darauf aufbauen:
| Kraut | Wirkung | Dauer | Fundort |
|---|---|---|---|
| Rosmarin | ein **zusätzliches Herz** (über das Maximum) | 8 min | trocken, felsig, Südhänge |
| Salbei | **Kälteresistenz** (halber Kälteschaden) | 6 min | Höhenlagen, Nordhänge |
| Thymian | **schnellere Regeneration** im Sitzen | 10 min | Wiesen, gemäßigt |
| Beifuß | **weniger Durst**/schnelleres Füllen am Wasser | 10 min | Ufer, feucht |
- Rezepte in der Werkstatt: 1 Fleisch + 2 Kräuter + 1 Wasser = ein Eintopf; **nur eine
  Wirkung gleichzeitig**, die neue ersetzt die alte (Meldung „Der Rosmarin-Eintopf wirkt
  noch" wie bei T191).
- Kräuter wachsen **je Biom** (T174-Segmente wissen das Biom schon) und **nachwachsen**
  nach 2 Tagen; im Winter nur Salbei (passt zur Jahreszeit).
- Warum zuerst: kein neues System, sondern Rezepte + Fundstücke + ein Effekt-Zähler.

### B. Kälte in der Höhe (Vorsicht: nicht als zweiter Schaden neben Winter)
Dennis' Idee: über 150 m wie Wasser, nur langsamer. Mein Einwand: **Winter und Höhe sind
dieselbe Ursache** (Temperatur). Zwei getrennte Schadensquellen würden sich addieren und
den Gipfel im Winter unspielbar machen. Besser **ein Temperaturwert**:
`Temperatur = Grundwert(Biom, Jahreszeit, Tageszeit) − 1 °C je 100 m − Nässe − Nacht`,
und Schaden erst ab einer Schwelle (z. B. unter 0 °C: 1 Herz je 25 s, mit Salbei halbiert).
Damit sind Höhe, Winter, Regen und Nacht **ein** System statt vier Sonderfälle.

### C. Mehr und stärkere Gegner mit Varianten, flüssigere Bewegung
- Varianten je Archipel (Nord/Tropen/gemäßigt): Farbe, Größe ±15 %, Tempo ±10 %,
  Ausweichchance, ein zusätzlicher Angriff. Der Drache als Boss ist schon vorgemerkt.
- „Flüssigere Bewegung": die Kreaturen laufen heute auf direktem Weg (`creature_sim.py`);
  besser wären **Bogen um Hindernisse** (Steering: Abstoßung von Felsen/Bäumen, Ausweichen
  vor dem Spieler in Gruppen), Rudelverhalten und kurze Pausen statt Dauerjagd.
- Risiko: das ist Simulatorarbeit im Hub (Python, je Segment autoritativ) und braucht eine
  eigene Messung (Tempo, Ausweichrate, Bildzahl) — nicht „fühlt sich besser an".

### D. Weitere Ideen, nur notiert
Mehr Waffenarten (Speer, Wurfbeil) · Fallen · Wetter, das den Flug beeinflusst (Aufwind an
Felskanten) · handelbare Karte mit Notizen · Haustiere außer Ponys.


### Nachtrag Dennis (29.11.2026): Kräuter aus Blumen, nach Jahreszeit

- **Blumen werden zu Kräutern erweitert:** dieselben Wiesenflächen tragen je Jahreszeit
  andere Pflanzen — **Sommer**: Rosmarin, Thymian; **Herbst**: Salbei, Beifuß; **Frühjahr**:
  nur Blumen (kein Nutzen, aber Farbtupfer); **Winter**: nichts außer Salbei in Höhenlagen.
- Ernten wie Blumen (E), ein Kraut je Pflanze, Nachwachsen nach 2 Tagen; Vorkommen je Biom
  und Höhe (T174 kennt Biom und Höhenfeld schon).
- Damit hat die Jahreszeit neben Optik und Eis (T175) eine **spielbare** Wirkung.

### Nachtrag: stärkere Gegner, teils nur gemeinsam

- Neue Gegnerstufen über Wolf/Steinläufer/Wächter hinaus, mit eigenen Angriffen
  (Flächenschlag, Fernangriff, Ruf-Verstärkung).
- **Einwand:** „nur mit mehreren besiegbar" sperrt Einzelspieler aus. Besser **skalierend**:
  allein möglich, aber hart und materialintensiv (Pfeile, Eintöpfe, Schild); in der Gruppe
  deutlich leichter. Der Unterschied soll in der **Zahl der gleichzeitigen Angreifer** und
  den Lebenspunkten liegen, nicht in einer Tür, die ohne Party zu bleibt.
