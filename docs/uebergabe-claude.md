# Übergabe Claude-Projekt ↔ Hermes

Laufende Übergabeseite der Claude-Sitzungen aus dem Claude-Projekt "procWorld" (ab 05.12.2026, während
Hermes pausiert). Neueste Einträge oben. Jede Zeile nennt Branch, PR und Server-Commit, damit Hermes
direkt weitermachen kann.

## Spielregeln
- Nur eigene Branches `claude/...`, immer Pull Request, nichts direkt nach `master`.
- Hermes-Branches (T238, T251, T253, alles lokal auf dem Hermes-Server) werden nicht angefasst.
- Ticketformat wie bisher (`docs/TICKETS.md`: Ticket mit Abnahme, Erledigt-Eintrag am Ende mit
  Ursache, Umsetzung, Abnahme, Gegenprobe), Commit `T<Nr>: <was> (<Messwert>)`.
- Nummernbereiche: Grafik T255–T259, F1-Menü T260–T264, Tickets/Gegner-KI/Übersicht T265–T279,
  Zukunftsplan T300–T349. Hermes: bis T254, neue Nummern außerhalb dieser Bereiche.

## Stand

| Datum | Ticket | Branch / PR | Hub-Commit | Status |
|---|---|---|---|---|
| 05.12. | **T254** Wächter kehrt zurück | `claude/project-thread-6olikv`, PR #13 + Server-PR #1 | `98ac313` | gebaut, geprüft, PR offen — nicht auf master |

## Offene Fäden
- **T254 berührt T151/T201:** Das 20-s-Warten draußen (G_LEAVE_S) entscheidet nur noch, wann die
  Gruppe „ruhig" ist; der Wächter selbst geht sofort heim. Drei ältere Prüfungen sind entsprechend
  angepasst (siehe Erledigt-Eintrag T254).
- **dodge_check** Koop-Teil: 7 FAIL, schon am Stand b2921 (nicht von T254).
- Nächster Schritt in diesem Bereich: Etappe 2 „Gegner-KI" aus `docs/plan-zukunft.md` (PR 12).
