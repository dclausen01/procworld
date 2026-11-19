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

## Veröffentlichung (Entscheid von Dennis, 18.11.2026)

**Keine Web-App.** Qualität geht vor Reichweite: Godot exportiert Web nur mit
dem Compatibility-Renderer, das kostet Look (kein Forward+, kein SSAO, andere
Schatten). Das wird nicht gemacht.

Konsequenz: Wir bleiben bei Forward+, dürfen also alle Effekte nutzen, die der
Renderer hergibt. Die Shader-Tickets (T24-T27) brauchen **keine** Rücksicht auf
WebGL2 — Ausnahme bleibt nur, was ohnehin billiger ist.

Verteilung: nativer Export (T31) für Mac/Windows/Linux. Weitergabe an Dritte
per Datei, nicht per Link.

**Multiplayer steht ganz am Ende** und ist nicht eingeplant.


## M6 — Vierter Spielabend (19.11.2026)

Reihenfolge nach Nutzen, nicht nach Wunschliste:

1. **T40** Schritte auf Gras dumpfer (Klang-Feinschliff, klein)
2. **T41** Ein Tag dauert 2 Stunden statt 4 Minuten (eine Zahl, grosse Wirkung)
3. **T42** UI skaliert mit der Fensterhöhe (Retina-Lesbarkeit)
4. **T43** Gras wächst nicht mehr durch gebaute Böden (Fehler)
5. **T44** Tisch und Stuhl
6. **T45** Fackel (1 Holz + 1 Faser), Kerze aus Bienenwachs, Bienenkorb, nachts an / tagsüber aus
7. **T46** Dynamisches Wetter: Wolken, Regen, Schnee mit liegenbleibender Decke
8. **T47** Jahreszeiten (Temperatur, Feuchte, Schneegrenze, Tageslänge)

Wetter und Jahreszeiten stehen bewusst am Ende: Sie greifen in Biomasse,
Vegetation, Licht und Spielstand gleichzeitig ein und brauchen die stabile Basis
darunter.
