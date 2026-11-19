# Stand 19.11.2026

Zusammenfassung nach T37. Quellen: `docs/TICKETS.md` (je Ticket Umsetzung, Messwerte und Grenzen), `docs/roadmap.md`,
`docs/tech-tree.md`. Alle Commits sind lokal, **es wurde nichts gepusht**.

## Was ist das

Prozedurale offene Welt in Godot 4.7.2 (Forward+), Low-Poly ohne Textur-Assets: Höhenkarte, Biome, Meer und Seen, Vegetation,
Tag/Nacht, Laufen/Schwimmen, Sammeln, Bauen, Tech-Tree, Ruinen mit Fundstücken, Tutorial-Quest, Savegame. Rund 10 000 Zeilen
GDScript/Shader (Skripte, Daten, Tests), 66 Testfunktionen, Abnahme-Skripte in `tools/`.

## Fertig

**Welt und Gefühl (T0–T27, vor dieser Sitzung abgenommen, laut Ticketdatei):** Testrunner, Höhenfeld, Seen/Küste, Lauf-Controller
(Schritte, Schwimmen, Baumstämme blockieren), Tag/Nacht mit Mondlicht, Vegetation als MultiMesh (Bäume, Felsen in Haufen, Büsche,
Fern- und Nah-Gras), Ausrichtung am Untergrund und Formvarianten, Sammeln mit Nachwachsen, Bau-Raster mit Statik, begehbare Bauten,
Tür im Rahmen, Abriss, Dachrichtung, Nebel/Himmel/Sonnenscheibe, Gelände-, Wasser- und Gras-Wind-Shader.

**Seit T28 (diese Sitzung):**

| Ticket | Inhalt |
|---|---|
| T28 | Savegame (JSON, Version 2, Migration v0/v1 -> v2, atomar, `.bak`), Startmenü mit Seed-Eingabe, Autosave 60 s, F5 |
| T29 | Ernte-Feedback (Partikel, Popup, Kamerawackeln) und synthetisierter Sound (Wind, Schritte je Untergrund, Ernteklänge), `tools/sounds.sh` |
| T30 | Foto-Taste F12 (ohne HUD, kein Überschreiben) |
| T31 | Export-Presets Linux/Windows/macOS, `tools/export.sh`, Templates 4.7.2 installiert und geprüft |
| T32 | Grafische UI: Rohstoffleiste, Hotbar, Rezept-Panel (Tab), Mausbedienung und Tasten |
| T33 | Ruinen als POI (deterministisch, Mauerreste mit Kollision, Fundstück), Tutorial-Quest als Datensatz, Aufgabenkarte |
| T34 | Dekorative Blumen (ein MultiMesh, vier Farben, Fleckenverteilung) |
| T35 | Werkbank; `unlock` wird ausgewertet (`Unlocks`); Steinboden, Steinwand, Leiter, Fackel (mit Licht) |
| T36 | Fundstücke (Verwitterter Plan, Alte Werkzeugkiste) schalten Stufe 2 und 3 frei: Steinturm-Wand, Schieferdach, Fachwerkwand, Schräge Wand |
| T37 | Tech-Tree im Panel: eine Spalte je Stufe, Grundtexte, Fundzähler |
| T38 | Türblatt: öffnen/schließen per E, animiert, Kollision je Zustand, im Spielstand |
| T39 | Sichtweite an Felsen/Büschen/Fern-Gras entfernt (Knoten waren weit von der Kartenmitte unsichtbar), Kosten gemessen |

**Bedienung im Spiel:** WASD, Leertaste, Umschalt, Maus; E = ernten, Tür schalten, Fundstück mitnehmen; B = Baumodus (R dreht,
LMB setzt, RMB entfernt, 1–9 wählt); Tab = Rezept-Panel; F5 = speichern; F12 = Foto; M = Ton aus/an; Esc.

## Wie geprüft wird

`tools/test.sh` (headless, 66 Testfunktionen; ein Skriptfehler im Lauf macht ihn rot), `tools/render.sh` (Vollrender mit
Kennzahlen), Szenen-Checks mit echten Eingabeereignissen: `ui_check.sh`, `door_check.sh`, `bench_check.sh`, `fund_check.sh`,
`tree_check.sh`, `photo_check.sh`; `tools/export.sh`, `tools/sounds.sh`. **Letzter Stand (nach T37):** Tests grün, Vollrender
47 von 47 Checks, `ui_check` 14, `door_check` 9, `bench_check` 9, `fund_check` 12, `tree_check` 10, `photo_check` 0 Pixel
außerhalb der UI. Die Tests wurden bei jedem Ticket mit absichtlichen Fehlern auf Aussagekraft geprüft.

## Offene Grenzen

**Nie auf echter Hardware geprüft (der Server hat keine Audiokarte, keinen Mac, kein Windows):**
- **Sound** nur über Wellenform und Logik belegt, nicht gehört (T29). `tools/sounds.sh` schreibt WAVs zum Anhören.
- **Mac-Start:** `.app` mit Ad-hoc-Signatur ist erzeugt, Struktur geprüft, nie gestartet; ohne Notarisierung blockiert Gatekeeper
  (Wege im Bericht T31). Windows lief nur unter Wine. Linux-Export lief mit Render.
- **Der Export wurde zuletzt bei T31 gebaut und geprüft**; T32–T39 stecken noch in keinem exportierten Build (`tools/export.sh`
  neu laufen lassen und starten).
- **Bildrate auf einer GPU** nicht gemessen (nur llvmpipe, Software). Es gibt keine FPS-Anzeige im Spiel.
- **Echte Tastatur und Maus:** alle Eingabetests nutzen synthetische Ereignisse (echter Maus-Modus nur im Xvfb-Check geprüft).
- **Optik:** alle Bilder sind nur von mir beurteilt; Stil (Blumen, Ruinen, Tree-Symbole, Mauern als glatte Quader) ist Dennis' Urteil.

