# Multiplayer Stufe 2 — gleichzeitig spielen (Umsetzung, 23.11.2026)

Entscheidung Dennis: nach Stufe 1 sofort Stufe 2, weil er sie mit mehreren
Mitspielern testen will. Grundlage: `docs/multiplayer.md` (vertrauenswürdiger
Client, Positionen 10–15 Hz, Chat, Module mit Erbauer-ID, Ideen A+B).

## Was Stufe 2 ändert

Stufe 1 war ein **Dateispeicher mit Sperre** — nie zwei gleichzeitig.
Stufe 2 braucht einen **laufenden Hub**: Anwesenheit, Positionen, Chat, Module.

**Der Hub wird zur Autorität über die Module.** Das ist die eine große Änderung:
- Der Hub hält Seed, Weltparameter, Spielzeit und die **Liste der Module**
  (jedes mit Erbauer-ID).
- Clients schicken „ich habe Modul X gesetzt/entfernt"; der Hub prüft (nur
  eigener Abriss, Zelle frei) und schickt das Ergebnis an alle.
- Der Hub schreibt den Spielstand fort (`data/<welt>/save.json`, wie Stufe 1).
- **Inventar bleibt lokal** — jeder verwaltet seine Rohstoffe selbst, wie
  entschieden. Getauscht wird über den Handel (später).

Damit gibt es keine zwei Wahrheiten mehr: bei aktiver Verbindung ist der Hub
maßgeblich, der lokale Spielstand dient dem Einzelspiel und als Rückfall.

## Transport: TCP mit JSON-Zeilen

Kein WebSocket, kein HTTP-Polling. Godot kann `StreamPeerTCP` von Haus aus, und
der Python-Standardbibliothek reicht `socketserver`. Jede Nachricht ist eine Zeile
JSON, Ende `\n`. Das ist in beiden Sprachen je etwa 30 Zeilen Code und ich kann
es headless mit zwei Clients prüfen.

**Ports:** 8765 HTTP (Stufe 1, Sperre/Save), **8766 Hub** (Realtime).

## Nachrichten (Hub)

| Richtung | Typ | Inhalt |
|---|---|---|
| C→H | `join` | Name, Welt, Passwort, Client-Version |
| H→C | `welcome` | Spieler-ID, Seed, Weltparameter, Spielzeit, alle Module, Mitspieler |
| H→C | `players` | Anwesenheit (Name, ID, Farbe) bei Beitritt/Austritt |
| C→H | `pos` | Position, Blickrichtung, Zustand (läuft/schwimmt/sitzt) — 10 Hz |
| H→C | `pos` | dasselbe für alle anderen, gebündelt |
| C→H | `module` | setzen/entfernen, Typ, Zelle, Ausrichtung |
| H→C | `module` | bestätigt oder abgelehnt (`reason`) + Erbauer |
| C→H | `chat` | Text, höchstens 200 Zeichen |
| H→C | `chat` | Name, Text, Zeit |
| H→C | `time` | Spielzeit 1 Hz (damit alle dieselbe Uhr haben) |

**Kein Betrugsschutz** (entschieden: Freunde/Familie/Unterricht). Geprüft wird
nur, was das Spiel kaputt machen würde: Abriss fremder Module, Doppelbelegung
einer Zelle, Unsinn im Feld.

## Kreaturen

Bleiben **lokal** (Entscheidung aus `docs/multiplayer.md`). Zwei Spieler sehen
dieselbe Kreatur an verschiedenen Stellen — bekannte Grenze, kein Fehler.
Revier-Gating und Server-Tick sind Stufe 3.

## Grenzen dieser Stufe
- **Kein** gemeinsames Inventar, **kein** Handel, **keine** Kreaturen-Sync.
- Chat ohne Verlauf (letzte 6 Zeilen, wie entschieden).
- Wer die Verbindung verliert, spielt lokal weiter; beim Wiederverbinden wird
  der Hub-Stand übernommen (lokale Bauten dieser Zeit gehen verloren — Hinweis im
  Menü).
