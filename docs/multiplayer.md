# Multiplayer — ehrliche Einschätzung (21.11.2026)

Kein Beschluss, nur die Rechnung. Dennis' Frage: kleiner, sparsamer Server, auf
den sich Spieler einloggen und der synchronisiert.

## Was uns entgegenkommt

Die Welt ist schon **deterministisch aus dem Seed**: Gelände, Seen, Vegetation,
Ruinen, Wetter und Tageszeit erzeugt jeder Client selbst. Übertragen werden muss
also nur, was Spieler verändern — nicht die Welt.

## Vier Stufen, jede einzeln nützlich

| Stufe | Was es ist | Aufwand | Betrieb |
|---|---|---|---|
| **0** | Welt teilen: gleicher Seed + Spielstand als Datei | **0** (geht heute) | keiner |
| **1** | Gemeinsame Welt, **abwechselnd**: kleiner Server hält den Spielstand, Clients laden beim Start und laden beim Beenden hoch | 3–5 Tage | headless Godot, wenige MB |
| **2** | **Gleichzeitig, kooperativ, 2–4 Spieler**: Positionen, Bauten, Inventar, Kreaturen synchron | 3–6 Wochen | dito, plus Latenz-/Desync-Jagd |
| **3** | Viele Spieler, PvP, Server-Autorität für alles | Monate | eigener Rechner |

Stufe 0 existiert faktisch bereits: gleicher Seed ergibt dieselbe Welt, und der
Spielstand ist eine JSON-Datei. Wer sie tauscht, sieht die Bauten der anderen.

## Warum Stufe 2 teuer ist — die drei echten Probleme

1. **Autorität.** Wer entscheidet, ob ein Modul gesetzt werden darf? Wenn der
   Client entscheidet, kann man sich Material erschummeln. Wenn der Server
   entscheidet, muss die gesamte Baudialogik dort laufen — also nochmal prüfen,
   dass jede Regel serverfähig ist (Rezepte, Statik, Werkbanknähe, Sperrzonen).
2. **Zeit und Wetter.** Beides ist heute aus Seed + Spielzeit abgeleitet. Sobald
   zwei Spieler zu unterschiedlichen Zeiten beitreten, muss die Zeit eine
   **Server-Größe** werden — sonst baut einer im Sommer, der andere im Winter.
   Das berührt Speicherstand, Schlafen (Bett), Bienenkorb und Kreaturen.
3. **Kreaturen und Tiere.** Sie sind heute clientseitig simuliert, ohne
   Wegfindung, und werden nicht gespeichert. Für Coop müssen sie auf den Server,
   sonst schlagen zwei Spieler zwei verschiedene Monster.

## Was ich empfehle

1. **Erst Stufe 1** (gemeinsame Welt, abwechselnd). Sie bringt 80 % des
   gefühlten Nutzens — „wir bauen an derselben Welt" — für 10 % des Aufwands,
   und sie zwingt uns, den Spielstand sauber zu versionieren (haben wir).
2. **Stufe 2 erst**, wenn das Spiel inhaltlich steht. Jetzt würde jeder neue
   Tech-Zweig die Synchronisation erneut brechen.
3. **Betrieb**: Ein headless Godot-Server passt auf den Hermes-Host (4 Kerne).
   Unsere Export-Pipeline erzeugt ihn bereits — `--headless` genügt.
   Zugriff über Tailscale, nicht offen im Netz.

## Risiko, das man kennen muss

Desync-Fehler sind die teuerste Fehlerklasse in Spielen: Sie treten selten,
unregelmäßig und nur bei mehreren Spielern auf — also genau dort, wo unsere
Prüfautomatik (Tests, Renderchecks) nicht greift. Das ist der Grund, Stufe 2
hinten anzustellen.


## Dennis' Modell (21.11.2026) — „vertrauenswürdiger Client"

Entscheidung: Jeder Client verwaltet **sein Inventar selbst**. Der Server bekommt
nur Basisdaten. Das ist der Grund, warum das Modell bezahlbar ist.

### Was der Server hält
| Größe | Rate | Bemerkung |
|---|---|---|
| Seed / Welt-ID | einmal | Welt ist deterministisch, jeder Client baut sie selbst |
| Uhrzeit, Tag, Jahreszeit | 1 Hz | **muss** vom Server kommen, sonst baut einer im Winter |
| Spielerposition + Blick | 10–15 Hz | reine Anzeige, keine Prüfung |
| Gesetzte Module | bei Änderung | mit Position, Ausrichtung, **Erbauer-ID** |
| Türschlösser | bei Änderung | welcher Spieler die Tür öffnen darf |
| Handelsangebote | bei Aktion | Vermittlung, beide bestätigen |

