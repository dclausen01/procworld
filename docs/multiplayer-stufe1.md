# Multiplayer Stufe 1 — gemeinsame Welt, abwechselnd (Umsetzung, 23.11.2026)

Entscheidung Dennis: Multiplayer starten, Stand ist stabil. Stufe 1 aus
`docs/multiplayer.md` — ein kleiner Server hält den Spielstand, gespielt wird
abwechselnd. Kein Echtzeit-Sync, keine Positionen (das ist Stufe 2).

## Warum diese Stufe zuerst
- Die Welt ist deterministisch: Seed + Weltform + Erntezustand + Bauten reichen.
  Alles davon ist schon im Spielstand, versioniert (T28/T93/T95).
- Kein Desync-Risiko, weil nie zwei gleichzeitig schreiben.
- Der Server ist dumm: er speichert eine Datei und vergibt eine Sperre.

## Bauform

**Server** (`/root/Projekte/procworld-server`, **Python-Standardbibliothek**
(`http.server`), systemd). Bewusst ohne Fremdpakete: keine venv-Pflege, kein
Upgrade-Risiko für einen Dienst, der ohnehin nur eine Datei hält. Auf diesem Host
sind weder FastAPI noch Flask installiert — und für fünf Endpunkte braucht es sie
nicht.
| Endpunkt | Zweck |
|---|---|
| `GET /health` | lebt er? Version, aktive Welt |
| `GET /meta` | Weltform, Seed, Version, wer zuletzt gespielt hat, Sperre aktiv? |
| `POST /lease` | Sperre für N Minuten holen (Name + Welt-Passwort) |
| `PUT /save` | Spielstand hochladen (nur mit gültiger Sperre) |
| `GET /save` | Spielstand herunterladen |
| `DELETE /lease` | Sperre freigeben (beim Beenden) |

Ablage: `data/<welt>/save.json` plus `history/` (die letzten 10 Stände, damit ein
Fehler nicht alles kostet). Passwort pro Welt im `.env` des Servers, nicht im Repo.

**Client** (Godot): Menüpunkt „Mit Welt verbinden" (Adresse + Passwort) oder
`--join <url>`. Ablauf: Sperre holen → Spielstand laden → spielen → beim Speichern
und beim Beenden hochladen → Sperre freigeben. Ist der Server weg, wird lokal
weitergespielt und beim nächsten Verbinden hochgeladen.

## Grenzen dieser Stufe (bewusst)
- **Niemals gleichzeitig.** Wer nicht drankommt, sieht „Welt ist gerade besetzt".
- **Letzter gewinnt** beim Hochladen. Deshalb die Sperre: sie verhindert das
  Überschreiben durch einen zweiten Spieler, nicht durch eigene Fehler.
- Kein Chat, keine Positionen, kein gemeinsames Bauen — das ist Stufe 2.

## Stand T108 (fertig, 23.11.2026)
- `scripts/world_link.gd` (`WorldLink`) spricht den Server; `scripts/world_join.gd` (`WorldJoin`) hält
  Hilfen (Ablage `user://welt_<welt>.json`, „ungesichert"-Marke, zuletzt benutzte Adresse ohne Passwort).
- Startmenü: „Mit Welt verbinden" (Adresse, Welt, Passwort, Name). CLI: `--join <url> [--join-welt] [--join-pw|PROCWORLD_PW] [--join-name] [--join-local]`.
- F5 lädt hoch, Autosave verlängert nur die Sperre, Beenden lädt hoch und gibt die Sperre frei.
- Besetzt/Server weg: Meldung im Menü, lokal weiterspielen. Eigene Datei je Welt, der Einzelspieler-Stand bleibt unberührt.
- Tests gegen den echten Dienst (testwelt): `tools/join_check.sh` (19 Prüfungen), `tools/join_menu_check.sh` (Render `84_join_menu`).

## Nachtrag T115 (23.11.2026) — nur die Welt-Datei, nur bei passendem Seed
- Der „ungesichert"-Zweig liest `WorldJoin.cache_path(url, welt)` (`user://welt_<url-hash>_<welt>.json`), nie `savegame.json`.
- Angeboten wird nur, wenn Seed und Weltform (`gen`) zum Serverstand passen; sonst Meldung („Lokaler Stand wird nicht hochgeladen: Seed 42 passt nicht
  zur Server-Welt (Seed …)") und der Serverstand wird geladen. Verglichen wird mit dem vom Server geladenen Stand (nicht nur mit `meta`).
- Die Dirty-Marke wird bei **jedem** lokalen Speichern mit Verbindung gesetzt (auch Autosave) und erst nach geklapptem Upload gelöscht.
  Der `_offline_try`-Zweig entfällt: Offline-Spiel ohne Verbindung schreibt den Einzelspieler-Stand und wird nie hochgeladen.
- `tools/join_check.sh` (24 Prüfungen) prüft Fremd-Seed, savegame.json mit passendem Seed, Marke bei Autosave/F5 und getrennte Dateien je Server/Welt.
  Hinweis: Mit laufendem Hub hält dieser die Sperre der Welt (T114) — `join_check` deshalb gegen einen eigenen Server (`PROCWORLD_URL=...`) fahren.

## Nachtrag T116 (23.11.2026) — Revision statt Vertrauen
- Server: `rev` je Welt (0 = leer, +1 bei jedem Schreiben, auch durch den Hub), in `GET /meta` und als Header `X-Rev` bei `GET /save`.
  `PUT /save` verlangt `If-Match: <rev>`: fehlt er → 428, weicht er ab → 409 „Stand veraltet" (Server-Stand bleibt).
- `POST /lease` holt nur (nie ein stilles Verlängern, auch nicht mit eigenem Token → 409); `POST /lease/renew` verlängert nur mit gültigem Token,
  sonst 410 „Sperre abgelaufen". Ein neues Token gibt es nur über meta → Sperre → Stand laden.
- Client: `WorldLink.rev` (bei Download/Upload nachgeführt, If-Match), bei 403/409/410 Sperre freigeben, Token löschen und „Verbindung zur Welt verloren -
  lokal weiter" zeigen; Dirty-Marke bleibt.
- `history/` wird zeitbasiert ausgedünnt (höchstens 10, je Kalenderstunde bleibt nach Möglichkeit einer; ältester Stand einer mehrfach vertretenen Stunde fällt zuerst).
- Tests: `procworld-server/tools/rev_test.py` (A/B-Szenario, renew, history), `world_server_test.sh` (jetzt mit If-Match, 24 Prüfungen), `tools/join_check.sh` (31 Prüfungen).
  **Beide Dienste neu starten.** Alte Clients ohne `If-Match` bekommen 428.
