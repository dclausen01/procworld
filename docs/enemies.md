# Gegner-Katalog (Entwurf, 21.11.2026)

Regel von Dennis: **Je stärker, desto weiter vom Startpunkt entfernt.** Damit
liest die Welt selbst die Schwierigkeit ab, ohne Stufenanzeige.

## Schadensmodell (vereinfacht, gilt für alle)
Statt „ein Ziel" prüft jeder Angriff einen **Kegel**: halber Winkel 15° (also 30°
gesamt) vor dem Gegner, Reichweite je Typ. Wer in diesem Kegel steht, wird
getroffen — unabhängig davon, ob er der „gemeinte" Spieler war. Damit ist der
Treffer für alle Clients eindeutig und muss nicht verhandelt werden.

Flächenschaden (Riese) ist derselbe Gedanke mit 360° und größerem Radius.

## Katalog

| Zone (Abstand vom Start) | Gegner | Leben | Tempo | Angriff | Besonderheit |
|---|---|---|---|---|---|
| 0–150 m | **Reh, Hase** | – | schnell | keiner | flieht; Atmosphäre (T58) |
| 150–400 m | **Nachtkreatur** | 6 | normal | Kegel, 2,6 m, 1 Schaden | meidet Licht (T60) |
| 400–700 m | **Steinläufer** | 10 | schnell | Sprungangriff, Kegel 3,5 m | hält sich an Felshängen auf, verliert den Spieler auf glattem Boden |
| 700–1100 m | **Ruinenwächter** | 14 | langsam | Kegel 3 m, 2 Schaden | steht still, bis man das Fundstück nimmt; wacht an POIs |
| 1100–1800 m | **Schattenwolf** | 8 | sehr schnell | Biss, Kegel 2,2 m | jagt nur nachts, verliert die Spur im Wasser |
| > 1800 m, Hochgebirge | **Bergriese** | 40 | sehr langsam | Flächenschaden 6 m, 3 Schaden, Vorwarnung 1,5 s | wittert über große Distanz, meidet nichts |

## Was jeder Typ an Neuem verlangt

- **Steinläufer:** Sprung als Bewegungsart — die erste Kreatur, die nicht läuft.
- **Ruinenwächter:** Bindung an ein Objekt statt an ein Gebiet (POI-Wächter).
- **Schattenwolf:** Zeitabhängigkeit (nur nachts) und Verlust der Spur — die erste
  Kreatur, die aufgibt.
- **Bergriese:** Vorwarnung, Flächenschaden, sehr große Trefferfläche.

## Nicht geplant
Fernkampf, fliegende Gegner, Wellen in der Nacht, Loot-Drops. Das verändert das
Spiel in eine andere Richtung (Kampfspiel statt Erkundung).


## Farbvarianten je Typ (Wunsch Dennis, 21.11.2026)

Jeder Gegnertyp bekommt **vier optische Varianten** in unterschiedlicher Färbung,
jede mit eigenen Werten:

| Variante | Farbe | Leben | Schaden | Rolle |
|---|---|---|---|---|
| A | blass / grünlich | ×0,7 | ×0,7 | Jungtier, leicht |
| B | normal | ×1,0 | ×1,0 | Standard |
| C | dunkel / rot | ×1,4 | ×1,3 | ausgewachsen |
| D | fast schwarz, glühende Augen | ×2,0 | ×1,6 | alt / Anführer |

**Warum das billig ist:** Es braucht **kein neues Mesh** — dieselbe Geometrie mit
vier Materialfarben und einer Wertetabelle. Der Aufwand entsteht nicht beim
Bauen, sondern beim Balancieren (welche Variante wo auftaucht).

Regel für die Verteilung: Variante A und B nah am Start und häufig, C in der
Mitte, D nur weit außen und selten. Damit bleibt die Entfernungsregel erhalten.

Aufwand: etwa **ein halber Tag** für alle Typen zusammen, plus Abnahme über
Farbe und Werte pro Variante.

## Bogen als Fernwaffe — Aufwandsschätzung

**Grundversion (Laden, Vorhalten, Pfeilflug, Treffer, Munition): 2–3 Tage.**
- Modell und Handhaltung: halber Tag (dieselbe Hand-Ansicht wie Axt).
- Laden per gedrückter Taste, Zielen, Schuss: ein Tag.
- Pfeil als Geschoss mit Flugkurve und Trefferprüfung gegen die Kreatur: ein Tag.
- Pfeile als Verbrauchsmaterial (2 Holz + 1 Faser für 4 Pfeile), Aufsammeln: halber Tag.

**Der teure Teil ist nicht der Bogen, sondern der Koop-Sync:**
Pfeile sind das klassische Netzwerkproblem. Zwei Clients sehen unterschiedliche
Flugbahnen. Mit unserem Ereignismodell geht es, aber es kommt ein neuer
Ereignistyp hinzu („Pfeil hat X getroffen"), und die Trefferentscheidung liegt
beim Schützen — also client-autoritativ, wie das Inventar. Für Freunde
vertretbar, im offenen Netz nicht. Zusätzlich: **+1–2 Tage**.

**Der eigentliche Preis ist die Balance.** Ein Bogen macht jeden Nahkämpfer
nutzlos, solange Gegner keine Antwort darauf haben (Deckung, schnelle Annäherung,
Fernangriff). Wenn wir den Bogen bauen, müssen die Gegner mitziehen — sonst
kippt das Spiel in „auf Distanz alles abschießen" und die gebaute Basis wird
sinnlos.

**Empfehlung:** Bogen erst nach Tech-Zweigen und Multiplayer-Stufe 1. Dann ist
die Ereignisschicht da, auf der er aufsetzt, und wir wissen, wie Koop sich
anfühlt. Zwischenlösung, falls du ihn früher willst: **Trefferwurf ohne
Flugkurve** (kurze Reichweite, sichtbarer Pfeilstrich) — ein Tag, aber es fühlt
sich deutlich weniger nach Bogen an.


## Fernkampf-Block (später, Entscheidung Dennis 21.11.2026)

Bogen **ganz am Ende** — nach Tech-Zweigen und Multiplayer-Stufe 1. Pfeile sind
Verbrauchsmaterial (2 Holz + 1 Faser → 4 Pfeile), Aufsammeln möglich.

**Schild gehört dazu, nicht danach.** Ohne Schild wäre der Bogen eine
Einbahnstraße: Man schießt, kommt aber nicht an die Kreatur heran, ohne Schaden
zu nehmen.

Skizze Schild (noch nicht entschieden):
- Rezept der Werkzeugstufe (3 Holz + 1 Faser).
- Rechtsklick bzw. eigene Taste hält es vor den Körper; es blockt **nur den
  Kegel von vorn** (passt zum Schadensmodell) und bremst das Gehen.
- Kein Parieren, kein Kontern, keine Ausdauer in v1 — halten, blocken, loslassen.
- Im Koop: Ein blockender Spieler meldet nur „blockt" als Zustand; die
  Schadensentscheidung bleibt beim Besitzer der Kreatur.

**Reihenfolge im Fernkampf-Block:** Schild → Bogen → Gegner-Antworten (Deckung,
schnelle Annäherung, eigene Fernangriffe). Der letzte Punkt ist Designarbeit und
entscheidet, ob der Bogen das Spiel bereichert oder kaputt macht.
