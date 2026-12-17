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
| 1 | T465 | **Hand: Griff um das Werkzeug**, Bogen-Sehne geklemmt, Handgelenk beim Hieb | Optik, Dennis 17.12., läuft |
| 2 | T239 | **Waffen am Ofen aufwerten** (Stufen je Werkzeug, Stahlbogen) | Entscheid Dennis 17.12.: vor dem Drachen |
| 3 | T241 | **Explosivpfeile**: Schwefel, Kohle, Faser | Entscheid Dennis 17.12.: vor dem Drachen |
| 4 | T335 | **Drache: Boss der Vulkaninsel** — im Krater, wie im Ticket (750 Leben, Stahlbogen 150 ± 5 Treffer, Feuerschild, Drachenschuppe ×5) | nach T239 + T241 |
| 5 | T466 | Pruefung glider_flight_check ueber Spielzeit statt Wanduhr (lastabhaengig rot) | Pruefung, kein Release |
| 6 | T325 | Veredelungen (Obsidian, Glutklinge, Federn, Echsenhaut, Frostsehne, Panzerplatte, Feuerschild) | Etappe Beute, braucht T330–T335 |
| 7 | T321 | Kräuter aus Blumen, je Jahreszeit und Insel | aus dem Plan |
| 8 | T322 | Inselquests mit Belohnung | aus dem Plan |
| 9 | T323 | Ein Bauwerk je Insel als Ziel: Leuchtturm, Aussichtsturm | aus dem Plan |
| 10 | T366 | Klettern über 45° | aus dem Plan |
| 11 | T367 | Eigene Kartenmarkierungen | aus dem Plan |
| 12 | T368 | Nachtlager am Feuer | aus dem Plan |
| 13 | T324 | Ein Bewohner je Insel | nur vorgemerkt |
| 14 | T396 | Feuer-Optik (Glutkern, Funken, Bodenlicht) | **nur auf Freigabe von Dennis** |
| 15 | T456 | **Schlittenfahren im Winter** (Idee Dennis, 16.12.; Entscheidungen im Ticket: frei am Hang, selbst bauen) | Ende der Kette |

## Erledigt (abgenommen, nicht neu bauen)

T414, T447, T430, T449, T451, T452, T448, T453, T454, T426, T462, T457, T460, T459, T455, T427,
T461, T428, T320, T463, T464, T458, T330, T331, T332, T333, T334
