# Stand 24.11.2026 (nach der Nacht)

Client-Repo `procworld` bis **T144** (Commit `bd7c2ec`, das ist der Stand des Builds für Dennis), Server-Repo `procworld-server` bis **T112** (`4887aa5`).
Diese Datei ist reine Doku; seit dem Build wurde am Client nichts mehr geändert.

## Was heute Nacht dazukam

| Ticket | Ergebnis |
|---|---|
| T121–T125 (Issue 5) | Offline-Bauten im Journal und beim Wiederverbinden nachgespielt; Dirty-Marke mit Basisrevision; Hub-Ratenbegrenzung 20/s, Spitze 50; Material-Reservierung bis zur Hub-Antwort, Gemeinschaftsbau erstattet nichts; Nachspielen bildet uids ab (alt → neu). `protocol:1` ist Pflicht. |
| T129 (+Nachtrag) | HubLink über TLS (`tls://…:10000`, SNI); Vertrauensanker ISRG Root X1 als PEM mitgeliefert (`assets/ca/isrg-root-x1.pem`), kein `client_unsafe`. Test zählt nur `welcome` oder Hub-Reject. |
| T133–T135 | Kreaturen im Hub (Revier ≤ 60 m, 10 Hz, Treffer über den Hub), Ponys im Hub (Zutraulichkeit einmal, Füttern, exklusives Reiten, im Spielstand), STAT-Zeilen im Hub-Log. |
| T136–T139 | Ruinenhinweis zielt auf Ruinen mit Fundstück; Modulexport mit Varianten (31 Module); Fernrohr auf dem höchsten Gipfel; Windstein auf dem zweithöchsten. |
| T141 | Gebautes verschieben (eine Hub-Operation `move`, gleiche uid, kein Materialfluss). |
| T140 | Flugdrachen: Rezept 6 Holz / 4 Faser / 2 Harz, Start nur von erhöhtem Grund, Gleitflug, keine Thermik. |
| T130–T132 | Pony-Herden mit Zutraulichkeit, Füttern (1 Flachs), Reiten (7 m/s, Hang > 35° und Wasser > 0,5 m gesperrt, Werkzeuge weggepackt). |
| T127 | Startmenü: **Archipel groß (10 km)** ist vorausgewählt, Klein bleibt wählbar, Zuordnung über den Namen (Metadaten) statt Index. Gemessen: 10000 m / 2711 Zellen, Klein 1100 m / 300, Archipel 2200 m / 598; alter Klein-Spielstand lädt weiter mit 1100 m. |
| T128 | `tools/tower_check.sh`: viergeschossiges Haus mit der Bau-API. Fußböden bei Y 134,50 / 137,75 / 141,00 / 144,25 / 147,50, alle 28 Module `supported`, Spieler steht auf allen vier Decken mit Abweichung 0,000 m. Fand drei echte Hindernisse (T142–T144), der Test wurde nicht angepasst, um sie zu umgehen. |
| T143 | Treppenhaus begehbar: Stufen sind 0,25-m-Platten (Kopffreiheit), Treppenloch endet bei z 1,55, Sicherung `MAX_PUSH` 0,6 m gegen das Durchschieben durch Wände. Zu Fuß Ausstieg auf Y 137,75 / 141,00 / 144,25. |
| T142 | Zielen ins Treppenloch wählt die Ebene des Zielpunkts (Treppe 2 und 3 auf 137,75 / 141,00; vorher 136,50). |
| T144 | Bauen auf einer nicht tragenden Platte wird abgelehnt („Darunter fehlt die Stuetze (Decke ohne Waende)"). |
| T112 (Server) | README im Server-Repo (Voraussetzungen, Start mit und ohne systemd, Mitspieler per Tailscale, Welt umziehen); Unit-Vorlagen mit `@INSTALL_DIR@`; `.env.example` ohne feste IP; `tools/t112_test.py`: ein zweiter Server (anderer Weltname und anderes Passwort, nur `save.json` kopiert) übernimmt Seed 4242, Weltform, 3 Module, nächste uid und die Spielzeit (Abweichung 0,0001 Spielstunden). |

## Absichtlich so entschieden
- **Treppen übereinander laufen gleichsinnig** (Wendeltreppe mit Seitenweg). Gegenläufige Treppen stoßen im 4×4-m-Raum am Ausstieg zusammen. Dünne Stufen gelten für **alle** Treppen, auch im Freien; der Außenblick (`branch_check`) wurde nicht neu gerendert.
- **Statik bleibt unmittelbar (v1):** Bereits Gebautes über einer Platte, die ihre Wände verliert, wird nicht rot (festgelegt durch `tests/run_tests.gd`). T144 verhindert nur das *neue* Bauen darauf. Wer „transitive Auflage" will, braucht ein eigenes Ticket.
- T126 (kleine Welt aus dem Menü nehmen) entfällt, Dennis will sie behalten.

## Bekannte Grenzen (ehrlich)
- Seed 1337 (klein): kein Fernrohr, der Gipfel ist mit 234 m niedriger als die 250 m Mindesthöhe ab dem Start.
- Glitzer auf Schnee schwer sichtbar; Absteigen im Hub kann bis ca. 0,48 m driften; beim Gleitflug einmal ein Ruckler von 171,8 ms im Kachelladen.
- T140: Rezeptstufe „Verwitterter Plan = Stufe 2" ohne zusätzliche Werkbank ist meine Lesart des Tickets; im T76-Test gibt es die Ausnahme Harz.
- Die Hindernis-Fixes T142/T143 sind nur im Test `tower_check` nachgestellt, nicht im Mehrspielerbetrieb.
- Die Sicherung `MAX_PUSH` ist nur über den Wandlauf geprüft; den alten Ketten-Fall (Vollkörper-Treppen übereinander) gibt es seit den dünnen Stufen nicht mehr.

## Betrieb
- **Der laufende Produktions-Hub wurde seit T131 nicht neu gestartet.** Ihm fehlt der Zustand `ride` (T132); harmlos, der Neustart braucht Dennis' OK. Auch der Hub-Stand zu T140 (`glide`, 32 Module inkl. Drachen) ist nur im Repo, falls er davor gestartet wurde. Vor dem Neustart `tools/modules_check.sh` im Client laufen lassen.
- Der Dienst-Unit im System (`/etc/systemd/system/procworld-hub.service`) ist unverändert; nur die Vorlagen im Repo wurden auf `@INSTALL_DIR@` umgestellt.
- Regression: `tools/test.sh` grün nach T143 und nach T144; `tower_check.sh` ohne offene Befunde.

## Prüfskripte (neu oder wichtig)
`tools/tower_check.sh`, `tools/tower_render_check.sh` (Render 87), `tools/start_menu_check.sh` (Render 86), `tools/pony_ride_check.sh`, `tools/glider_check.sh`; alle Skripte laufen über `ToolGuard` (Watchdog beendet hängende Läufe mit Exit 1). Server: `tools/t112_test.py`, `tools/hub_test.sh`.
