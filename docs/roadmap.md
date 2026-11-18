# Fahrplan (freigegeben 18.11.2026)

Reihenfolge von Hermes und Claude gemeinsam geplant, von Dennis bestätigt.
Arbeitsregel: ein Ticket pro Durchgang, Abnahme durch Hermes (Tests, Render,
Zahlen) — nicht durch den Autor.

## Woche 1 — Look und Stabilität

1. T22 Felsen in Haufen, Faser abseits der Bäume
2. T23 Dachrichtung kontrollierbar
3. T24 Nebel und Himmel (Distanzdunst, Sonnenscheibe) — Render-Nachweis
4. T25 Gelände-Shader (ohne Texturen: Rauschen, Felston, Sand am Wasser)
5. T26 Wasser-Shader (Flachwasserfarbe, Tiefe, Uferschaum, Wellen)
6. T27 Wind im Gras (Vertex-Shader, kein Wettersystem)

## Woche 2 — Haltbarkeit und Gefühl

7. T28 Savegame mit Versionsnummer + Seed-Eingabe
8. T29 Ernte-Feedback (Partikel, Popup, Wackeln) und Sound (Wind, Schritte, Ernte)
9. T30 Foto-Taste
10. T31 Export-Presets Mac/Windows

## Woche 3 — Inhalt

11. T32 UI (Hotbar, Inventar, Rezept-Panel) + Tech-Tree über das `unlock`-Feld
12. T33 ein POI-Typ (Ruine oder Lager) und ein Tutorial-Quest

## Bewusst NICHT geplant

- Geländeverformung (Graben/Einebnen): Monat Arbeit, bricht Höhenkarte,
  Vegetation, Seen und Physik. Alternative: Fundament-Modul.
- Zugekaufte Assets im Grossen: bricht den Low-Poly-Stil. Höchstens ein
  konsistenter CC0-Pack für Bäume, nur nach Vergleichsrender.
- Multiplayer und mehr Rohstoffsorten: erst Weltziele (POIs, Quests).

## Veröffentlichung (Dennis' Frage vom 18.11.2026)

**Multiplayer steht ganz am Ende.** Vorher gibt es nichts zu teilen ausser
einer Welt, die man allein durchläuft.

**Web-Build vor Multiplayer?** Ja, aber mit klarem Preis: Godot exportiert Web
nur mit dem Compatibility-Renderer (WebGL2, kein Forward+). Das heisst
abgespeckte Beleuchtung, kein SSAO, andere Schatten, und die Shader müssen in
beiden Renderern laufen. Dazu kommt Touch-Bedienung für Tablets und die
Tatsache, dass Threads im Browser COOP/COEP-Header brauchen.

Konsequenz für Woche 1 (**kostenlos, wenn jetzt beachtet**): Jeder neue Shader
(T24-T27) muss im Compatibility-Renderer laufen, nicht nur in Forward+. Das
gehört in die Abnahme jedes Shader-Tickets, sonst wird Woche 1 umsonst gebaut.

Reihenfolge, die ich vorschlage:
1. Woche 1 fertig (Look) — in Forward+, Shader aber kompatibel halten.
2. T31 nativer Export (Mac/Windows/Linux): billig, sofort weitergebbar.
3. Web-Export als eigener Messblock: WebGL-Build erzeugen, FPS und
   Shader-Kompatibilität im Browser ehrlich messen, erst dann entscheiden, ob
   Web der Hauptweg wird oder ein Zweitweg mit reduziertem Look.
4. Touch-Bedienung nur, wenn Web auf Tablets wirklich ein Ziel ist.
5. Multiplayer zuletzt — er verdoppelt jede Weltänderung.