### Was der Client hält
- Inventar (client-autoritativ), Materialprüfung lokal beim Bauen.
- Eigene Erntevorgänge, Tageszeit-Anzeige (vom Server), UI.

### Regeln
1. Jeder darf bauen, wo frei ist. Zwei gleichzeitig auf dieselbe Zelle: der erste
   gewinnt, der zweite bekommt „besetzt" — kein Materialverlust.
2. **Abriss nur eigener Module.** Fremde Module lassen sich nicht entfernen.
3. **Schloss in der Tür:** Der Erbauer kann sie abschließen; nur er öffnet sie
   danach. Andere sehen „verschlossen".
4. Tausch von Ressourcen über ein zweiseitiges Angebot (beide bestätigen).

### Preis dieser Einfachheit
- **Kein Betrugsschutz.** Ein veränderter Client kann sich Material geben, fliegen
  oder Module ohne Kosten setzen. Für Freunde, Familie und Unterricht ist das
  vertretbar; für Fremde im offenen Netz nicht.
- **Kein Server-Rollback** bei Streit: Wenn jemand Unsinn baut, hilft nur ein
  Eingriff am Spielstand.
- **Kreaturen und Tiere** bleiben vorerst lokal — zwei Spieler sehen verschiedene
  Monster. Das ist die einzige Stelle, an der Koop sich „falsch" anfühlen wird.

### Reihenfolge
1. **T1: Gemeinsame Welt, abwechselnd** (Server hält nur den Spielstand).
2. **T2: Gleichzeitig, nur Positionen** — man sieht sich laufen, baut aber lokal.
   Damit ist die Netzwerkschicht bewiesen, bevor Regeln dazukommen.
3. **T3: Module mit Erbauer-ID** — gemeinsame Bauten, Abriss nur eigener.
4. **T4: Türschlösser.**
5. **T5: Handel.**
6. Später, wenn gewünscht: Server-autoritative Kreaturen.


## Chat und Gegner-Sync (Nachtrag Dennis, 21.11.2026)

### Chat
Gehört zur ersten gleichzeitigen Stufe — ohne Chat ist Koop kein Koop, sondern
stummes Nebeneinanderbauen.

- **Text-Chat** über den Welt-Server: Taste **T** öffnet die Eingabe, Enter sendet,
  Esc bricht ab. Anzeige als Verlauf unten links (letzte 6 Zeilen, verblassen).
- Der Server verteilt nur, er speichert nicht (kein Verlauf nach dem Ausloggen).
- **Kein Voice-Chat** im Spiel — dafür gibt es Tailscale/Discord; Sprache im Spiel
  wäre ein eigener Zweig mit Codecs, Push-to-Talk und Moderation.
- Anzeige, wer spricht: Name vor der Zeile. Kein Flüstern, kein Privatchat in v1.

Aufwand: 1–2 Tage, sobald die Verbindung steht.

### Gegner-Sync (später)
Sobald mehr Gegner dazukommen, reicht „jeder Client simuliert selbst" nicht mehr —
zwei Spieler würden zwei verschiedene Kreaturen schlagen.

- **Ab dann muss die Kreatur auf den Server**: Position, Zustand, Lebenspunkte,
  Ziel. Clients senden nur Aktionen (Hieb in Reichweite, Licht in der Nähe).
- **Server-Tick 10–20 Hz**, Interpolation auf den Clients, damit es flüssig wirkt.
- Kreaturen-Zahl muss gedeckelt sein (z. B. 12 gleichzeitig), sonst wird der
  sparsame Server schnell nicht mehr sparsam.
- Das ist der teuerste Einzelposten im ganzen Multiplayer — deshalb steht er
  hinter Chat, Bauten und Schlössern.

### Nachtrag zur Reihenfolge
1. Gemeinsame Welt, abwechselnd
2. Gleichzeitig, Positionen **+ Chat**
3. Module mit Erbauer-ID
4. Türschlösser
5. Handel
6. Gegner-Sync (Server-autoritativ) — erst wenn es mehr als einen Gegnertyp gibt


