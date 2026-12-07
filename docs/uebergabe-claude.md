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
  Zukunftsplan T300–T340. Hermes: bis T254 und fortlaufend ab T341.

## Nachtrag 07.12.2026 (T350 Startbildschirm)

- **T350 gebaut** (Ticket von Hermes, 07.12.): Branch `claude/project-thread-lt5lex`, Client-PR + Server-PR gehören zusammen
  (Hub `c188872` + Doku `585df7c`). Neuer Startbildschirm, Einzelspieler-Welten (`user://solo_*.json`), Welten im Hub anlegen
  (der Hub legt an, `data/hub_worlds.json` mit Hash). Erledigt-Eintrag am Ende von `docs/TICKETS.md`.
- **Vor dem Einspielen auf dem Hub:** `PW_CREATE_PW=<anlege-passwort>` in die `.env`, sonst meldet das Spiel „Rechte fehlen".
- **Nebenbefund mit behoben:** Kreaturen-Körper-Shader kompilierte auf master nicht (Merge T306/T342, `creatures.gd`).
- Merge-Hinweis: berührt `scripts/world.gd` (nur `_start_menu` und `_local_save_path`, `_unhandled_input` erste Zeile) und
  `scripts/creatures.gd` (nur `_body_shader`); Konflikte in `docs/` sind reine Anhänge.

## Nachtrag 06.12.2026 abends (Pläne in Tickets)

- **Nummern:** Hermes hat am 06.12. T341–T347 vergeben (Formstufen, Steinriese, Inselnamen). Die im Plan
  vorgemerkten Etappe-6-Nummern T340–T343 sind deshalb nach **T336–T339** umgezogen. Zukunftsplan ab jetzt
  T300–T340, Hermes fortlaufend ab T341 (Tabelle in `CLAUDE.md` nachgezogen).
- **Neue Tickets, frei zur Umsetzung:** **T307** Weide nach Uferabstand ≤ 8 m statt Höhe ≤ 4 m (Nachtrag
  T303), **T308** Kokosnuss ersetzt Wasser im Eintopf (Nachtrag T303, Entscheid Dennis 05.12.). Beide nur Client.
- **Ticket korrigiert:** T320 nannte Eiskristall als Nord-Ressource, die es aber seit T76 im Winter überall
  gibt (`gathering.gd:241`). Nord bekommt jetzt **Frostkristall** (`frost_crystal`), T325/Plan nachgezogen.
- **Warten auf Prüfung (nicht doppelt anfangen):** PR #17 (T302–T304 Nachtrag), PR #18 + Server-PR #3 (T306),
  PR #19 (T257).
- **Blockiert:** T305 (Inselformen) wartet auf T248 (Hermes, noch nicht gebaut). Etappe 3 (T320–T323) laut Plan
  erst nach einem Spielabend mit Etappe 1.

## Stand (06.12.2026, alle Threads des Claude-Projekts)

Alles bis einschließlich T314/T302–T304 hat Hermes am 06.12. früh auf `master` zusammengeführt. **Neu und noch nicht
auf master: T306** (oberste Zeile). Dennis merged gemeinsam mit Hermes; Client-PR und Server-PR gehören jeweils zusammen.

