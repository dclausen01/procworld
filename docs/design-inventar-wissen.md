# Design — Inventar und Wissen (Vorschlag, 03.12.2026)

Dennis: „Ein richtiges Inventar, das erweiterbar ist und eine Chance, durch immer mehr Funde
und immer mehr Erkenntnisse in einen God Mode zu kommen (fliegen können, ggf. durch Wände
gehen usw.) — vielleicht hast Du dazu eine Idee für die mittlere bis ferne Zukunft?"

Das hier ist **Vorschlag, nicht Auftrag**. Es beschreibt drei Ausbaustufen, die auf dem
aufbauen, was schon da ist, und nennt zu jeder Stufe, was sie kostet und wo sie bricht.

## Was heute da ist

- `Inventory` zählt nur drei gesockelte Rohstoffe (`wood`, `stone`, `fiber`) plus freie
  Schlüssel (Wachs, Honig, Pilz, Harz, Fundstücke) — **kein Platz, kein Gewicht, keine Ordnung**.
- Fundstücke (`data/funde.gd`) und der Tech-Tree (`docs/tech-tree.md`) sind die einzige
  Progression: Stufe 0/1/2, Werkbank und Fundstücke schalten Rezepte frei.
- Rezepte kennen `unlock` (`start`, `werkbank`, `fundstueck`).

## Stufe A — Rucksack mit Fächern (mittelfristig, klein)

**Idee:** Das Inventar wird ein **Gitter** (6 × 4 Fächer) mit **Stapeln** (bis 20 je Fach,
Rohstoffe bis 99). Das getragene Boot, der Flugdrache, Werkzeuge und Fundstücke belegen je
**ein** Fach — damit wird „was habe ich dabei" zur Entscheidung, ohne zu bestrafen.
**Erweiterung:** zwei Rucksack-Stufen (Lederbeutel +2 Reihen aus Faser/Fell, Seesack +2 aus
Segeltuch und Harz), gebaut an der Werkbank.
**Warum:** Ein Gitter ist die Grundlage für alles Weitere — Kisten, Truhen im Koop, Handeln.

**Kosten:** mittel. Die Inventar-API steckt in vielen Aufrufen (`count`, `take`, `add`), sie
bekommt eine Fassade, damit der Rest des Codes unverändert bleibt.
**Risiko:** Koop — Inventar ist heute **lokal**; das bleibt so (Kisten wären der Hub-Teil,
später).

## Stufe B — Erkenntnisse statt nur Fundstücke (mittelfristig, mittel)

**Idee:** Jedes Fundstück und jedes **erste Mal** (erster Fisch, erster Riese besiegt, erster
Gipfel, erste Überfahrt, erstes Metall geschmolzen) schreibt einen Eintrag in ein
**Wissensbuch** (Panel, Taste J). Einträge sind keine Sammelobjekte, sondern **Fähigkeiten**:
jeder Eintrag erklärt etwas und schaltet etwas frei, meist klein (haltbarere Fackel, schnellere
Ernte), manchmal groß.
**Zählbar:** „Erkenntnisse 7 von 24" im Panel. Kein Punktesystem, keine Währung — nur Einträge.

**Kosten:** klein bis mittel, weil die Auslöser schon existieren (`pois.funde`, `quest`,
Ereignisse im Hub-Log).
**Risiko:** Manche „ersten Male" sind im Koop nicht je Spieler messbar (Kill durch Mitspieler) —
Regel: **wer zuletzt getroffen hat, bekommt den Eintrag**, sonst alle Anwesenden innerhalb 30 m.

## Stufe C — Der Weg zum God Mode (fern, bewusst gestaffelt)

**Idee:** God Mode ist **kein Schalter**, sondern das Ende einer Kette: Wer **18 von 24**
Erkenntnissen hat **und** alle drei Gipfelgeheimnisse, bekommt am Heimstein die Rolle
**„Wanderer"**. Drei Stufen, jede einzeln spürbar:

| Stufe | Erkenntnisse | Fähigkeit | Bewusst begrenzt |
|---|---|---|---|
| Wanderer I | 12 | **Doppelsprung** (zweiter Sprung 1,2 m) und **Sturz aus 30 m ohne Schaden** | gilt nicht über Wasser |
| Wanderer II | 18 | **Gleiten ohne Drachen** (Fall 1,5 m/s, 8 s), **durch Türen und Fenster blicken** | kein Durchgehen von Wänden |
| Wanderer III | 24 + 3 Gipfelgeheimnisse | **Fliegen** (6 m/s, 30 m über Grund) und **durch eigene Bauten gehen** | **nur allein**; im Koop abgeschaltet |

Warum gestaffelt: Jede Stufe ändert das Spielgefühl stark. Wer sofort fliegt, verliert Boot,
Drachen und jede Überfahrt — die halbe Welt wird sinnlos. Die Kette hält die Motivation
(„noch zwei Erkenntnisse") und schützt das Gleichgewicht.

**Koop-Regel (wichtig):** „durch Wände gehen" und „fliegen" würden Mitspieler in Physik und
Kollision durcheinanderbringen. Deshalb: Stufen I und II gelten überall, **Stufe III nur in
einer Welt ohne Mitspieler** (Hub meldet „Weltregel: Wanderer III aus"). Das ist kein Verbot,
sondern die Bedingung dafür, dass Koop weiter sauber läuft.

**Kosten:** Stufe I/II klein (nur Bewegungswerte und Sicht), Stufe III mittel (Kollision
aushebeln, Hub-Weiche, Prüfstand).
**Risiko:** Cheat-Gefühl. Gegenmittel: Die Fähigkeiten sind **sichtbar verdient** (Panel zeigt
die fehlenden Einträge mit Namen und Fundort-Andeutung) und im Koop klar gekennzeichnet.

## Reihenfolge, wenn es weitergeht

1. **Stufe A** (Rucksack) — Voraussetzung für Kisten, Handel, Boot-Transport.
2. **Stufe B** (Wissensbuch) — billig, viel Wirkung, macht Fundstücke wertvoller.
3. **Stufe C** erst, wenn A und B stehen und die Welt genug zu finden hat (sonst ist der
   God Mode nach zwei Stunden erreicht und das Spiel vorbei).
