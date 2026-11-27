# Multiplayer Stufe 2 — gleichzeitig spielen (Umsetzung, 23.11.2026)

Entscheidung Dennis: nach Stufe 1 sofort Stufe 2, weil er sie mit mehreren
Mitspielern testen will. Grundlage: `docs/multiplayer.md` (vertrauenswürdiger
Client, Positionen 10–15 Hz, Chat, Module mit Erbauer-ID, Ideen A+B).

## Was Stufe 2 ändert

Stufe 1 war ein **Dateispeicher mit Sperre** — nie zwei gleichzeitig.
Stufe 2 braucht einen **laufenden Hub**: Anwesenheit, Positionen, Chat, Module.

**Der Hub wird zur Autorität über die Module.** Das ist die eine große Änderung:
- Der Hub hält Seed, Weltparameter, Spielzeit und die **Liste der Module**
  (jedes mit Erbauer-ID).
- Clients schicken „ich habe Modul X gesetzt/entfernt"; der Hub prüft (nur
  eigener Abriss, Zelle frei) und schickt das Ergebnis an alle.
- Der Hub schreibt den Spielstand fort (`data/<welt>/save.json`, wie Stufe 1).
- **Inventar bleibt lokal** — jeder verwaltet seine Rohstoffe selbst, wie
  entschieden. Getauscht wird über den Handel (später).

Damit gibt es keine zwei Wahrheiten mehr: bei aktiver Verbindung ist der Hub
maßgeblich, der lokale Spielstand dient dem Einzelspiel und als Rückfall.

## Transport: TCP mit JSON-Zeilen

Kein WebSocket, kein HTTP-Polling. Godot kann `StreamPeerTCP` von Haus aus, und
der Python-Standardbibliothek reicht `socketserver`. Jede Nachricht ist eine Zeile
JSON, Ende `\n`. Das ist in beiden Sprachen je etwa 30 Zeilen Code und ich kann
es headless mit zwei Clients prüfen.

**Ports:** 8765 HTTP (Stufe 1, Sperre/Save), **8766 Hub** (Realtime).

## Nachrichten (Hub)

| Richtung | Typ | Inhalt |
|---|---|---|
| C→H | `join` | Name, Welt, Passwort, Client-Version |
| H→C | `welcome` | Spieler-ID, Seed, Weltparameter, Spielzeit, alle Module, Mitspieler |
| H→C | `players` | Anwesenheit (Name, ID, Farbe) bei Beitritt/Austritt |
| C→H | `pos` | Position, Blickrichtung, Zustand (läuft/schwimmt/sitzt) — 10 Hz |
| H→C | `pos` | dasselbe für alle anderen, gebündelt |
| C→H | `module` | setzen/entfernen, Typ, Zelle, Ausrichtung |
| H→C | `module` | bestätigt oder abgelehnt (`reason`) + Erbauer |
| C→H | `chat` | Text, höchstens 200 Zeichen |
| H→C | `chat` | Name, Text, Zeit |
| H→C | `time` | Spielzeit 1 Hz (damit alle dieselbe Uhr haben) |

**Kein Betrugsschutz** (entschieden: Freunde/Familie/Unterricht). Geprüft wird
nur, was das Spiel kaputt machen würde: Abriss fremder Module, Doppelbelegung
einer Zelle, Unsinn im Feld.

## Kreaturen

Bleiben **lokal** (Entscheidung aus `docs/multiplayer.md`). Zwei Spieler sehen
dieselbe Kreatur an verschiedenen Stellen — bekannte Grenze, kein Fehler.
Revier-Gating und Server-Tick sind Stufe 3.

## Grenzen dieser Stufe
- **Kein** gemeinsames Inventar, **kein** Handel, **keine** Kreaturen-Sync.
- Chat ohne Verlauf (letzte 6 Zeilen, wie entschieden).
- Wer die Verbindung verliert, spielt lokal weiter; beim Wiederverbinden wird
  der Hub-Stand übernommen; lokale Bauten dieser Zeit werden seit T121 nachgespielt (siehe unten).

## Stand T109–T111 (23.11.2026)

**Hub** (`/root/Projekte/procworld-server/hub.py`, Unit `deploy/procworld-hub.service`, Port 8766, `PW_HUB_PORT`):
Nachrichten wie oben, dazu `reject` (Beitritt abgelehnt, mit Grund), `error`, `ping`/`pong`. `join` darf bei einer
noch leeren Welt `create {seed, gen}` mitschicken. `module`: `place` (optional `replaces` = Tür ersetzt Wand, atomar),
`remove`, `set` (Tür offen, Wachs, Honig); Antwort geht an alle, eine Ablehnung nur an den Absender (`rid` wird
zurückgegeben). Erbauer = Spielername (`by` im Modul, steht auch im Spielstand). Positionen werden mit 20 Hz gebündelt.
Der Stand wird 2 s nach der letzten Änderung und nach dem letzten Austritt als `save.json` (Stufe-1-Format) geschrieben.

