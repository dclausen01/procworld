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
