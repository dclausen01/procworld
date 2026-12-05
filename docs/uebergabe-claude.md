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
| 05.12. | **T312** Suchen und Rückzug | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `3f0ea7b` | gebaut, Hub und Client |
| 05.12. | **T311** Bögen und Pausen | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `524a3d0` | gebaut, Hub und Client |
| 05.12. | **T310** KI-Messstand | `claude/project-thread-6olikv` (wächst in PR #13 / Server-PR #1 mit) | `295fcb5` | gebaut, Tabelle `docs/ki-messung.md` |
| 05.12. | **T254** Wächter kehrt zurück | `claude/project-thread-6olikv`, PR #13 + Server-PR #1 | `98ac313` | gebaut, geprüft, PR offen — nicht auf master |

## Offene Fäden
- **T254 berührt T151/T201:** Das 20-s-Warten draußen (G_LEAVE_S) entscheidet nur noch, wann die
  Gruppe „ruhig" ist; der Wächter selbst geht sofort heim. Drei ältere Prüfungen sind entsprechend
  angepasst (siehe Erledigt-Eintrag T254).
- **dodge_check** Koop-Teil: 7 FAIL, schon am Stand b2921 (nicht von T254).
- Etappe 2 „Gegner-KI" (T310–T314, Tickets in PR #12): T310 bis T312 fertig, als Nächstes T313 (Gruppen flankieren).
- T311-Abnahme korrigieren: Wolf-Takt heute schon 1,64 s, Schwelle ≥ 2,2 s statt ≥ 1,4 s; „direkte Linie" abseits des Revierrands prüfen.