**Bekannte Grenzen**
- Der Hub kennt Stufe 1 nur über `lease.json`: ist eine Sperre aktiv und keiner im Hub, lehnt er ab. Umgekehrt weiß der
  HTTP-Dienst nichts vom Hub — **eine Welt nie gleichzeitig mit Stufe 1 und Hub spielen.**
- „Zelle belegt" heißt: gleiches Modul, gleiche Drehung, Abstand < 5 cm. Überlappungen anderer Art prüft weiter der Client.
- Kein Betrugsschutz (wie entschieden).

**Client**: `--hub [host:port]` (ohne Wert: Host aus `--join`, Port 8766) mit `--join-welt/--join-pw/--join-name`, im Menü das
Häkchen „Gleichzeitig spielen (Hub)". `HubLink` (TCP), `RemotePlayers` (Figuren + Namensschilder), `ChatBox` (T, Enter, Esc).
Bauen geht mit Hub über Anfragen (`Builder.net_*`), gesetzt wird bei der Bestätigung; offline wird lokal gebaut und beim
Wiederverbinden verworfen. Spielerstand (Inventar, Position) liegt lokal in `user://welt_<welt>.json`.

**Tests** (`tools/mp_check.sh`: eigener Hub auf 127.0.0.1:18766 mit Wegwerf-Daten, Welt testwelt/test): zwei Clients (A ohne
Bildschirm, B mit Bild), zwei Hilfsspieler, Hub-Ausfall und Wiederverbinden mitten im Lauf; Render `85_multiplayer_zwei_spieler`.
Server-Seite: `tools/hub_test.sh` im Server-Repo.

## Stand T113 und T110-Nachtrag (23.11.2026)
- **T113:** `HubLink` liest und schreibt in einem eigenen Thread; der Hauptthread holt in `_process` ab (`_rx_ms` = Ankunft am Socket).
  `tools/net_rate_check.sh`: ein Client mit 5 fps und einer absichtlichen 1,5-s-Pause, 20 Module + 20 Chatzeilen von einem Hilfsspieler.
  Ergebnis: nichts verloren oder doppelt; Netz max ~3 ms; Absenden → angewendet bei 5 fps Median 140–170 ms, Max < 300 ms;
  während der Pause angekommene Module sind direkt danach da. Die 150 ms des Tickets sind bei 200-ms-Bildern nicht für jede
  Nachricht möglich (Anwenden geschieht im Hauptthread, also frühestens im nächsten Bild).
- **T110-Nachtrag:** `mp_check.gd` zählt Farbpixel je Figur (Bild mit allen Figuren aus gegen Bild mit nur dieser Figur, größte
  zusammenhängende Fläche ≥ 300 px, Farbton passend), Gegenprobe mit 8 m im Boden versenkter Figur (0 Pixel), und
  `MP_HIDE=1 tools/mp_check.sh` versenkt Cleo absichtlich: der Lauf wird rot. Render und Hilfsspieler stehen auf ebenem Grund
  (größte Neigung im 24-m-Quadrat 14,2°).

## Stand T114 (23.11.2026) — eine Wahrheit je Welt
- `lease.json` ist die einzige Sperr-Wahrheit; Hub und HTTP-Dienst lesen sie bei jedem Zugriff und schreiben unter `flock`.
- Der Hub hält die Sperre `name = "Hub"` (60 s, alle 15 s erneuert, beim Beenden freigegeben, nach einem Absturz läuft sie ab).
  `POST /lease` → 409 „Welt läuft im Hub – bitte über Mitspielen verbinden"; `GET /save` bleibt erlaubt.
- Hub liest `save.json` beim Übergang 0 → 1 Spieler neu (Hash-Vergleich) und prüft den Hash vor **jedem** Schreiben: weicht er ab,
  wird nicht überschrieben, `FREMDER SCHREIBZUGRIFF` im Log, Stand neu geladen und per `resync` an die Clients geschickt.
- Test: `procworld-server/tools/cross_write_test.py` (13 Prüfungen). **Beide Dienste müssen neu gestartet werden** (`server.py` und `hub.py`).

## Stand T117 (23.11.2026) — Belegung, Ersetzen, Feldtypen, Eigentum
- **Modulliste:** `modules.json` (im Server-Repo) wird vom Spiel erzeugt: `godot --headless --path . --script res://tools/export_modules.gd -- <pfad>`.
  Der Hub lädt sie beim Start (`PW_MODULES` überschreibt den Pfad) und kennt daraus `id`, Art, Höhe, Grundfläche, `needs`, `replaces`, `leaf`, `produces`.
  **Ändert sich ein Rezept im Spiel, muss die Datei neu erzeugt und der Hub neu gestartet werden.**
