# Review-Brief — Netzwerkschicht ProcWorld (Stand T109, 23.11.2026)

Für einen externen Reviewer. Ziel: **die Netzwerkschicht**, nicht das Spiel.
Umfang bewusst klein: zwei Repos, rund 750 Zeilen Server und 400 Zeilen Client.

## Was ansehen

**`procworld-server`** (Python 3.11+, nur Standardbibliothek)
- `server.py` (320 Z.) — HTTP: Welt-Metadaten, Sperre, Spielstand hoch/runter.
- `hub.py` (424 Z.) — TCP-Hub: Anwesenheit, Positionen, Chat, Module, Spielzeit.
  **Der Hub ist Autorität über die Module.**
- `deploy/procworld-server.service`, `tools/world_server_test.sh`, `tools/hub_bot.py`.

**`procworld`** (Godot 4.7.2, GDScript) — nur diese Dateien:
- `scripts/world_link.gd` — HTTP-Client zur Sperre/zum Spielstand.
- `scripts/hub_link.gd` — TCP-Client zum Hub.
- `scripts/remote_players.gd`, `scripts/chat_box.gd` — Darstellung der Mitspieler.
- `tools/mp_check.sh`, `tools/mp_check.gd`, `tools/world_link_check.gd` — Abnahme.

**Nicht** ansehen: Gelände, Grafik, Bauen, Rezepte, die 180 Commits davor. Das ist
abgenommen und für diese Frage unerheblich.

## Selbst laufen lassen

```bash
# Server (Welt "testwelt" mit Wegwerf-Passwort "test")
cd procworld-server && cp .env.example .env   # PW_BIND auf eigene IP, Welt eintragen
python3 server.py                              # HTTP 8765
python3 hub.py                                 # Hub 8766
./tools/world_server_test.sh http://127.0.0.1:8765 testwelt test   # 21 Prüfungen
./tools/hub_bot.py --url tcp://127.0.0.1:8766 --welt testwelt --pw test   # Testclient

# Spiel
cd procworld && ./tools/mp_check.sh            # startet Hub + zwei Clients, endet mit MP OK
```

## Worauf ich wirklich eine Meinung brauche

Ich habe das Verhalten getestet (Positionen kommen an, Chat kommt an, fremder
Abriss wird abgelehnt). Was ich **nicht** beurteilen kann, sind die Ränder:

**1. Nachrichtenrahmen (TCP, JSON-Zeilen)**
- Was passiert bei einer Nachricht, die über zwei Pakete verteilt ankommt? Und bei
  zwei Nachrichten in einem Paket?
- Gibt es eine Obergrenze für die Zeilenlänge? Was hält einen Client davon ab,
  eine 2-GB-Zeile zu schicken?
- Was passiert mit ungültigem JSON, fehlenden Feldern, falschen Typen?

**2. Nebenläufigkeit**
- `ThreadingTCPServer` und gemeinsamer Weltzustand: Wo sind die Sperren, und
  fehlt irgendwo eine?
- Zwei Clients setzen **dieselbe Zelle** im selben Moment — kann das durchgehen?

**3. Autorität und zwei Mechanismen für dieselbe Frage**
- Stufe 1 hat eine **Sperre** („Welt besetzt"), Stufe 2 hat einen **Hub**
  („alle spielen gleichzeitig"). Ist das ein Widerspruch, den man später bereut?
  Mein Vorschlag war: Sperre nur für Einzelspiel, Hub maßgeblich bei Verbindung.
- Beim Wiederverbinden übernimmt der Hub den Stand — lokale Bauten aus der
  Offline-Zeit gehen verloren. Ist der Hinweis im Menü ausreichend, oder ist das
  ein Datenverlust, den man anders lösen muss?

**4. Schreiben auf Platte**
- Wird `save.json` atomar geschrieben (temporäre Datei + `rename`)? Was passiert
  bei Absturz mitten im Schreiben?
- Wächst `history/` unbegrenzt?

**5. Sicherheit (Tailnet, Freunde/Familie — kein Bankbetrieb)**
- Passwort im Klartext über TCP im Tailnet: für diesen Zweck vertretbar?
- Wird das Passwort zeitkonstant verglichen?
- Was hält einen verbundenen Client davon ab, 10 000 Nachrichten pro Sekunde zu
  schicken?

**6. Godot-Seite**
- `StreamPeerTCP` in `_process` abgefragt: blockiert das, oder kann ein voller
  Puffer das Spiel einfrieren? Was passiert bei halb geschriebenen Nachrichten?
- Wie werden tote Verbindungen erkannt — Timeout, TCP-Close, beides?

**7. Versionsversatz**
- Client 1.0 gegen Hub 1.1: Wo bricht es, und ist die Fehlermeldung brauchbar?

## Bekannte Grenzen (nicht melden, so entschieden)

- **Kein Betrugsschutz** — nur Freunde, Familie, Unterricht. Geprüft wird nur, was
  das Spiel zerstört (fremder Abriss, Zelle doppelt).
- **Kreaturen sind lokal** — zwei Spieler sehen sie an verschiedenen Stellen.
  Kommt in Stufe 3.
- **Chat ohne Verlauf**, letzte 6 Zeilen.
- **Inventar bleibt lokal**, kein Handel.

## Was ich mit einem Befund mache

Bitte nach Schwere ordnen: *bricht es im Betrieb* / *bricht es unter Last* /
*sauber, aber falsch gedacht*. Für „bricht im Betrieb" hätte ich gern den Fall,
der es auslöst (zwei Clients, eine Nachricht), nicht nur die Stelle im Code.
