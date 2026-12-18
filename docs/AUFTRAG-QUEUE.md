# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 17.12.2026, 08:50. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
abgeschlossenen Ticket nimmt er **selbst** das nächste aus dieser Liste.

## Regel für den Baumeister (Claude)

1. Nach dem Commit eines Tickets weitermachen: Diese Datei lesen, den **ersten offenen Eintrag**
   nehmen, zu dem es noch **keinen** Branch gibt (`git branch -a | grep -i "<nummer>"`), und ihn
   bauen.
2. Ein Eintrag gilt als erledigt, wenn er hier **nicht mehr steht** (abgenommene Tickets stehen unten).
3. Ein Ticket **überspringen**, wenn dort „blockiert durch <Ticket>" steht und der Blocker offen ist.
4. `docs/TICKETS.md` **nicht** ändern. Fortschritt, Messwerte und Abweichungen in die eigene
   Abschlussnachricht schreiben.
5. **Eine Godot-Prüfung gleichzeitig.** Meine Abnahme läuft im Hauptbaum (`/root/Projekte/procworld`);
   wenn dort eine Prüfung läuft, kurz warten, nicht parallel messen.
6. Neue Skripte mit `class_name` → vor der eigenen Prüfung `godot --headless --path . --import`.
7. Kein Push, kein Release, kein Deploy — das macht Hermes.

## Offen (in dieser Reihenfolge)

| # | Ticket | Kurz | Hinweis |
|---|--------|------|---------|
| 1 | T467 | **Hand durchsichtig am Handteller neben dem Stiel** (Dennis 18.12.) | Optik - zuerst! |
| 2 | T468 | **Tutorial 'Erste Schritte' reihenfolge-frei** (jeder Schritt zaehlt sofort) | Idee Dennis 18.12. |
| 3 | T473 | **Rezeptmenue/Widescreen**: Minimap aus, Hub-Zeile nicht ueber dem Menue | Till 18.12. |
| 4 | T475 | **Gelaende-Stacheln** an Gipfeln (Glitches) finden und beheben | Till 18.12. |
| 5 | T476 | Fix gemergt (`8edbda3`, Strahl nach oben 468→2 ms, `Recipes.find`-Index); **kein Neubau** - offen nur die Sichtprobe mit 3 Spielern | Dennis/Till 18.12. |
| 6 | T474 | Konsole: Window-Signal-Fehlerflut unter Linux | Till 18.12. |
| 7 | T477 | **PvP-Modus** optional, Schalter in den Einstellungen (Standard aus, nur wenn beide zustimmen) | Wunsch Dennis 18.12. |
| 8 | T472 | **Hoehle auf der Heimatinsel** (jede Welt, Fels ab 60 m / 35 Grad) - Grundlage fuer T470 | Wunsch Dennis 18.12. |
| 9 | T471 | **Hand beim Schwimmen weg, beim Gehen leichter Bob** | Idee Dennis 18.12. |
| 10 | T470 | **Minispiel 'Dungeon des Grauens'** in einer Hoehle der Heimat: leuchtender Stein, Rueckfrage, oeffnet die HTML im Browser | Idee Dennis 18.12., Variante A |
| 11 | T323 | Ein Bauwerk je Insel als Ziel: Leuchtturm, Aussichtsturm | aus dem Plan |
| 12 | T366 | Klettern über 45° | aus dem Plan |
| 13 | T367 | Eigene Kartenmarkierungen | aus dem Plan |
| 14 | T368 | Nachtlager am Feuer | aus dem Plan |
| 15 | T324 | Ein Bewohner je Insel | nur vorgemerkt |
| 16 | T396 | Feuer-Optik (Glutkern, Funken, Bodenlicht) | **nur auf Freigabe von Dennis** |
| 17 | T456 | **Schlittenfahren im Winter** (Idee Dennis, 16.12.; Entscheidungen im Ticket: frei am Hang, selbst bauen) | Ende der Kette |
| 18 | T469 | Schwefel 12 % / Kohle 16 % statt 6,3/9,6 beim Steinesammeln | **spaeter erst** (Dennis 18.12.) |

## Erledigt (abgenommen, nicht neu bauen)

T414, T447, T430, T449, T451, T452, T448, T453, T454, T426, T462, T457, T460, T459, T455, T427,
T461, T428, T320, T463, T464, T458, T330, T331, T332, T333, T334, T465, T239, T241, T335, T466, T325, T321, T322
