# Bauen — Design v1

Ziel: Mit Material aus der Welt eine Basis bauen. Das ist die Grundlage für
einen späteren Tech- und Build-Tree. Deshalb von Anfang an datengetrieben:
Rezepte sind Daten, keine Sonderfälle im Code.

## Materialien (v1, drei Sorten)

| Material | Quelle | Menge pro Knoten |
|---|---|---|
| Holz | Baum | 3 |
| Stein | Felsbrocken am Hang | 3 |
| Faser | Busch oder hohes Gras | 2 |

Sammeln: Taste **E** in Reichweite (etwa 3 m). Der Knoten verschwindet und
kommt nach 90 Sekunden wieder — deterministisch, kein Zufall.

## Inventar

Einfache Tabelle Material → Anzahl, angezeigt als HUD-Text oben links.
Kein Gewichtslimit in v1. Seit T69 gilt ein Limit je Grundmaterial (Holz, Stein, Faser): 60, mit jeder Lagerkiste +40; Zusatzstoffe wie Wachs zählen nicht dazu.

## Bauen (Modul-Snap, keine Voxel)

- **B** schaltet den Baumodus ein und aus. Eine Geist-Vorschau folgt dem Blick
  auf das Raster.
- **R** dreht in 90-Grad-Schritten, **Linksklick** setzt, **Rechtsklick** entfernt.
- Setzen kostet Material. Ohne Vorrat wird nicht gesetzt, das HUD zeigt die
  fehlende Menge.
- Rasterweite 2 m. Module rasten an Kanten und Ecken ein (Snap-Distanz 0,6 m).

### Module v1

| Modul | Maße | Kosten |
|---|---|---|
| Boden | 4 × 4 m | 4 Holz |
| Wand | 4 × 3 m | 3 Holz |
| Tür-Rahmen | 4 × 3 m | 3 Holz + 1 Faser |
| Dachschräge | 4 × 4 m | 2 Holz + 2 Faser |

## Statik v1 (bewusst einfach)

- Eine Wand braucht Boden oder Erdboden darunter.
- Ein Dach braucht Wand oder Boden als Auflage.
- Wird die Auflage entfernt, bleibt das Modul stehen, wird aber rot markiert.
  Eine echte Statik-Simulation ist ein späteres Ticket.

## Datengrundlage für den Tech-Tree

Jedes Modul ist ein `Recipe`-Datensatz: Kennung, Name, Kosten, Freischaltung.
Ein Tech-Tree hängt später nur weitere Rezepte an dieselbe Liste und schaltet
sie über Bedingungen frei (Material, Erkundung, Bau-Meilenstein). Rezepte
liegen in einer eigenen Datei, zum Beispiel `data/recipes.gd`, nicht im Bau-Code.

## T141 — Gebautes verschieben (23.11.2026)
Im Baumodus nimmt **F** das Modul unter dem Fadenkreuz auf: es bleibt in den Daten (alter Platz, gleiche uid), das echte Modell wird ausgeblendet, ein **gelber Umriss** zeigt den alten Platz, ein **grüner/roter Geist** folgt dem Fadenkreuz. **R** dreht, **Klick** setzt ab, **Esc** (oder Baumodus beenden, Verbindungsabbruch, Abriss durch einen anderen) stellt es unverändert zurück. Es wird **kein Material** abgezogen oder erstattet, uid, Erbauer und Zustand (Tür `open`, Bienenkorb `wax`/`honey`, Lagerkiste mit Lagerbonus) bleiben.
- **Regeln:** nur eigene Module (Gemeinschaftsbau ohne Erbauer: jeder), Zielzelle frei, Fahrzeuge nicht, **Statik danach**: eine Decke, die durch das Verschieben ihre Wand verlöre, wird abgelehnt („Die Decke darueber verliert ihre Wand"); schon vorher schwebende Decken zählen nicht.
- **Hub:** EINE Operation `{"t":"module","op":"move","uid","pos","rot","cell","rid"}` (kein remove + place); Bestätigung `op:"move"` mit dem ganzen `piece` an alle. Verbindungsabbruch mitten in der Zeile: Modul steht am alten Platz; nach dem Senden: genau einmal, alt oder neu, nie weg.
- **Offline:** Das Verschieben landet im Journal (T121) als `move`-Eintrag (mehrere Züge = einer, ein offline gesetztes Modul behält seinen `place`-Eintrag mit neuer Stelle) und wird beim Wiederverbinden nachgespielt.
- **Tests:** `procworld-server/tools/t141_test.py` (17 Prüfungen), `tools/move_check.sh` (lokal: Wand 4 m, Material vorher = nachher `wood 57 → 57`, Kiste mit 3 Holz und Lagerbonus 40 → 40, Bienenkorb-Wachs, Deckenstütze abgelehnt, fremdes Modul, Platz belegt, Esc, Journal), `tools/offline_check.sh` (online verschieben und offline verschieben + nachspielen), Render `96_modul_verschoben` (`tools/move_render_check.sh`: grüner Geist 1164 Pixel).

## Hochhaus-Probe (T128)
`tools/tower_check.sh` baut mit der Bau-API ein viergeschossiges Haus (Boden, 4 Wände, Decke mit Loch ×3, Dachdecke, je Geschoss Treppe und Werkbank). Gemessen: Fussböden bei Y 134,50 / 137,75 / 141,00 / 144,25 / 147,50 (3,25 m je Geschoss), alle 28 Module `supported`, der Spieler steht auf jeder der vier Decken exakt auf Soll (Abw. 0,000 m). Gegenprobe „Decke ohne Wand darunter" wird abgelehnt („Decke braucht Waende darunter"). Befunde, die der Test NICHT umgeht, stehen als Tickets T142 (Treppe oben setzbar), T143 (Treppenloch/Kopffreiheit, Ausweichen durch die Wand), T144 (schwebende Etage). Render `87_tower` über `tools/tower_render_check.sh`.

**Stand nach T142–T144:** tower_check ist ohne offene Befunde grün. Treppen sind 0,25-m-Stufenplatten (Kopffreiheit), das Treppenloch endet bei z 1,55, Treppen übereinander laufen gleichsinnig (Wendeltreppe mit Seitenweg an der Ostseite); gemessen Ausstieg Y 137,75 / 141,00 / 144,25, Standhöhe auf allen vier Decken Abweichung 0,000 m. Zielen in das Treppenloch wählt die Ebene des Zielpunkts (T142). Bauen auf einer nicht tragenden Platte wird abgelehnt (T144, Meldung „Darunter fehlt die Stuetze"). Statik bleibt unmittelbar (v1): bereits Gebautes über einer Platte, die ihre Wände verliert, wird nicht rot.

