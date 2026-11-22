# Insel-Klimazonen und Segelschiff (Entwurf, 22.11.2026)

Wunsch von Dennis: Inseln mit Palmen und Südsee-Atmosphäre, Inseln mit nordischem
Design, dazwischen große Laubwälder. Später ein Segelschiff, das beim Besteigen
die Karte zeigt und schnelles Reisen zu **bereits entdeckten** Inseln erlaubt.

## Was schon trägt

- **Kachelweise Erzeugung** (T93): Vegetation und Gelände entstehen um den
  Spieler, ferne Kacheln werden entladen. Das ist genau die Voraussetzung für
  „Inseln erst erzeugen, wenn jemand dort ist".
- **Deterministischer Seed**: Jede Kachel ist eine reine Funktion ihrer Position.
  Zwei Spieler mit demselben Seed sehen dieselbe Insel, auch wenn sie nie
  gleichzeitig dort waren.
- **Karte mit Aufdeckung** (T71): „entdeckt" existiert bereits als Zustand.

## Insel-Klimazonen (Vorschlag)

Jede Landmasse bekommt ein **Klimaprofil**, abgeleitet aus ihrer Position und dem
Seed — kein Sonderfall im Code, sondern ein zusätzliches Rauschfeld auf
Insel-Ebene:

| Zone | Merkmale |
|---|---|
| **Südsee** | Palmen, heller Sand, flache Hügel, warme Farben, keine Nadelbäume |
| **Gemäßigt** | Laubwald (breite Kronen), Wiesen, Flüsse |
| **Nordisch** | Nadelwald, Fels, Schnee tiefer herab, kürzere Vegetationszeit |

Technisch: ein grobes „Klima-Rauschfeld" über die ganze Welt (Zellgröße ~1–2 km).
Jede Vegetationskachel liest daraus ihr Profil und wählt Baumarten, Farben und
Dichte. Das ist derselbe Mechanismus wie die Biomfarben heute — nur eine Ebene
höher.

**Was dafür neu ist:** Palmen und Laubbäume als zweites und drittes Baum-Mesh
(heute gibt es eine Nadelbaumform in zwei Varianten). Dazu Sand- und
Vegetationsfarben je Zone.

## Segelschiff und schnelles Reisen

- **Segelschiff**: großes Boot, langsamer als das Ruderboot beim Wenden, aber
  deutlich schneller auf offener See; Platz für zwei Spieler (Koopsicht).
- **Karte an Bord**: Beim Besteigen öffnet sich die Karte. Nur **entdeckte**
  Inseln sind anklickbar; ein Klick setzt ein Ziel, das Schiff fährt hin
  (oder die Reise wird als Übergang gespielt).
- **Warum nur entdeckte Inseln:** Sonst wäre Erkunden wertlos — genau wie beim
  Tech-Tree sind Funde der Schlüssel.

**Was daran teuer ist:** Die Reise selbst. „Klick und bin da" bricht die Welt
(Streaming, Wetter, Zeit); sauber wird es als **Überfahrt mit Zeitraffer**:
Kamera bleibt auf dem Schiff, Kacheln laden nach, die Spielzeit läuft schnell.
Das ist billiger als Teleport und fühlt sich besser an.
