# Stand 23.11.2026

Alles ist committet, `tools/test.sh` ist grün (`TESTS OK`). Messzahlen und Einzelheiten stehen je Ticket in `docs/TICKETS.md` (Abschnitte „Bericht“). Dieser Stand ergänzt `docs/stand-22-11-abend.md`. Dennis hat T98–T105 im Spiel abgenommen; **T106 ist gebaut und gemessen, aber noch nicht von Dennis gespielt.**

## Fertig (neunte Spielrunde, T98–T106)

| Ticket | Inhalt | Beleg |
|---|---|---|
| T98 | Weltrand als Küstenstreifen: Deckel am Rand (3 m unter Wasser, 64 m mit höchstens 22° Anstieg, danach steiler), Stufen im Streifen ≤ 1,4 m; man läuft nicht mehr in der Luft, sondern schwimmt hinaus | Test: 8 Richtungen enden schwimmend, Stufe max. 1,40 m (vorher > 6 m); Render `77_world_edge_walk*.png` |
| T99 | Seefläche aus an die Uferlinie geschnittenen Geländedreiecken statt Quad je Zelle | 50 Uferpunkte: Wasser 0,000 m über Gelände (vorher bis 35 m); Render `78_lake_edge_*.png` |
| T101 | Handmodell mit Tiefen-Shader an der Kamera, nie im Fels | 84,6°-Flanke: 15 243 Pixel gegen 0 vorher (frei 15 247); `tools/hand_wall_check.sh` |
| T102 | Minimap-Spielerpunkt als Live-Overlay, Kartenbild gedrosselt (1 s) aufgefrischt | Test: 15,2 m Weg = 5,29 px; Echtbild `81_map_live.png` |
| T100 | Gegner-Angriff: Ausholen 0,5 s (Neigung 0,5 rad), Schlag, Erholen; Treffer nur nach Vorwarnung, Spielertreffer bricht ab | Test: Vorwarnung 0,52 s, kein Treffer ohne Ausholen; Render `79_creature_attack.png` |
| T103 | Gerundete Gipfel (`peak_round`: glatteres Gratrauschen, Kuppenprofil, kleinere Schroffzonen) | Standard-Seed: Fläche > 55° in Hochlagen 89,8 % → 39,2 % (−56 %), Gipfelkrümmung 2,86 → 0,72 /m, Wanderbarkeit gleich; Renders `80_peaks_*.png` |
| T104 | Sonderstoffe (Harz, Honig, Pilz, Eiskristall) als eigene Zeile im HUD und Panel, nur mit Bestand | Test bei 1120 × 720; Render `81_hud_specials.png` |
| T105 | Boot: echte Ruder, **Shift+E** nimmt auf, **E** steigt ein, **Tab → Gepäck → „Ins Wasser setzen“**; getragenes Boot im Spielstand | Test + echte Tasten (`tools/boat_oars_check.sh`); Renders `82_boat_*.png` |
| T106 | Module **Decke** und **Decke mit Treppenloch** (2 × 2 m); Statik „braucht Wände darunter“ | Decke sitzt exakt auf Wandoberkante; Treppe hinauf in 0,6 s auf y = Plattenoberkante; Render `83_two_floors*.png` |

## Grenzen (bewusst oder gemessen)