- **Belegung:** Der Client schickt `cell` (`Builder.cell_key`: Art + Zelle in 0,5 m/0,25 m + Drehung mod 2); der Hub lehnt gleiche Schlüssel ab. Die Drehung
  gehört nur bei Wänden dazu (rot 0 und 2 teilen sich eine Kante); bei Böden und Freistehendem zählt sie nicht, damit sich zwei Böden in derselben Zelle
  auch bei verschiedener Drehung ausschließen. Altstände ohne `cell` blockieren nichts (das prüft weiter der Client lokal).
- **Ersetzen** ist eine Nachricht `{op:"replace", uid, id, cell}`: Erbauer, Ziel, `replaces`-Liste, Belegung und Statik werden atomar geprüft; das neue Modul
  übernimmt Stelle und Drehung des alten und bekommt eine neue uid. Der Client wendet `remove` + `place` aus einer Bestätigung an.
- **Statik:** `needs: wall_below` wird wie im Spiel geprüft (Wand, Oberkante an der Plattenunterseite ±0,1 m, Grundflächen berühren sich) — beim Setzen und
  nach einem Ersetzen für **alle** Decken. Abriss einer tragenden Wand bleibt wie im Spiel erlaubt (die Decke wird rot markiert), der Hub verbietet ihn nicht.
- **Feldtypen:** `open` nur bool und nur bei Modulen mit Tuerblatt, `wax`/`honey` nur Zahl 0..1000 und nur bei Bienenkörben, `id` aus der Liste (Fahrzeuge zählen
  nicht), `rot` 0..3, `pos` drei Zahlen; sonst `refuse` mit Grund (`Ungueltig: …`).
- **Eigentum:** Erbauer = `name#kurzid`; die Kurzkennung (8 Hex) erzeugt der Client beim ersten Verbinden und behält sie in `user://join.cfg` (nicht im Spielstand —
  sie gehört dem Spieler, nicht der Welt). Ohne Kennung bekommt der Hub eine Sitzungskennung `s…`: solche Module kann nach dem Neustart niemand (auch nicht der
  Spieler selbst) abreißen. Gleiche Anzeigenamen werden als „Name (2)" unterscheidbar; dieselbe Kennung zweimal gleichzeitig wird abgelehnt.
  Module **ohne** `by` (Stufe-1-Altstand) sind Gemeinschaftsbau: jeder darf sie abreißen, das HUD meldet „Gemeinschaftsbau abgerissen".
- **Tests:** `procworld-server/tools/t117_test.py` (35 Prüfungen, u. a. zwei Sockets im selben Takt → genau ein OK; Statik nach replace mit einer Testliste, in der
  das Ersatzmodul keine Wand ist), `tools/mp_check.sh` (A ersetzt eine Wand durch einen Türrahmen, B sieht es). Beide Dienste neu starten; `modules.json` muss im
  Server-Verzeichnis liegen.

