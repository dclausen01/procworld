# Review-Paket ProcWorld — Stand 29.11.2026

Für eine **unabhängige Prüfung durch Dritte**. Nicht für mich gedacht, sondern für
jemanden, der den Code zum ersten Mal sieht.

## Was hier steht

| Teil | Umfang |
|---|---|
| Spiel (Godot 4.7.2, GDScript) | ~51 000 Zeilen in `scripts/`, `tools/`, `data/` |
| Hub (Python, ohne Framework) | 2 932 Zeilen: `hub.py` 1 513, `creature_sim.py` 757, `server.py` 388, `pony_sim.py` 274 |
| Prüfungen | 169 Shell-/GDScript-Prüfungen in `tools/*.sh` |
| Historie | 393 Commits seit 17.11.2026 |
| Tickets | `docs/TICKETS.md` (T1–T210; jede Abnahme mit Messwerten) |

## Wichtig für den Reviewer: wie hier gearbeitet wird

Der Assistent (Hermes) ist **Auftraggeber, Abnehmer und Testinstanz**; der Code wird von
**Claude Code** geschrieben. Jedes Ticket enthält **Randbedingungen und Abnahme**, keine
Klassennamen. Abgenommen wird **auf Eingabeebene** und immer mit **Gegenprobe**: ein Test,
der den Fehlerfall nicht anfassen kann, gilt als aussagelos — auch wenn er grün ist.

**Deshalb ist Bereich 3 (die Prüfungen selbst) der wichtigste.** Ich schreibe die Tests
und nehme sie ab; das ist ein struktureller Interessenkonflikt.

## Die drei Bereiche

### 1. Hub-Sicherheit — `procworld-server/` (2 932 Zeilen)
Der einzige Teil, der **fremden Input aus dem Netz** verarbeitet. Erreichbar über
Tailscale und einen TLS-Funnel.

Bitte konkrete Fragen beantworten, keine allgemeinen Ratschläge:
1. Anmeldung: Kann ein Client ohne gültiges Weltpasswort Zustand lesen oder schreiben?
   (Zeitvergleich, Replay, Wiederaufnahme einer alten Sitzung.)
2. Was passiert bei einer Nachricht mit 100 MB Inhalt, 1 Mio. Feldern, tief verschachteltem
   JSON? Gibt es Längen- und Tiefenlimits, bevor geparst wird?
3. Spielstand: Kann ein Client einen Pfad oder eine Weltkennung so wählen, dass außerhalb
   von `data/` geschrieben oder gelesen wird?
4. Kreaturen-Simulation `creature_sim.py`: Kann ein Client Werte setzen, die die Simulation
   in eine Endlosschleife oder in eine Division durch Null bringen?
5. Gibt es Stellen, an denen ein Fehler eines Clients die Verbindung anderer Clients
   beendet (ein Client blockiert den Hub)?
6. Härtung: `NoNewPrivileges`, `ProtectSystem=full`, `ProtectHome=read-only`, nur `data/`
   schreibbar — ist das in der Unit-Datei wirklich so, und reicht es?

### 2. Segment-Architektur — der jüngste und riskanteste Teil des Spiels
Die Welt besteht aus **Segmenten** (Archipelen) auf einem 13-km-Gitter:
`segment_seed(i,j) = splitmix64(base_seed,i,j)`, **genau ein** Segment im Speicher,
Wechsel 400 m jenseits der Mitte mit Hysterese. Der Hub führt Zustand **je Segment**
(Module, Kreaturen), das Inventar bleibt lokal.

Hier gab es bereits **zwei** Fehler derselben Familie: Module der Heimatinsel erschienen
auf der fremden Insel (T196), und Module der fremden Insel blieben in der Heimat
(behoben nach T188a, Restdaten werden jetzt beim Laden geheilt, T209).
**Wenn dieselbe Klasse von Fehler zweimal auftritt, ist die Struktur verdächtig, nicht der
einzelne Fix.**