- **Spielstände:** T98 (Küstenstreifen) ist **nicht versioniert**; alte Stände bekommen ihn ebenfalls, Bauten dicht am Rand könnten im Wasser stehen. T103 ist versioniert (`peak_round`, fehlendes Feld = 0, spitzes Gelände wie vorher).
- **Meeresanteil** steigt durch den Randstreifen von 22 % auf 25,5 %; der höchste Punkt der Standardwelt sinkt von 240 auf 217 m (lag am Rand und wurde angeschnitten, durch T103 jetzt 220 m).
- **T103 wirkt seed-abhängig:** nur der Standard-Seed erfüllt „−30 %“ (−56 %); Seed 7: −12 %, 42: −22 %, 9001: −18 % (viel Schroffzone, bleibt häufiger als gewünscht).
- **Lazy-Welten (≥ 3000 m):** bei T98 gilt nur der Deckel, nicht die 1,4-m-Stufenbegrenzung (kachelweise nicht machbar); weiter keine Binnenseen (T99 gilt nur für Welten mit Seenkarte).
- **Gegner (T100):** nur Körperneigung, keine Armanimation (starres Klotzmodell). Der Nachschwung nach dem Treffer (0,12 s) ist eine Bewegung nach dem Schaden.
- **Boot (T105):** Ruder starr (keine Schlaganimation); ein getragenes Boot ist im Spiel nicht sichtbar.
- **Decke (T106):** in einem einzelnen 4-m-Raum bleibt vor der ersten Stufe kein Platz (man betritt die Treppe von der Seite); Loch sitzt fest bei z −0,4..1,6 und dreht nur mit der Ausrichtung; Treppe muss mit Ursprung in der Raummitte stehen. Die Plattenkante lag zuerst genau einen Spielerradius vor dem Stufenwechsel und blockierte (je nach Rundung): Loch um 0,1 m verschoben.
- **T101:** Das Handmodell kann jetzt durch eine Wand ragen, die es sonst verdeckt hätte; an Bauten/Ruinenwänden nicht gesondert geprüft.
- **Sonderstoff-Symbole (T104)** sind kleine Kugeln, nur über die Farbe zu unterscheiden.
- **Test-Anpassungen durch geändertes Gelände** (Vegetationszahlen, Ernte-Isolation in der Ebene, Steilwand-Test jetzt außerhalb von Seen und mit richtiger Blickrichtung, ebene Stelle für den Zieltest): ein echter Fehler im Steilwand-Test (falsches Vorzeichen bei Wänden in z-Richtung) wurde dabei behoben; am Spielverhalten ändert das nichts.
- Weiter wie am Abend: llvmpipe-Bildzeiten streuen, WAV-Hörprobe des Rudergeräuschs nicht gehört, Kachelmodus +50–70 Draw-Calls.

## Offen (nicht getestet / nicht gebaut)

- **Dennis‘ Abnahme von T106** im Spiel (Haus mit zwei Ebenen, Treppe, Loch); Rückmeldung zur Lochlage und zur Treppenführung steht aus.
- **Decken als Hotbar-/Panel-Eintrag:** sie stehen am Ende der Rezeptliste (Stufe 1), nicht auf einem Hotbarplatz; ob das reicht, ist ungeprüft.
- Alle Punkte der Abendliste, die weiter offen sind: Reisen über mehrere Kilometer in der echten Szene, Karte/Kompass in der 10-km-Welt, Binnenseen und Randschürze für Lazy-Welten, Wildtiere kachelweise.
- Vorschläge, noch ohne Ticket: Ruderschlag-Animation am Boot; sichtbares getragenes Boot; Treppenloch als einstellbare Lage; Versionierung des Küstenstreifens (T98) für alte Spielstände.

## Reihenfolge für Multiplayer

Unverändert gegenüber `docs/stand-22-11-abend.md`. Eine Ergänzung aus dieser Runde: **Geländeänderungen brechen Spielstände und damit die Synchronisation** (T98 war nicht versioniert). Vor T2 sollte jede weitere Änderung an `h_at`, am Rand oder an den Seen entweder ein Versionsfeld im Spielstand bekommen (wie `ridge_soft`, `peak_round`) oder unterbleiben. Das getragene Boot (`carried_boat`) und die zwei Decken-Module sind Spielstand-Zustand ohne Erbauer-ID und müssten bei T3 mit abgebildet werden.

---

# Nachtrag: Multiplayer Stufe 1 und 2 (T107–T120)

