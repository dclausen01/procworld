# Auftrags-Queue ProcWorld (nur Hermes pflegt diese Datei)

Stand: 10.12.2026. Zweck: Der Baumeister wartet **nie** auf einen neuen Auftrag. Nach jedem
abgeschlossenen Ticket nimmt er **selbst** das nächste aus dieser Liste.

## Regel für den Baumeister (Claude)

1. Nach dem Commit eines Tickets weitermachen: Diese Datei lesen, den **ersten Eintrag** nehmen, zu
   dem es noch **keinen** Branch gibt (`git branch -a | grep -i "<nummer>"`), und ihn bauen.
2. Ein Eintrag gilt als erledigt, wenn ein Branch mit seiner Nummer existiert **oder** der Abnehmer
   ihn abgenommen hat (Kommentar „abgenommen" im Ticket).
3. Ein Ticket **überspringen** (und den nächsten nehmen), wenn dort steht „wartet auf Hermes" oder
   „blockiert durch <Ticket>" und dieser Blocker noch offen ist.
4. `docs/TICKETS.md` **nicht** ändern. Fortschritt, Messwerte und Abweichungen in die eigene
   Abschlussnachricht schreiben.
5. **Eine Godot-Prüfung gleichzeitig.** Meine Abnahme läuft im Hauptbaum (`/root/Projekte/procworld`);
   wenn dort eine Prüfung läuft, kurz warten, nicht parallel messen.
6. Kein Push, kein Release, kein Deploy — das macht Hermes.

## Queue

| # | Ticket | Kurz | Hinweis |
|---|--------|------|---------|
| 1 | T375 | Kartenmeer: offenes Meer sieht auf der Karte aus wie das Meer um die Inseln | |
| 2 | T376 | Autopilot auf offener See (geradeaus segeln ohne W zu halten) | |
| 3 | T379 | Zurück ins Startmenü (ESC-Pause, speichert vorher, kein stiller Weltwechsel) | |
| 4 | T393 | `weather_check`-Erwartungen veraltet — Wirkung statt Wunschzahlen, Gegenprobe | braucht ruhige Messzeit |
| 5 | T385 | Feuer animieren (2–4 Flammenlappen, Flackern ±8 %, Neigung mit Wind) | |
| 6 | T387 | Honig Frühling+Sommer, Pilze Sommer+Herbst (mehrere Jahreszeiten je Stoff) | |
| 7 | T369 | Hinweise „wo stellt man es her" (mit T386 zusammen bauen) | |
| 8 | T386 | Saisonale Rohstoffe im Rezept benennen (mit T369 zusammen) | |
| 9 | T380 | Flüsse als Einkerbungen (nur neue Welten) | Vorarbeit für T383 |
| 10 | T381 | Wasserfall mündet in ein Gewässer, oberer Anschluss verblendet | nach T380 |
| 11 | T357b/offen | Laubbäume: schwebende Kronen, kahle Äste, zu dunkles Grün | Ticketnummer prüfen |
| 12 | T382 | Erkenntnisse als zweite Währung (Tech-Tree ohne Fundpläne) | |
| 13 | T383 | Korn → Mühle → Bäckerei → Brot | nach T382 und T380 |
| 14 | T384 | Sättigung statt Hunger (Brot länger, Koop-Buff) | nach T383 |
| 15 | T395 | `start_screen_check` Fokus-Erwartung veraltet (ist auf 2945 genauso rot) | kleiner Fix, vor T394 |
| 16 | T394 | Sprung ins Wasser: eintauchen, auftauchen (nach Fallhoehe), Spritzer, Flachwasser-Schaden | letzter Eintrag, bewusst |

## Offene Blocker (nicht bauen, bis gelöst)

- **T304 Birke**: Herbstfarbe 77° statt ≤ 65° — beim Autor, Merge zurückgerollt.
- **`grass_night_check` Mittag-Zeile**: veraltete Erwartung, Umstellung beim Autor beauftragt.
- **Laubbäume (visuell)**: Ticket fehlt noch, wird nachgezogen.