## Gegner-Sync günstiger: vier Ideen, eine Empfehlung (21.11.2026)

Ausgangsproblem: Kreaturen sind heute clientseitig, ohne Wegfindung, nicht
gespeichert. Server-autoritativ mit 15 Hz für alle wäre teuer. Vier Wege, das zu
senken — nicht entschieden, nur durchgerechnet.

### A) Revolier-Gating: Kreaturen existieren nur, wenn jemand da ist
Kreaturen sind **reviergebunden** (T60). Regel: Eine Kreatur wird nur simuliert
und synchronisiert, solange ein Spieler in ihrem Revier ist. Sonst steht sie still
und kostet **null** Bandbreite und null Server-CPU.
Wirkung: In der Praxis sind 0–1 Kreaturen gleichzeitig aktiv, nicht 12.
Kosten: fast keine. Risiko: keins, außer dass Kreaturen „wieder aufwachen".

### B) Ereignis- statt Zustandssync
Statt Positionen zu streamen, nur **Ereignisse**: `spawn`, `aggro`, `hit`,
`death`, `territory_enter`. Clients rechnen die Bewegung lokal aus denselben
Ereignissen weiter. Bandbreite: wenige Bytes pro Aktion statt 15 Pakete pro Sekunde.
Risiko: Auseinanderlaufen über lange Sitzungen → braucht eine **Gegenprobe**
(alle 30 s ein Positions-Checksum; wer zu weit abweicht, springt auf die
Serverposition).

### C) Besitzübergabe: der nächste Spieler simuliert
Der Server bestimmt für jede aktive Kreatur einen „Besitzer" (der nächste
Spieler). Der simuliert, alle anderen interpolieren. Server-CPU: null.
Risiko: Besitzer verlässt das Spiel → Übergabe mitten im Kampf; Betrug leichter.

### D) Niedrige Serverrate + Vorhersage
Server simuliert mit 3–5 Hz, Clients rechnen voraus und korrigieren weich.
Standardlösung, aber es bleibt echte Server-Simulation — also der teure Teil.