| Datum | Ticket | Branch / PR | Hub-Commit | Status |
|---|---|---|---|---|
| 07.12. | **T350** Startbildschirm, Welten anlegen | `claude/project-thread-lt5lex` (Client-PR + Server-PR) | `c188872` | gebaut, `tools/start_screen_check.sh`, `hub_world_create_check.py` |
| 06.12. | **T306** Gegner je Inseltyp | `claude/project-thread-6olikv` (neue PRs, Client + Server, vom master 06.12.) | `b472819` | gebaut, Hub und Client, `tools/island_enemies_check.sh` |
| 06.12. | **T314** Koop-Skalierung | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `a2ac079` | gebaut, Hub und Client, `coop_scaling_test.py` |
| 06.12. | **T313** Gruppen flankieren | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `f208699` | gebaut, Hub und Client, `t313_test.py`, `pack_flank_check.sh` |
| 05.12. | **T312** Suchen und Rückzug | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `3f0ea7b` | gebaut, Hub und Client |
| 05.12. | **T311** Bögen und Pausen | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `524a3d0` | gebaut, Hub und Client |
| 05.12. | **T310** KI-Messstand | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `295fcb5` | gebaut, Tabelle `docs/ki-messung.md` |
| 05.12. | **T254** Wächter kehrt zurück | `claude/project-thread-6olikv` (PR #13 / Server-PR #1) | `98ac313` | gebaut, geprüft |
| 06.12. | **T302–T304** Baumarten | `claude/baumarten-t302` (PR #16) | — | gebaut, baut auf #15 und #12 auf: erst nach diesen beiden mergen |
| 05.12. | **T301** Klima je Inseltyp | `claude/project-thread-jow1gl` (PR #12) | — | gebaut, nur Client, `tools/climate_check.sh` |
| 05.12. | **T300** Inseltyp je Segment | `claude/project-thread-jow1gl` (PR #12 + Server-PR #2) | `29d968e` | gebaut, PR #12 und Server-PR #2 gehören zusammen |
| 05.12. | **T300–T343** Zukunftsplan (Entwurf) | `claude/project-thread-jow1gl` (PR #12) | — | `docs/plan-zukunft.md`, Tickets in `docs/TICKETS.md` dieses Branches |
| 05.12. | **T255/T256** Runde Formen, weicheres Licht | `claude/project-thread-3ydh44` (PR #15) | — | gebaut, nur Client; Einträge in `docs/TICKETS.md` dieses Branches |
| 05.12. | **T260** F1-Hilfe grafisch | `claude/project-thread-m5me06` (PR #14) | — | gebaut, nur Client, ohne Konflikt mergebar |

**Merge-Hinweis:** PR #13, #12, #14 und #15 hängen alle an `docs/TICKETS.md` (Erledigt-Einträge am Ende) und zum
Teil an `docs/uebergabe-claude.md`. Konflikte dort sind reine Anhänge: beide Seiten behalten. PR #12 bringt die
Ticket-Texte T300–T343, auf die sich die Erledigt-Einträge T310–T314 in PR #13 beziehen; sinnvolle Reihenfolge:
#12 (+ Server #2), dann #13 (+ Server #1), dann #14 und #15, zuletzt #16 (braucht #12 und #15). T313/T314 ändern `scripts/creatures.gd` und
`scripts/world.gd`; #15 ändert Formen/Licht (andere Dateien), Überschneidung nur in `docs/`.

## Offene Fäden
- **Gegner-KI Etappe 2 (T310–T314) ist komplett.** Abweichungen von den Ticket-Texten stehen je Erledigt-Eintrag
  unter „Abweichungen" (T311: Geradheits-Band und Wolf-Schwelle; T312: „hinter einer Wand" nicht prüfbar; T313:
  Messung „Winkel der drei", Flankierer 1,75 × Tempo; T314: ältere Prüfungen an das skalierte Leben angepasst).
  Bitte die Ticket-Texte in PR #12 entsprechend nachziehen.
- **T254 berührt T151/T201:** Das 20-s-Warten draußen (G_LEAVE_S) entscheidet nur noch, wann die Gruppe „ruhig"
  ist; der Wächter selbst geht sofort heim (drei ältere Prüfungen angepasst, siehe Erledigt-Eintrag T254).
- **T314:** `coop_n` wird nicht gespeichert (Hub-Neustart mitten im Kampf). Clients vor T314 sehen die Beute des
  Erlegers (`loot`), fremde Beute lehnt der Hub ab.
- **Vorbestehend rot, nicht aus diesem Projekt:** `dodge_check` Koop-Teil (7 FAIL, seit b2921); `runner_check`
  „Erholungsfenster: Hiebe landen alle" 0 von 4 (auch auf master). Koop-Prüfungen des Clients brauchen
  `SRV=<Pfad zu procworld-server>` (Vorgabe ist `/root/Projekte/procworld-server`).
- **Grafik (PR #15):** Tierprüfung aus T168 knapp rot (Bildzeit +11,4 % statt ≤ 10 %, runde Ecken nehmen etwas
  Silhouettenfläche), zwei Vorschläge im Ticket; drei weitere Prüfungen sind auch auf master rot.
- **Zukunftsplan:** T302–T304 (Baumarten) sind in PR #16 gebaut (auf T255/PR #15). Offen dort: Bildzeit mit vier
  statt zwei Baumarten, und ob Kokosnuss und Bambus Speichern und Laden überstehen. Mangroven wachsen nur am Ufer
  (so gewollt). T305 wartet auf T248.
  Einzelheiten in `docs/plan-zukunft.md`, Abschnitt „Stand der Umsetzung" (PR #12).
- **T306 (Gegner je Inseltyp) gebaut** (06.12., vom master nach dem Merge von #12–#16). Offen: „verfolgt auch ins
  Wasser" (Tropen) nicht gebaut; die eigenen Arten je Insel (T330–T335) füllen die leeren Plätze (Nord/Tropen/Vulkan
  ohne Schattenwölfe). `variant_check` und `incense_smoke_check` sind auf master rot (nicht aus T306).