## Stand T118 (23.11.2026) — pending_ops und Ticker-Härtung
- **pending_ops:** Der Hub merkt sich jede bestätigte Modul-Operation bis zum nächsten Schreiben. Weicht `save.json` dann ab (`FREMDER SCHREIBZUGRIFF`), wird
  neu geladen, die Operationen laufen mit denselben Prüfungen (`HubWorld.apply_op`, `replay=True`) erneut über den fremden Stand, dann wird geschrieben (die fremde
  Fassung bleibt in `history/`) und `resync` an alle geschickt. **Das ersetzt das Verhalten aus T114** („nicht überschreiben, nur neu laden"): jetzt wird zusammengeführt.
  Kollidiert eine Operation (z. B. dieselbe Zelle), geht an den Erbauer `{ok:false, retracted:true, uid, reason}` — der Client nimmt das Modul zurück und
  bekommt das Material ins lokale Inventar; erst danach kommt `resync`. Fehlt das Ziel von `remove`/`set`, gilt es als erledigt. Ist `save.json` unlesbar, bleibt der
  Hub-Stand im Speicher und es wird nicht überschrieben (Fehler im Log, neuer Versuch nach 5 s).
- **Speichern gehärtet:** Fehler in `save()` beenden den Timer-Thread nicht mehr; geloggt, Stand bleibt im Speicher, Wiederholung nach 5 s.
- **Ticker:** der ganze Schleifenrumpf in `try/except Exception` (Zähler, Log der ersten 3 und jedes 100. Fehlers); Fehler in `ensure_lease()` werden gezählt, nach 3 in Folge
  laute Warnung (`WARNUNG … KEINE neuen Joins mehr`) und Joins werden abgelehnt, bis die Sperre wieder geschrieben werden kann (`PW_LEASE_REFRESH` kürzt das Intervall für Tests).
- **Tests:** `procworld-server/tools/t118_test.py` (14 Prüfungen: Annas Modul + fremder Stand beide enthalten, Kollision mit Rückzug, Ticker lebt trotz erzwungenem
  `atomic_write`-Fehler — `lease.json` wird zum Verzeichnis), `tools/retract_check.sh` (Client: Rückzug mit Materialrückgabe), `cross_write_test.py` angepasst.

## Stand T119 (23.11.2026) — Hub-Identität am Token
- Der Hub erkennt **seine** Sperre am Token (`ensure_lease`, `join`, `release_lease`), nicht am Namen. Seine Sperre trägt `owner: "hub"`. Ein zweiter Hub auf denselben Daten
  bekommt keine eigene Sperre (Token bleibt unverändert) und lehnt Joins mit „Welt ist belegt: sie läuft schon in einem anderen Hub" ab; gibt der erste Hub die Sperre
  beim Beenden frei, übernimmt der zweite sie.
- `server.py`: `POST /lease` lehnt den Namen „Hub" (in jeder Schreibweise) mit 400 ab; der 409-Text hängt am Feld `owner`, nicht am Namen. `GET /meta` liefert `hub: true`,
  wenn der Hub die Welt hält.
- Menü: statt „Welt ist besetzt: Hub spielt (noch 1 Min.)" jetzt „Welt läuft im Hub - ueber Mitspielen verbinden (Haekchen 'Gleichzeitig spielen')." ohne Minutenzahl.
- Der Hub schreibt `meta.json` bei jedem Speichern fort (`zuletzt_von = "Hub"`, `zuletzt_zeit`, `rev`).
- **Folge, bewusst:** Nach einem harten Abbruch des Hubs (kill -9, Absturz) hat ein neu gestarteter Hub ein neues Token und wartet, bis die alte Sperre abläuft
  (höchstens 60 s, `LEASE_TTL_S`); in der Zeit lehnt er Joins mit der Restzeit ab. Ein sauberes Beenden (SIGTERM, systemd stop) gibt die Sperre sofort frei.
- Tests: `procworld-server/tools/t119_test.py` (13 Prüfungen), `tools/hub_world_check.sh` (Stufe-1-Client gegen Hub-Welt: Meldung enthält „Mitspielen", keine Zahl).
  Die Test-Hubs warten jetzt auf den Port (`wait_listening`) statt fest zu schlafen — unter Last starteten sie sonst zu langsam.

## Stand T117-Nachtrag und T120 (23.11.2026)
- `hub_test.py` prüft jetzt den Fall aus dem Review: `wall` gegen `stonewall` auf derselben Zelle (rot 0, selber Takt) → genau ein ok; `wall` rot 0 gegen rot 2 → genau ein ok;
  `wall` rot 0 gegen rot 1 → beide ok (verschiedene Schlüssel). Die Ids sind die echten aus `modules.json` (`wall`, `stonewall`), nicht `wall_wood`/`wall_stone`.
- **T120:** Fehlt `cell`, bildet der Hub den Schlüssel selbst (`hub.cell_key`: Art aus `modules.json`, Zelle in 0,5/0,25 m, Drehung mod 2 nur bei Wänden, Rundung „halbe Werte weg von Null" wie GDScript
  `roundi`); bei `replace` aus Stelle und Drehung des alten Moduls. Ein vorhandenes, aber ungültiges `cell` bleibt ein Fehler. `tools/cell_key_check.sh` (Spiel) vergleicht
  `Builder.cell_key` mit `hub.cell_key` an 64 Fällen inklusive Rundungskanten: keine Abweichung.

## Stand T121 (23.11.2026) — Offline-Bauten gehen nicht verloren
- **Journal** (`Builder.journal`, nur in Hub-Welten): offline gesetzte/ersetzte/abgerissene Module als Einträge (`place`/`replace`/`remove`) plus
  `journal_delta` (Summe der lokalen Bestandsänderungen). Setzen und Abreißen desselben Offline-Moduls hebt sich auf.
  Datei `user://journal_<server>_<welt>.json` (Journal **und** Inventar-Abbild in einer Datei, damit beides zusammenpasst); wird bei jeder Änderung
  geschrieben, beim Start eingelesen (Absturz) und nach dem Nachspielen gelöscht.
- **Nachspielen** nach `welcome` (und beim Start): erst werden die lokalen Materialänderungen zurückgenommen (der Hub-Stand kennt die Bauten nicht),
  dann gehen die Einträge als normale `module`-Nachrichten raus. Bestätigte ziehen das Material wie immer ab, abgelehnte kosten nichts.
  Zusammenfassung im HUD und im Chat: „Offline-Bauten: 2 uebernommen, 1 abgelehnt - Material zurueck (wood 4)".
- **Grenzen:** Türen/Wachs/Honig offline (`set`) werden nicht nachgespielt. Reißt die Verbindung mitten im Nachspielen ab, werden unbeantwortete
  Einträge beim nächsten `welcome` erneut gesendet (war eine Bestätigung unterwegs verloren, kann ein Modul doppelt als „belegt" abgelehnt werden).
- **Test:** `tools/offline_check.sh` (echter Hub, Port 18767): Hub weg, 3 Böden offline (Holz 40 → 28, Abzug genau 3 × 4), Journal-Datei da und
  wieder einlesbar, Bot belegt die Zelle des dritten Bodens, Wiederverbinden: 2 Böden im Hub-Stand, Holz 32 (nur 2 × 4 weg), Meldung nennt
  1 abgelehnt/Holz 4, Datei gelöscht, zweiter Client sieht beide Böden von Anna.

## Stand T129 (23.11.2026) — Hub über TLS (Tailscale-Funnel)
- **Funnel:** `tcp://hermes-server.tail471c97.ts.net:10000`, TLS-terminiert, weiter auf `100.73.221.90:8766` (der Hub selbst bleibt Klartext).
  Abschalten: `tailscale funnel --tls-terminated-tcp=10000 off`. Status: `tailscale funnel status`.
- **Adresse im Menü** (Feld „Adresse" bei „Gleichzeitig spielen (Hub)"):
  - Funnel (ohne Tailnet): `tls://hermes-server.tail471c97.ts.net` (Port ohne Angabe 10000). Jede Adresse mit Port 10000 gilt ebenfalls als TLS.
  - Tailnet, unverändert Klartext: `100.73.221.90:8766` (oder `host:8766`).
- **Client:** `HubLink` wickelt den Socket in `StreamPeerTLS` (SNI und Namensprüfung = Hostname, bei einer IP-Adresse der Funnel-Name
  `hermes-server.tail471c97.ts.net`). Das Zertifikat wird immer geprüft, nichts ist abgeschaltet. Vertrauensanker ist `assets/ca/isrg-root-x1.pem` (ISRG Root X1, gültig bis 2035; Godots mbedtls-Bündel kennt die Kette Let's Encrypt → ISRG Root X2 → X1 nicht, Fehler -0x2700); `TLSOptions.client(cert)` ersetzt den Standardspeicher. Die Datei steht im Exportfilter (`include_filter`).
  Passt der Name nicht (oder ist das Zertifikat nicht vertrauenswürdig): Menümeldung „Hub: Zertifikat passt nicht zu <Name> (oder ist nicht vertrauenswuerdig)";
  das Spiel bleibt startbar (Einzelspieler, anderes Ziel). Godots mbedtls meldet Namens- und Vertrauensfehler beide als `STATUS_ERROR`, daher der Doppeltext.
- **Prüfstand:** `PROCWORLD_TLS_CA=<datei>` fügt eine zusätzliche Zertifizierungsstelle hinzu (nur dafür gedacht, die Prüfung bleibt an).
  `TLS=1 tools/mp_check.sh` fährt `mp_check` über `tools/tls_proxy.py` (TLS-Terminator wie der Funnel) mit eigener Test-CA und Zertifikat für den Funnel-Namen.
  `tools/tls_check.sh` macht Handshake + `join` gegen den echten Funnel; grün nur bei `welcome` oder einem `reject` des Hubs (nie bei „Hub nicht erreichbar"), rot bei mehr als dem einen erwarteten Handshake-Fehler der Gegenprobe (falscher Hostname).

## Stand T122 (23.11.2026) — Nachfrage nach „Stand veraltet" sagt die Wahrheit
- Die Dirty-Marke (`join_state.json`) speichert statt `true` die **Revision**, auf der der lokale Stand aufbaut (`WorldJoin.mark_dirty(..., base_rev)`,
  `dirty_base`); Marken aus älteren Versionen (`true`) gelten als „Basis unbekannt".
- Beim Verbinden vergleicht `WorldJoin.ask_text` Basis und Server-`rev`: ist die Server-Revision höher, lautet die Frage „Auf dem Server hat inzwischen jemand gespielt
  (rev N). Hochladen überschreibt das." mit **„Serverstand laden" als erstem, vorgewähltem Knopf** (zweiter: „Trotzdem hochladen (ueberschreibt)").
  Bei gleicher Revision bleibt der alte Wortlaut („Lokaler Stand ist neuer …").
- Test: `tools/join_check.sh` (Abschnitt g), `LOCAL_SERVER=1` fährt einen eigenen Welt-Server mit Wegwerf-Daten: Marke Basis 3, Server 4, Text nennt „rev 4",
  Vorgabe „Serverstand laden"; gleiche Revision: alter Wortlaut.

## Stand T123 (23.11.2026) — Lastgrenzen
- **Hub:** Token-Eimer je Client (`RATE_PER_S = 20`, `RATE_BURST = 50`, in `hub.py`). Wer darüber geht, bekommt `reject` („Zu viele Nachrichten …") und wird getrennt — der
  **Absender**, nicht die Empfänger. Ein normaler Client liegt bei ~12/s (Position 10 Hz + gelegentlich Chat/Module). **Der Hub-Dienst muss neu gestartet werden.**
  Test: `procworld-server/tools/t123_test.py` (5 000 Chatzeilen: getrennt nach 52 ms, Nachbar bekommt 49 Zeilen und bleibt verbunden; normales Spielen ~19/s und eine Spitze von 40 auf einmal werden nicht getrennt).
- **HubLink:** Die Neuverbindungsuhr läuft ab dem Verbindungsaufbau, nicht erst ab `welcome`: nimmt der Hub an und schweigt (oder hängt der TLS-Handshake), wird nach `OFFLINE_MS` (5 s) neu verbunden.
  `tools/hub_silent_check.sh`: schweigender Hub, 13,5 s → 3 Versuche (Client zählt 3, der Server sieht 3); vorher 1.
- **Nachspielen (T121)** ist auf eine Nachricht je 0,15 s getaktet (~6,6/s), damit ein langes Journal die Grenze nicht auslöst: `offline_check.sh` spielt 70 Einträge in 10,7 s nach, ohne Neuverbindung.

## Stand T124 (23.11.2026) — Kleinigkeiten mit Wirkung
- **`protocol` ist Pflicht** im `join`: fehlt es oder ist es `null`, antwortet der Hub `reject` „Protokoll fehlt (protocol: 1 erwartet)"; ein Text, Wahrheitswert,
  eine Kommazahl oder eine falsche Zahl ergibt „Protokollversion passt nicht". Kein Traceback im Hub-Log (`procworld-server/tools/t124_test.py`, 8 Prüfungen).
  Eigene Testclients müssen `protocol: 1` mitschicken (`hub_test.C.send` ergänzt es bei `join`).
- **Gemeinschaftsbau abreißen erstattet nichts:** `Builder.apply_net_remove` schreibt nur Material gut, wenn das Modul einen Erbauer (`by`) hat. Module ohne `by`
  (Altbestand aus Stufe 1) lassen sich sonst „ernten"; die HUD-Meldung sagt jetzt „kein Material zurueck".
- **Material-Reservierung:** `net_place` gibt die `rid` zurück, der Builder reserviert die Kosten (`reserve`) bis zur Antwort des Hubs (bestätigt oder abgelehnt, bei
  Bestätigungen anderer Spieler nur mit eigener `by_id`), spätestens nach 10 s, und beim Offline-Gehen. `missing_for` zieht Reserviertes ab, ein zweiter schneller
  Auftrag mit zu wenig Material scheitert sofort mit „Fehlt: …", nicht erst beim Hub. Test: `offline_check.sh` (Holz für genau einen Boden, zwei Aufträge: 1 → gesendet, 2 → abgelehnt, am Ende 1 neues Modul, Holz 0).
- **Kennung `name#kurzid` und ihre Grenze:** Eigentum an einem Modul hängt an der Erbauer-Kennung `Name#kurzid` (Name + 8 Hex-Zeichen aus `join.cfg`, `pid`). Die
  Kennung gehört dem **Gerät/der Konfiguration**, nicht der Person: Wer auf einem anderen Gerät spielt (neue `join.cfg`), `join.cfg` löscht oder den **Namen ändert**,
  bekommt eine andere Kennung und kann eigene frühere Module weder abreißen noch ersetzen (sie gelten als fremd; abreißen darf dann nur der alte Erbauer).
  Wer die `pid` kennt, kann sich als dieser Spieler ausgeben (kein Betrugsschutz, wie entschieden). Umziehen auf ein anderes Gerät: `pid` aus `join.cfg` mitnehmen und denselben Namen verwenden.

## Stand T125 (23.11.2026) — Replay nach Konflikt bildet uids ab
- `Hub.replay_pending()` führt eine Abbildung **alte uid → neue uid** (place/replace bekommen beim erneuten Anwenden neue uids, der Zähler der Platte ist ein anderer)
  und wendet sie auf alle Folgeoperationen (`remove`, `set`, `replace`-Ziel) an. Operationen auf ein Modul, das den Konflikt nicht überlebt hat (Rückzug an den Erbauer),
  entfallen still, statt ein fremdes Modul mit derselben Nummer zu treffen. Die vorgemerkten Nachrichten behalten die neuen uids (ein zweiter Konflikt arbeitet damit weiter).
- Test: `procworld-server/tools/t125_test.py`. Der Fremdstand legt ein Gemeinschaftsmodul mit **genau Annas alter uid** (0) auf die Platte.
  `[place A, set A, remove A]` → Platte: nur das Fremdmodul (uid 0), von A nichts. `[place A, set A(wax 0,5)]` → A hat die neue uid 1 und wax 0,5, Fremdmodul unverändert.
  Mit dem alten Code: Fremdmodul gelöscht, A bleibt stehen (3 rote Prüfungen). **Der Hub-Dienst muss neu gestartet werden.**

## Stand T138 (23.11.2026) — Gipfel-Fernrohr bleibt lokal
Das Fernrohr (`gipfelfernrohr`) liegt im lokalen Inventar jedes Spielers; Aufnehmen und Zielen laufen nicht über den Hub, jeder Spieler findet „sein" Fernrohr auf demselben Gipfel (der Platz folgt aus dem gemeinsamen Seed). Bewusste Grenze, wie bei den übrigen Fundstücken.
Ebenso der **Windstein** (T139, `windstein` im Inventar): lokal je Spieler.

## Stand T133 (23.11.2026) — Kreaturen im Hub (Revier-Gating)
- **Wer führt:** Der Hub (`procworld-server/creature_sim.py`), **zweidimensional** (x, z): er kennt kein Gelände. Beim ersten Beitritt schickt ein Client (`welcome.creatures == null`) `creature_init`:
  je Kreatur Heimat, Startpunkt, Blick und ein **Begehbarkeitsraster** (19 × 19 Zellen à 2 m um die Heimat: Land über Wasser, nicht steiler als 45°, nicht in Ruinenmauern). Der erste gewinnt, spätere Zeilen werden ignoriert.
  Die Höhe setzt jeder Client aus seinem Gelände. Die Kreaturen sind nicht im Spielstand (Hub-Neustart = neu von den Clients).
- **Revier-Gating:** Eine Kreatur wird nur simuliert, solange ein Spieler im Abstand ≤ 60 m von ihrer Heimat ist (Sicht 22 m nachts / 30 m Verfolgung + Revier 18 m). Sonst steht sie still und es wird **nichts** gesendet
  (Wiederbelebung nach 300 s läuft mit der Uhr weiter). Gemessen: Spieler fern von allen Revieren → **0** Nachrichten in 10 s (Hub-Test) und in 6 s (zwei Godot-Clients).
- **Takt und Verteilung:** 10 Hz (`creatures` = `[i, x, z, yaw, Zustand, Angriffsphase, hp]`), nur an Spieler in 150 m um die Kreatur. Die Clients gleiten zu den gemeldeten Stellen (höchstens 6 m/s), größter Sprung zwischen zwei Bildern gemessen **0,057 m** (Verfolgung), 0,100 m (Beitritt).
- **Angriff:** Ziel ist der nächste Spieler. Am Ende des Ausholens meldet der Hub `cdamage` an **genau diesen** Client; der zieht das Herz ab (Licht und Lebenspunkte kennt nur er). Alle sehen die Angriffsanimation aus dem Zustandsstrom.
- **Treffer über den Hub:** `chit {i, dmg}`; der Hub prüft Schaden (1–2) und Reichweite (4,1 m zur zuletzt gemeldeten Position) und verteilt `chit {hp, killed, x, z}` an alle in der Nähe. Der Client trifft **nicht** vorab lokal. Ein Beitritt mitten in der Verfolgung übernimmt den Zustand aus `welcome`.
- **Licht:** `pos` trägt `lr` (Fackelradius der Hand, 0–12 m); Kreaturen weichen Fackeln der Spieler aus und greifen im Licht nicht an. **Gebaute Lampen** kennt der Hub nicht (Grenze).
- **Nacht** rechnet der Hub aus der Spielzeit mit derselben Sonnenformel wie das Spiel (Sicht 22 m statt 5 m).
- **Offline:** Fällt der Hub weg, läuft die lokale KI vom letzten Stand weiter (`hub_mode = false`).
- **Grenzen:** Der Hub kennt weder Bäume noch Bauten noch Hangneigung unterhalb der 2-m-Zellen; Kreaturen können durch Bäume und gebaute Wände laufen (lokal verhindern das `vegetation.push_out`/`builder.push_out`).
- **Tests:** `procworld-server/tools/t133_test.py` (Hub: 20 Prüfungen), `tools/creature_hub_check.sh` (zwei Welten + später Beitritt gegen den echten Hub): Kreatur bei Anna und Ben **0,000 m** auseinander, Treffer (Axt 2) → **HP 6 → 4 bei allen drei** Clients, kein Vorab-Treffer lokal, Cleo gleitet nach dem Beitritt in 1,5 s von 1,05 m auf 0,000 m.

## Stand T134 (23.11.2026) — Ponys im Hub (nur die Hub-Seite)
Die Ponys selbst (Herden erzeugen, anzeigen, füttern, reiten: T130–T132) gibt es im Client noch nicht. T134 liefert deshalb zuerst die **Hub-Seite** mit festem Protokoll; T130–T132 bauen darauf auf.
- **Wer führt:** `procworld-server/pony_sim.py`, zweidimensional wie die Kreaturen (T133). Der erste Client schickt `pony_init {list: [{hx, hz, x, z, yaw, grid}]}` (Herdenheimat, Startpunkt, Begehbarkeitsraster 19 × 19 × 2 m);
  `welcome.ponies == null` heißt „bitte senden". Je Pony führt der Hub Position, Zustand (graze/wander/flee/calm/ridden), **Zutraulichkeit** (Start 0,30), **Futterzähler**, **Reiter**.
- **Zutraulichkeit einmal, nicht je Client** (Kurve aus T130): +0,15/min bei Aufenthalt < 8 m und Tempo < 2,5 m/s (jeder Spieler zählt, aber **nicht addiert**), −0,30 bei Sprint (> 6,5 m/s) innerhalb 5 m (Abklingzeit 3 s), −0,50 bei Treffer (`phit`), −0,10 je 60 s jenseits 20 m;
  **ohne Füttern höchstens 0,65**. Das Tempo rechnet der Hub aus zwei `pos`-Meldungen. Simuliert wird ein Pony nur mit einem Spieler im Abstand ≤ 60 m von der Herdenheimat (oder geritten).
- **Füttern = Hub-Operation:** `pfeed {i}` → `pfeed {ok, i, feeds, trust, by_id}` an alle in 150 m; abgelehnt (Reichweite 3,5 m, Zutraulichkeit < 0,55) nur an den Absender. **`fiber` verbraucht der Client erst bei `ok` mit eigener `by_id`.**
- **Reiten exklusiv:** `pmount {i}` (≥ 5 Futter, Zutraulichkeit ≥ 0,6, ≤ 3,5 m) → `pride {i, rider}` an alle; ein zweiter bekommt „Pony ist schon besetzt". `pdismount` → `pride {i, rider: 0}`; das Pony bleibt stehen. Das Pony folgt der gemeldeten Position des Reiters; geht der Reiter, wird es frei.
- **Im Hub-Stand:** `save.json` bekommt `"ponies"` (Heimat, Stelle, Zutraulichkeit, Futter, Raster), geschrieben höchstens alle 30 s, beim letzten Austritt und beim Beenden; nach einem Hub-Neustart kommen die Herden daraus (nicht aus dem lokalen Spielerstand).
- **Test:** `procworld-server/tools/t134_test.py` (`PW_SIM_SPEED=10`: 120 s Ponyzeit in 12 s Wartezeit): Zutraulichkeit nach 120 s Nähe bei Anna und Ben **0,624 / 0,624**, also einmal gezählt (doppelt wären es 0,90 > Deckel 0,65); 5 Gaben → Zähler bei Ben 5; Reiter Anna, Ben „schon besetzt", Pony bei Ben an Annas Position **0,000 m**; nach dem Absteigen steigt Ben auf; Herden im Hub-Stand und nach dem Neustart in `welcome`.

## Stand T188a (27.11.2026) — Hub-Zustand je Segment

- **Segment** = Archipel `"i_j"` (Heimat `"0_0"`). Jeder Client ist in genau einem Segment: `join` trägt `seg: [i, j]` (fehlt = Heimat),
  nach jedem Wechsel und beim Start in einem fremden Archipel schickt der Client `seg_enter {seg}`; auch `pos.seg` setzt das Segment.
- **Antwort `seg_state`** (und das `welcome`): `{seg, modules, next_uid, creatures | null, ponies | null, loot: [{id, item, n, x, z, i}]}`.
  `null` heißt wie bisher: der Client schickt `creature_init` / `pony_init` — jetzt mit `seg`.
- **Je Segment im Hub** (`Seg`): Module (Zähler `next_uid` je Segment), Kreaturen samt Lebenspunkten, Ponys, liegende Beute, Räucherwerk.
  Positionen, `creatures`, `ponies`, `chit`, `arrow`, `cdamage`, `loot`, `loot_gone`, `pride`, `pfeed`, `module` gehen nur an Spieler
  desselben Segments und tragen `seg`; der Client verwirft Nachrichten eines anderen Segments (verspätet nach einem Wechsel).
  `players` trägt je Spieler `seg`; Mitspieler in anderen Segmenten sind unsichtbar (`event: "seg"` = jemand hat gewechselt).
- **Simulation nur mit Spielern:** Kreaturen und Ponys eines Segments ohne Spieler machen keinen Schritt (auch die Wiederkehr-Uhr der Toten
  ruht). Log `STAT-SEG <welt> <seg>: n Spieler, n Schritte, x ms Rechenzeit`.
- **Gespeichert** in `save.json`: Heimat wie bisher oben (`builder`, `ponies`), dazu `hub_segments[key]` mit `builder` und `ponies` (nicht Heimat),
  `creatures` (Grunddaten + `x, z, yaw, hp`, Tote mit `st: "dead"` und Restzeit `respawn`, Wächter `awake`), `loot`, `loot_seq`.
  Beim Beenden (SIGTERM), nach dem letzten Austritt und nach Modul-Änderungen wird geschrieben; Log `SEGMENT <welt> <seg>: ... Bytes`.
- Die Gruppenregel der Überfahrt (T174/3) gilt weiter (fällt mit T193); der Heimstein springt im Koop weiter nur im selben Archipel (T192).
