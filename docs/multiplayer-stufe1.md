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

## Stand T108 (Vorarbeit, 23.11.2026)
- `scripts/world_link.gd` (`WorldLink`): meta / acquire / renew / download / upload / release, gegen den
  echten Server geprueft mit `tools/world_link_check.gd` (`-- <url> <welt> <passwort>`).
- Server-API: Welt als `?welt=<name>`, Passwort als `Authorization: Bearer`, Sperre als `X-Lease-Token`.
- **Noch offen** (Menue/Verdrahtung): Feld „Mit Welt verbinden" in `_start_menu`, `--join <url>`,
  Upload in `save_game()` und beim Beenden, Besetzt-Anzeige, Nachfrage nach Offline-Spiel, Render `84_join_menu`.
