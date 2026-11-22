# Stand 22.11.2026, Abend

Alles ist committet, `tools/test.sh` ist grün (`TESTS OK`). Messzahlen und Einzelheiten stehen je Ticket in `docs/TICKETS.md` (Abschnitte „Bericht“). Dieser Stand ergänzt `docs/stand-22-11.md` (Vormittag).

## Fertig (Abend)

| Ticket | Inhalt | Beleg |
|---|---|---|
| T92 | Rezept-Panel: 90 % × 80 % des Fensters, 3 Stufenspalten mit vertikalem Scrollen, Boot erreichbar und wählbar | Test bei 1120×720 und 1280×720, `tools/panel_layout_check.sh` |
| T90 | Rudergeräusch im Takt (1,8 Schläge/s), Wiegen ±3 cm, Kamera bleibt 1,3 m | Test, `tools/boat_check.sh`, WAV in `renders/sounds/row_*.wav` |
| T87 | Gelände in 25 Kacheln mit 3 LOD-Stufen und Rock gegen Nähte | `tools/chunk_check.sh`: Optik Luma-Abweichung ≤ 0,0001 |
| T88 | Weltgröße als Parameter; Presets `klein`, `archipel` (2,2 km, 8 Landmassen), Menüauswahl und `--world`; schnellere Generierung (Seenfüllung, `ParScatter`, Blumen im Hintergrund) | Ladezeit Archipel 24 s → 6–8 s, Ergebnisse bitgleich |
| T93.1 | Stabile Ernte-Schlüssel (Art + Position), Spielstand speichert `regrow_keys`, alte Stände laden weiter | Test: 50 Knoten, 0 Kollisionen |
| T93.2 | Vegetation und Blumen kachelweise nach Spielerposition (Laden 800 m, Entladen 950 m) | Vereinigung aller Kacheln = Gesamtaufbau, bitgleich; Optik 0,0000 |
| T93.3 | Lazy-Höhenfeld ab 3000 m, Geländekacheln nach Kameraabstand, Preset `archipel_gross` (10 km) | `World.load_ms` 6,5–7,0 s, 94 MB |
| T95 | Speichern/Laden in der 10-km-Welt, Erntezustand in nicht geladenen Kacheln | Test + `tools/save_load_check.sh`: Laden 6,0 s, Position 0,000 m |
| T94 | Wackelprüfung im `harvest_check` misst die Neigung statt Pixel, mit Gegenprobe | `harvest_check` Exit 0 |

## Grenzen (bewusst oder gemessen)

- **Lazy-Welten (≥ 3000 m):** keine Binnenseen, keine Randschürze am Weltrand; Meeresspiegel und Gipfelhöhe sind Stichproben-Schätzungen (Wasserstand 0,03 m daneben).
- **Wildtiere** erscheinen in großen Welten nur in einem 1,5-km-Fenster um den Spieler (Neuaufbau ab 700 m); im Kachelmodus fehlt ihnen die Baumnähe („Wald“) als Kriterium.
- **Zusatzstoffe (Harz, Pilz)** hängen seit T93.1 am Schlüssel-Hash statt an der ID: gleiche Häufigkeit, andere Knoten als in Spielständen davor. Die Ernte-Zustände selbst bleiben erhalten.
- **Floating Origin nicht gebaut:** kamerarelativer Fehler 0,20 mm bei 5 km, 1,56 mm bei 50 km (Grenze 10 mm); nötig erst jenseits ~260 km.
- Kachelmodus kostet 50–70 Draw-Calls mehr (spart dafür Dreiecke im Bild); Kachelerzeugung ~0,35 s je Kachel auf einem Thread.
- Die ersten Bilder rendert llvmpipe in 7–15 s; das ist Software-Rendering, kein Ladevorgang. Bildzeiten auf llvmpipe streuen stark.
- Die **WAV-Hörprobe** des Rudergeräuschs wurde nicht gehört (nur gemessen: 0,30 s, Spitze 0,50).

## Offen (nicht getestet / nicht gebaut)

- Reisen über mehrere Kilometer am Stück in der echten Szene; Ruckeln beim Nachladen auf einer echten Grafikkarte.
- Karte/Minimap und Kompass in der 10-km-Welt.
- Boot und Jahreszeit im Spielstand der 10-km-Welt (laufen über unveränderten Code, kein eigener Test).
- Setzen des Boots im Wasser per Mausklick im Baumodus (T92 belegt Auswählen; Setzen über T74).
- Kompass-HUD ragt oben ins Rezept-Panel.
- Binnenseen und Randschürze für Lazy-Welten (bräuchte kachelweise Hydrologie).
- Vorschläge, noch ohne Ticket: Wildtiere kachelweise statt Fenster; Kachelerzeugung mit weniger Draw-Calls (Kacheln zusammenlegen).

## Reihenfolge für Multiplayer

Grundlage ist `docs/multiplayer.md` (vertrauenswürdiger Client, Stufen T1–T5). Was diese Sitzung dafür vorbereitet hat und was zuerst fällig ist:

1. **T1 gemeinsame Welt, abwechselnd.** Voraussetzung ist erfüllt: Spielstand versioniert, Weltform steckt im Spielstand (`adopt_gen`), Erntezustand ist an stabile Schlüssel gebunden und überlebt Entladen/Laden. Der Server hält nur die Datei.
2. **Zeit/Jahreszeit als Server-Größe** (vor jedem Gleichzeitig-Spiel): heute aus Seed + Spielzeit abgeleitet, berührt Spielstand, Bett, Bienenkorb, Kreaturen.
3. **T2 nur Positionen** (10–15 Hz) auf der Netzwerkschicht, noch keine Regeln. Dazu ein Chat (1–2 Tage). Die kachelweise Vegetation ist pro Client deterministisch und braucht keine Übertragung.
4. **T3 Module mit Erbauer-ID.** `Builder`-Zustand und Spielstand tragen schon Position/Ausrichtung/uid; Erbauer-ID und „erster gewinnt“ fehlen.
5. **Ernteknoten teilen:** Nachwachs-Zustand über den stabilen Schlüssel synchronisieren (Schlüssel sind clientunabhängig); erst nach T3, weil er Server-Zeit voraussetzt.
6. **T4 Türschlösser, T5 Handel**, danach Kreaturen/Tiere server-autoritativ (Wildtierfenster und Kreaturen sind heute rein clientseitig).

Nicht vor T2 anfassen: weitere Tech-Zweige, die den Spielstand verändern (jede Änderung bricht die Synchronisation erneut).