### Empfehlung
**A + B + Gegenprobe**, und erst wenn das nicht reicht, D.
- Aktivierung nur im Revier (A) — bei reviergebundenen Gegnern fast gratis.
- Nur Ereignisse übertragen (B) — Bandbreite im Bereich einiger hundert Byte/s.
- Alle 30 s ein Checksum, damit Drift nicht unbemerkt bleibt.
Das hält das Koop-Gefühl („wir kämpfen gegen dasselbe Monster"), ohne eine
ständige Simulation auf dem Server.

### Was auch dann offen bleibt
- **Wer wird angegriffen**, wenn zwei Spieler nebeneinander stehen? Muss der
  Server entscheiden (nächster Spieler, sonst Streit um Treffer).
- **Gleichzeitige Treffer** beider Spieler auf dieselbe Kreatur: letzter Treffer
  zählt, Lebenspunkte laufen nur beim Besitzer.
- **Kreaturen hinter Wänden** sehen heute durch Mauern (bekannte Grenze). Im Koop
  fällt das stärker auf, weil zwei Spieler unterschiedliche Sicht haben.


## Spawn und Gegner-Vielfalt (Nachtrag Dennis, 21.11.2026)

### Spawn beim ersten Beitritt
- Alle Spieler starten **im selben Gebiet** (gleicher Landstrich, damit man sich
  findet), aber **nicht auf derselben Position**.
- Regel: Server verteilt Spawnpunkte auf einem Ring um den Startpunkt, mit
  Mindestabstand (Vorschlag 12 m) zwischen zwei Spielern; jeder Punkt auf Land
  über Wasser, begehbar.
- Wer später beitritt, bekommt seinen eigenen Punkt nach derselben Regel.
- **Das Bett bestimmt danach jeder selbst** — kein Server-Einfluss.

### Gegner-Vielfalt (später, aber jetzt schon mitdenken)
A+B+Checksum trägt auch mehr Gegnertypen, weil nur Ereignisse übertragen werden.
Geplant:
- **Mehrere Typen** mit eigenen Regeln (Tempo, Sichtweite, Lichtscheu, Lebenspunkte).
- **Bergriese**: sehr groß, langsam, viele Lebenspunkte, **Flächenschaden** —
  trifft alles im Umkreis, unabhängig von der Blickrichtung.
- Flächenschaden braucht eine **Schadensquelle mit Radius** statt eines einzelnen
  Ziels; das ist auch für Koop wichtig, weil sonst „wer wurde getroffen" wieder
  verhandelt werden muss. Der Besitzer der Kreatur berechnet den Radius-Treffer
  und meldet ihn als Ereignis an alle.

**Was der Riese kostet:** Animation und Trefferflächen sind einfach (Boxen), aber
er braucht eine eigene Zustandsmaschine (Aufstehen, Schreiten, Schlag mit
Vorwarnung). Der Vorwarnschritt ist Pflicht — Flächenschaden ohne Ankündigung
fühlt sich unfair an.


## Stufe 3 — was synchron ist und was bewusst nicht (T133–T135, 23.11.2026)

**Synchron (der Hub führt):**
- **Module** (Setzen, Ersetzen, Abriss, Türen, Wachs/Honig) mit Erbauer-Kennung `name#kurzid`; Offline-Bauten werden beim Wiederverbinden nachgespielt (T121).
- **Spielerpositionen** (10 Hz vom Client, gebündelt mit 20 Hz) und **Chat**; Spielzeit (1 Hz).
- **Kreaturen** (T133): revierweise im Hub, 10 Hz, nur mit einem Spieler im Umkreis von 60 m; Treffer, HP und Erlegen laufen über den Hub; Angriffsschaden meldet der Hub dem getroffenen Client.
- **Ponys** (T134, Hub-Seite): Zutraulichkeit (einmal gezählt), Futterzähler, exklusiver Reiter; im Hub-Stand `save.json` unter `ponies`.
- Beim **Wiederverbinden** übernimmt `welcome` den Hub-Zustand: Module, Mitspieler, Uhr, Kreaturen (Position, Zustand, HP), Ponys (Position, Zutraulichkeit, Futter, **Reiter**). Geprüft mit geändertem Stand während der Trennung.

**Bewusst nicht synchron:**
- **Wetter und Jahreszeit** bleiben deterministisch aus Seed und Spielzeit (jeder Client rechnet dasselbe); es gibt keine Wetterereignisse im Strom.
- **Keine Client-Vorhersage:** Treffer wirken erst mit der Antwort des Hubs (Latenz ~ Netzzeit), Bauen erst bei der Bestätigung; die Clients gleiten nur zu den gemeldeten Stellen.
- **Inventar, Hunger/Herzen, Fundstücke, Fernrohr und Windstein** sind je Spieler lokal.
- **Kreaturen und Ponys sind nicht im Spielstand der Clients**; die Kreaturen sind auch nicht im Hub-Stand (nach einem Hub-Neustart schickt der erste Client sie neu aus dem Seed). Ponys schon.
- **Der Hub kennt kein Gelände:** zweidimensionale Bewegung mit einem 2-m-Begehbarkeitsraster der Clients; Bäume, Bauten und gebaute Lampen ignoriert er (Fackeln der Spieler kennt er).

**Grenzen und Kosten (gemessen, `procworld-server/tools/t135_test.py`):**
- **Drei Clients, zwei bespielte Reviere (Kreaturen jagen laufende Spieler), ein Pony-Revier, 60 s:** Hub-CPU **1,90 %** eines Kerns (0,47 % des 4-Kern-Hosts, Grenze 5 %); Nachrichten aus dem Hub **91–94/s** (Grenze 200/s, Zählung in den `STAT`-Zeilen des Hub-Logs: `STAT testwelt: 3 Spieler, ein 33/s, aus 93/s`), ein 32–33/s. Je Client in 60 s: ~600 `creatures`, ~600 `pos`.
- Ratenbegrenzung je Client 20/s (Spitze 50) schützt den Hub vor einem Sender (T123); `PW_STAT_S` stellt den Abstand der Logzeilen ein.
- Verbindungsverlust eines Clients (abrupt, ohne `leave`): die anderen laufen weiter (20 `creatures`-Meldungen in 2 s), keine doppelten Einträge, ein Reiter gibt sein Pony frei.
- Reconnect mit geändertem Stand während der Trennung: Kreatur HP 4 (nach Treffer) bei Anna im `welcome`, Position 0,00 m von der Live-Stelle; Pony mit Reiter Ben, Futterzähler 5 und Stelle (106,0 / 110,0) wie live. Ein Godot-Reconnect-Test fehlt (Hub-Protokoll-Ebene geprüft; die Client-Seite nutzt dasselbe `welcome`).
