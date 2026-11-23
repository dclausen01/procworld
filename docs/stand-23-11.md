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