**Offene Designfragen:**
- **Nur zwei Fundstücke, aber bis zu 12 Ruinen:** weitere Ruinen sind leer (Ruine 0 und 1 tragen je eins).
- **Werkbank-Nähe** hängt am Spieler, nicht am Bauplatz; zusätzlich 4 m Höhentoleranz (meine Ergänzung).
- **Kosten** der neuen Rezepte habe ich gewählt, das Design nennt nur Werkbank (4 Holz + 4 Stein).
- Der Quest „Erste Schritte“ hat keinen Lohn; es gibt nur diesen einen Quest.

**Technische Grenzen:**
- **Draw-Calls:** jede Box eines Bau-Moduls ist ein eigenes Mesh (Leiter 7, Fachwerkwand 6); 5 Module kosten ca. +30 bis +42 Calls.
  Abhilfe: ein Mesh je Modul (wie bei den Ruinen).
- **T39:** ohne Sichtweite kostet der Kartenrand +19 % Bildzeit (llvmpipe), die Kartenmitte nichts; Chunking als Alternative beschrieben,
  nicht umgesetzt. Das Nah-Gras behält seine Sichtweite bewusst.
- **Keilwand/Schieferdach** kollidieren als umschließende Box; das Türblatt prüft beim Schließen nur den Durchgang, nicht den Schwenkbereich.
- **Leiter** ist nur ein Hindernis (kein Klettern), die **Fackel** brennt auch am Tag.
- **Panel** braucht Fensterbreite >= 1120 px; die Hotbar zeigt nur die ersten 9 der 14 Rezepte.
- **Headless-Tests** sehen weder AABB noch Instanzfarben/Transforms (Dummy-Renderer); das belegen nur die Render-Checks.
- **T24-Messwerte:** dieser Server liefert Nahbereich 2,5–2,9 % und Fernkontrast 0,586, auch am Abnahme-Stand `82c3a3b`; deine Abnahme
  nannte 1,24 % und 0,538 (Grenze 3 %). Die Abweichung kommt nicht aus den Änderungen seit T24.
- **Unbehandelt:** Pflanzenwackeln (später, auf Dennis' Wunsch), Wind in den Blumen, Gamepad- und Touch-Bedienung.

**Werkzeug-Befund:** `docs/TICKETS.md` wurde einmal von einem fremden Commit (`faaa59e`) mit einem Abschneide-Marker aus einem Tool-Output
beschädigt (T19–T23 fehlten); wiederhergestellt in `5625141`. Berichte stehen seither jeweils hinter ihrem Ticket.

## Als Nächstes

Vorschlag in dieser Reihenfolge:

1. **Spieltest auf dem Mac durch Dennis:** Sound hören, Hotbar/Panel/Türen/Fackel bedienen, Bildrate beurteilen. Dazu vorher
   `tools/export.sh mac` neu laufen lassen (aktueller Stand), Start ohne Signatur siehe T31.
2. **Entscheidung Fundstücke gegen Ruinen:** mehr Fundstücke (Daten in `data/funde.gd`, Rezepte brauchen dann eine Stufe) oder weniger Ruinen.
3. **FPS-Anzeige (z. B. F3)** und Messung auf dem Mac; danach entscheiden, ob T39-Chunking oder ein gröberes Fern-Mesh nötig ist.
4. **Ein Mesh je Bau-Modul** (senkt die Draw-Calls der Leiter, Fachwerkwand und Co.).
5. **Inhalt:** Leiter klettern, Pflanzenwackeln, ein zweiter POI-Typ (Lager) und weitere Quests mit Lohn; Hotbar-Belegung für mehr als 9 Rezepte.
6. **Roadmap neu schneiden:** Woche 1–3 sind abgeschlossen (T22–T33, dazu T34–T39 als Ergänzungen); `docs/roadmap.md` kennt noch keine Woche 4. Multiplayer bleibt ausdrücklich am Ende
   und nicht eingeplant.


## Nachtrag 19.11.2026, spät: Wetter, Jahreszeiten, Schnee auf Vegetation

| Ticket | Inhalt | Belegt durch |
|---|---|---|
| T46 | Wetter: klar / Regen / Schnee, Schneedecke wächst und taut, Sichtweite und Helligkeit folgen | 14 Checks (`weather_check`): Teilchen 0/5000/4000, Sicht 700/260/360 m, Weißanteil 0,23/0,75/0,79 |
| T47 | Jahreszeiten: Kalender, Temperatur, Schneegrenze, Tageslänge, Vegetationsfarbe, Niederschlagsart | `season_check`: Schneegrenze Winter 0,286 gegen Sommer 0,081; Tageslänge 8,5 h gegen 15,5 h |
| T48 | Schnee auf Vegetation: Gras frostig, Baumkronen oben weiß | `snowveg_check`: Krone oben 0,812 / unten 0,092 (Faktor 8,8), Kosten +1,9 % |
| T49 | Herbst deutlich sichtbar (nach Abnahme-Befund nachgebessert) | Rot/Grün Herbst 1,070 gegen Sommer 0,677 (Faktor 1,58), 61 % gelb-orange Vegetationspixel |

**Offene Grenzen der Nacht:** Wolken bewegen sich bei 2-Stunden-Tagen kaum sichtbar;
keine Wettergeräusche, kein Gewitter; Gras wächst bei Wetterwechsel nicht nach;
Bienenkorb-Wachsrate (1 pro 2 Spielstunden, Kappe 5) ist eine Annahme, keine Vorgabe;
Builds sind neu und enthalten T0–T49, macOS weiterhin ohne Notarisierung.