Zwei Repos: das Spiel (`/root/Projekte/procworld`) und der Server (`/root/Projekte/procworld-server`, nur Python-Standardbibliothek). Bauform und Einzelheiten:
`docs/multiplayer-stufe1.md`, `docs/multiplayer-stufe2.md` (jeweils mit einem „Stand"-Abschnitt je Ticket). Der Review-Brief steht in `docs/REVIEW-BRIEF.md`.

## Fertig

| Ticket | Inhalt | Beleg |
|---|---|---|
| T107 | Welt-Server (HTTP, Port 8765): Spielstand und Sperre je Welt, `history/`, systemd-Unit | `tools/world_server_test.sh` (24 Prüfungen, jetzt mit `If-Match`) |
| T108 | Client Stufe 1: „Mit Welt verbinden" im Menü, `--join`, Upload bei F5/Beenden, Sperre | `tools/join_check.sh` (31 Prüfungen), Render `84_join_menu` |
| T109 | Hub (TCP, JSON-Zeilen, Port 8766): Anwesenheit, Positionen, Chat, Module, Spielzeit; schreibt `save.json` im Stufe-1-Format | `procworld-server/tools/hub_test.sh` |
| T110/T111 | Client Stufe 2: `HubLink`, Mitspieler-Figuren mit Namensschild, Chat (T), Bauen über den Hub, offline/Wiederverbinden; Ende-zu-Ende zu zweit | `tools/mp_check.sh` (`MP OK`, 11 Messwerte, ~104 s), Render `85_multiplayer_zwei_spieler` |
| T110-Nachtrag | Sichtbarkeit über Farbpixel (Bild mit/ohne Figur), Gegenprobe versenkte Figur, `MP_HIDE=1` muss rot werden; Render auf ebenem Grund (14,2°) | `mp_check.sh` |
| T113 | Netz-Lesen im eigenen Thread, unabhängig von der Bildrate | `tools/net_rate_check.sh` (5 fps + 1,5-s-Pause: nichts verloren/doppelt, Netz ≤ 3 ms, angewendet Median 140–170 ms) |
| T114 | Eine Wahrheit je Welt: `lease.json`, der Hub hält die Stufe-1-Sperre, Hash-Prüfung vor jedem Schreiben | `cross_write_test.py` |
| T115 | Verbinden bietet nur die Datei dieser Welt an (Seed/Weltform geprüft), Dirty-Marke bei jedem Speichern, Datei je Server und Welt | `join_check.sh` |
| T116 | `rev` je Welt, `If-Match`, `renew` ohne Token = 410, `history/` zeitbasiert ausgedünnt | `rev_test.py`, `join_check.sh` |
| T117 | Zellschlüssel vom Client, `replace` atomar, Statik (`wall_below`), Feldtypen, Eigentum `name#kurzid`, Gemeinschaftsbau; `modules.json` aus dem Spiel | `t117_test.py` (~35 Prüfungen), `mp_check.sh` (Ersetzen bei A und B) |
| T117-Nachtrag | `hub_test.py` prüft verschiedene Module gleicher Art auf einer Zelle: `wall` gegen `stonewall` rot 0 → ein ok; rot 0 gegen rot 2 → ein ok; rot 0 und rot 1 → beide ok | `hub_test.sh` |
| T118 | `pending_ops`: bestätigte Module überleben einen Konflikt (erneut angewandt, bei Kollision Rückzug mit Materialrückgabe); Ticker und Speichern gehärtet (Fehlerzähler, nach 3 Fehlern keine neuen Joins) | `t118_test.py`, `tools/retract_check.sh` |
| T119 | Hub-Identität am Token (`owner: "hub"`), Name „Hub" reserviert, `/meta` liefert `hub: true`, Menümeldung „über Mitspielen verbinden" | `t119_test.py`, `tools/hub_world_check.sh` |
| T120 | Fehlt `cell`, rechnet der Hub den Schlüssel selbst (Versionsversatz); ungültiges `cell` bleibt ein Fehler | `t117_test.py`, `tools/cell_key_check.sh` (64 Fälle, Spiel == Hub, auch Rundungskanten) |

Tests im Server-Repo: `tools/hub_test.sh`, `cross_write_test.py`, `rev_test.py`, `t117_test.py`, `t118_test.py`, `t119_test.py` (alle starten eigene Dienste auf Wegwerf-Daten, Welt testwelt/test).

## Betrieb (wichtig vor dem Spielen mit Mitspielern)

- **Beide Dienste neu starten** (`server.py` und `hub.py`), sobald sich der Server-Code ändert. `modules.json` muss im Server-Verzeichnis liegen. Ändert sich ein Rezept im Spiel:
  `godot --headless --path . --script res://tools/export_modules.gd -- <pfad>/modules.json`, Datei ins Server-Repo, Hub neu starten.
- **Alte Clients ohne `If-Match` bekommen beim Hochladen 428** (T116); Clients ohne `cell` gehen dank T120 weiter.
- **Eine Welt nie zugleich in Stufe 1 und im Hub spielen:** solange der Hub läuft, hält er die Sperre (T114/T119). `tools/join_check.sh` deshalb gegen einen eigenen Server fahren
  (`PROCWORLD_URL=http://127.0.0.1:<port>`), nicht gegen die Welt, die der Hub hält.
- Nach hartem Abbruch des Hubs wartet ein neuer Hub bis zu 60 s auf die alte Sperre (neues Token), danach geht es; `systemctl stop` gibt sie sofort frei.

## Grenzen (bewusst oder gemessen)

- **Latenz am Bild-Client:** angewendet wird im Hauptthread, also frühestens im nächsten Bild; bei 5 fps (200 ms) sind 150 ms nicht für jede Nachricht möglich. Netzlaufzeit selbst: ~1–5 ms (Loopback gemessen, nicht über Tailscale).
- **Laufzeit von `mp_check.sh`:** 102–104 s bei einer Grenze von 120 s (T111). Bei gleichzeitiger fremder CPU-Last (ein parallel laufendes `tests/run_tests.gd`) riss ein Lauf die Zeitgrenze; kein Fehler im Code, aber wenig Luft.
- **Test-Umgebung:** alles lief auf 127.0.0.1 mit Software-Rendering (llvmpipe), die Hub-Läufe gegen Wegwerf-Daten. Nicht gemessen: echtes Netz (Tailscale), echte Grafikhardware, mehr als zwei Clients im Spiel.
- **Statik:** nur `needs: wall_below`, beim Setzen und nach `replace`. Der Abriss einer tragenden Wand bleibt wie im Spiel erlaubt. Mit den echten Rezepten lässt sich „replace lässt die Decke schweben" nicht auslösen (Tür/Fenster sind Wandmodule); der Test nimmt dafür eine Testliste mit einem Ersatzmodul ohne Wand-Art.
- **Zellschlüssel:** `rot % 2` gilt nur bei Wänden (bei Böden würde sonst dieselbe Zelle mit anderer Drehung zweimal belegbar); das weicht vom Wortlaut von T117 ab. Altstände ohne `cell` blockieren im Hub nichts (der Client prüft lokal).
- **Eigentum:** die Kurzkennung liegt in `user://join.cfg`, nicht im Spielstand. Gehen die Datei oder der Rechner verloren, sind eigene Module nicht mehr abreißbar. Clients ohne Kennung bekommen eine Sitzungskennung (`s…`).
- **Kreaturen, Inventar, Karte, Wetter** sind nicht synchronisiert (wie in `docs/multiplayer-stufe2.md` entschieden); Stufe 3 ist nicht begonnen.
- **Offline-Spiel im Hub:** lokale Bauten der Offline-Zeit gehen beim Wiederverbinden verloren (Hinweis im HUD, nicht im Menü).
- T118 ersetzt das Verhalten aus T114: bei abweichender `save.json` wird jetzt **zusammengeführt**, nicht verworfen; kollidierende Operationen werden zurückgenommen.

## Offen

- **Dennis' Abnahme von T114–T120** (er prüft T119 gerade), insbesondere im Betrieb auf 100.73.221.90 mit echten Mitspielern über Tailscale.
- Noch nicht geprüft: lange Sitzungen (Speicher des Hubs, Größe von `save.json`), drei und mehr gleichzeitige Spieler im Spiel (der Test fährt zwei Godot-Clients plus zwei Hilfsspieler), Verhalten bei Paketverlust/Verbindungsabbruch mitten in einem `replace`.
- Der `reconnect`-Pfad verwirft lokale Offline-Bauten ohne Rückfrage (siehe Grenzen).
- Vorschläge, noch ohne Ticket: Hinweis „lokale Bauten gehen verloren" vor dem Wiederverbinden im Menü; Hub-Metriken (Spieler, Module, Speicherfehler) auf `/health`; Zellschlüssel für Altmodule beim Laden nachrechnen.