Bitte ansehen: `scripts/segments.gd` (Segmentwechsel), `scripts/world.gd` (Auf-/Abbau),
`scripts/builder.gd` (Module, Wiederherstellen), `scripts/savegame.gd` (Versionierung,
`SAVE_VERSION`), Hub-Seite `hub.py` (Zustand je Segment, `join`/`seg_enter`).

Fragen:
1. Wo genau ist festgelegt, **welchem Segment** ein Modul gehört? Gibt es eine Stelle, an
   der das implizit aus „aktuelles Segment" abgeleitet wird statt aus dem Objekt?
2. Was passiert, wenn ein Client während des Segmentwechsels die Verbindung verliert —
   halb geladener Zustand?
3. Ist der Spielstand je Segment **ohne** das laufende Spiel rekonstruierbar (also ein
   sauberer Neustart) oder hängt er an flüchtigem Zustand?
4. Kann ein Segmentwechsel einen Modul-`uid` doppelt vergeben?

### 3. Die Prüfungen — `tools/*.sh` (169 Stück)
Bitte **stichprobenartig** die Prüfungen der letzten Tickets ansehen (T204, T205, T207,
T208, T209, T210) und für jede beantworten:
1. **Kann dieser Test den Fehler überhaupt zeigen?** (Gegenprobe vorhanden, und schlägt
   sie im alten Stand wirklich an?)
2. Ist die **Schwelle** begründet oder geraten?
3. Wird etwas gemessen, das nur zufällig mit dem Befund zusammenhängt (Bildzeit,
   Pixelzahl) statt mit der Ursache?
4. Gibt es Stellen, an denen der Test **Produktionscode nachbaut** statt ihn zu benutzen?
   (Genau das war einmal ein Fehler: der Test setzte ein Feld direkt, statt die Funktion
   zu rufen, die es setzt — danach war die Prüfung aussagelos.)

## Was hier NICHT geprüft werden soll

- Gameplay, Balance, Steuerung — das macht der Nutzer durch Spielen.
- Performance auf echter Hardware: die Prüfungen laufen unter `llvmpipe`, Bildzeiten von
  300–800 ms sind dort normal; aussagekräftig ist nur der **Codeanteil**.
- Geschmack: Farben, Layout, Formen.

## Offene Unsicherheiten, die ich selbst kenne

1. **Audio** ist nur formal geprüft (Datei vorhanden, Bus verbunden), nicht gehört.
2. **Dach ohne Kollision** — bewusst, aber es heißt: man kann durch ein Dach fallen.
3. **Bäume decken keinen Regen** (bewusst offen).
4. **T121 (Offline-Bauten)** spielt Türen, Wachstum und Honig offline nicht nach.
5. Die Prüfungen laufen unter `llvmpipe`; echte GPU-Treiber können anders aussehen.
6. Der Hub läuft als **ein** Prozess ohne Persistenzschicht dazwischen — ein Absturz
   während des Schreibens ist nicht abgesichert (kein Write-Ahead, kein atomares Rename?).
7. Ich habe in dieser Woche **zwei eigene Fehlabnahmen** produziert (aussagelose
   Prüfsteine). Weitere sind nicht ausgeschlossen.

## Vorschlag für den Ablauf

- **Zwei unabhängige Durchgänge** für Bereich 1 (Hub-Sicherheit) — der ist klein und
  angreifbar, zwei Meinungen kosten wenig.
- **Ein Durchgang** für Bereich 2 (Architektur), Fokus auf Frage 1 und 2 oben.
- **Ein Durchgang** für Bereich 3 (Stichprobe von sechs Prüfungen).
- Ergebnis bitte als **Liste von Befunden mit Datei und Zeile**, jeder mit: was passiert,
  warum es zählt, wie schwer (blockierend / sollte / kosmetisch). Keine Umbauvorschläge
  ohne Befund.
