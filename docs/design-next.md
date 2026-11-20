# Was als Nächstes: Techs und Gegner (Entwurf, 20.11.2026)

Von Hermes entworfen, noch nicht mit Dennis entschieden. Grundlage: nur Technik,
die im Projekt schon existiert (Rezepte als Daten, Werkbank, Fundstücke,
Tageszeit, Licht, Wetter, Ruinen, MultiMesh).

## 1. Techs: drei Zweige statt einer Liste

Der Tree hat heute Stufen (0–3), aber keine Richtung. Vorschlag: drei Zweige,
jeder mit eigener Freischaltung. Das macht Fundstücke interessanter, weil sie
einen Zweig öffnen statt nur eine Stufe.

### Zweig BAUEN (Werkbank → Fundstück „Zimmermannsplan")
| Tech | Wirkung | Aufwand |
|---|---|---|
| Fenster | sieht durch, blockiert (T57) | klein |
| Treppe und Geländer | zweite Etage erreichbar | klein |
| Kamin | raucht, wärmt innen | mittel |
| Bett | Respawn-Punkt, überspringt die Nacht | klein |
| Lagerkiste | Inventar über das Limit | klein |
| Brunnen | Wasserstelle im Ort | mittel |

### Zweig WERKZEUG (Fundstück „Alte Werkzeugkiste", existiert schon)
| Tech | Wirkung | Aufwand |
|---|---|---|
| Axt | Baum ernten in einem Schlag statt drei | klein |
| Spitzhacke | Stein schneller, größere Brocken | klein |
| Sense | Faser in größerer Menge | klein |
| Handlaterne | Licht beim Erkunden, nicht nur zu Hause | klein |
| Seil | von Klippen sicher absteigen | mittel |

### Zweig ERKUNDUNG (Fundstück „Verwitterte Karte")
| Tech | Wirkung | Aufwand |
|---|---|---|
| Karte mit Markern | Fundstücke und Ruinen sichtbar | mittel |
| Kompass | Richtung zum nächsten Ziel | klein |
| Fernglas | Ferne heranholen, POIs erkennen | klein |
| Boot | über Seen und ans Meer | groß |

**Verfeinerung statt neuer Rohstoffe:** Statt vier neuer Materialien lieber
veredelte Formen aus den drei vorhandenen — Brett (2 Holz), Quader (2 Stein),
Schnur (2 Faser). Das gibt Tiefe, ohne das Inventar zu überladen.

## 2. Gegner: drei Stufen, jede einzeln spielbar

Ein Kampfsystem von Anfang an wäre ein Monatsprojekt. Die folgende Reihenfolge
gibt nach jeder Stufe etwas Spielbares.

### Stufe 1 — Wildtiere (Atmosphäre, keine Gefahr)
Rehe und Hasen, die weglaufen. Kein Kampf. Nutzen: Die Welt wirkt lebendig, und
wir bauen die Bewegungs-KI an etwas Harmlosem. Sehr billig.

### Stufe 2 — Eine Nachtkreatur (der eigentliche Gegner)
Ein einzelner Gegnertyp mit klarer Regel:
- erscheint nachts, meidet Licht (Fackel und Kerze werden dadurch wichtig),
- wandert, bemerkt den Spieler in Sichtweite, verfolgt, greift im Nahkampf an,
- der Spieler hat drei Herzen, schlägt mit dem, was er trägt,
- stirbt in drei Treffern, hinterlässt nichts (kein Loot nötig für v1).

Damit hat das Bauen plötzlich einen Zweck: Licht, Wände, eine Tür, die zu ist.

### Stufe 3 — Verteidigung und Ruinen
- Zäune, Tor, Wachturm als Baumodule (Zweig BAUEN),
- Ruinen beherbergen Wächter: Risiko beim Erkunden, Belohnung ist das Fundstück,
- später Wellen in der Nacht, wenn Dennis das will.

**Was ich nicht empfehle:** Fernkampf, Level-System, Loot-Tabellen und
Waffen-Upgrades. Das ist ein anderes Spiel und würde die ruhige Erkundung
verdrängen.

## 3. Offene Entscheidungen für Dennis

1. **Wildtiere zuerst** (billig, stimmungsvoll) oder gleich die **Nachtkreatur**
   (mehr Spannung, mehr Arbeit)?
2. Soll der Gegner **nur nachts** kommen oder auch tagsüber in bestimmten
   Gebieten (Ruinen, Wälder)?
3. **Kampf mit dem, was man trägt** (Axt, Fackel) oder ein eigenes Werkzeug
   (Speer/Schwert) als neues Rezept?
4. Soll es **Tod und Wiederbelebung** am Bett geben (verliert Material) oder
   nur „Ohnmacht mit Rückstoß nach Hause"?


## 4. Entscheidungen von Dennis (20.11.2026)

1. **Wildtiere zuerst** (T58), danach der Gegner (T60).
2. Gegner **auch tagsüber, aber örtlich gebunden** — an ein Revier (Ruine,
   Waldstück), nicht weltweit verstreut.
3. Kampf **mit Axt und Fackel**, also dem, was man trägt. Zusätzlich: Werkzeuge
   müssen **sichtbar in der Hand** getragen werden (T59).
4. Bei Niederlage nur **Ohnmacht** — kein Tod, kein Materialverlust.

Damit ist die Reihenfolge T58 → T59 → T60 festgelegt; T59 ist Voraussetzung für
den Kampf, weil ohne sichtbares Werkzeug nicht erkennbar ist, womit man schlägt.
