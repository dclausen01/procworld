# Stand 20.11.2026

Nachtrag zu `docs/stand-19-11.md`: Runde M7, Tickets T50 bis T52. Quellen: `docs/TICKETS.md` (je Ticket Umsetzung, Messwerte
und Grenzen). Alle Commits sind lokal, **es wurde nichts gepusht**. Alle drei Tickets sind abgenommen. Offen ist nur die
Rückmeldung von Dennis aus dem Spiel; bis dahin wird nichts Neues begonnen.

## Fertig

| Ticket | Commit | Inhalt | Abnahme |
|---|---|---|---|
| T50 | `a522894` | Debug-Menü (F3): Uhrzeit (Schieber, ±1 h, 02:00/12:00/22:00), Jahreszeit, Wetter (klar/bedeckt/Regen/Schnee), Schalter „Freies Wetter“. Esc schließt. Sperrt Spieler, Sammeln, Bauen und Forschen, solange es offen ist. Spielstand ändert sich nur um `hour` und `day`. | Test `_test_debug_panel`, `tools/debug_check.sh`, Render `34_debug_panel` |
| (Runner) | `eb0bdc1` | `tools/test.sh` schreibt in eine Datei statt in eine Shell-Variable (NUL-Bytes in Godots Leak-Warnungen schnitten `TESTS OK` ab). Von Dennis behoben, 5 von 5 Läufen grün. | |
| T51 | `cafebf9` | Wolken: Echtzeit-Zug nach Wind (`4 + 56 × Wind` m/s), `Weather.wind_at`, Verdichtung in den 6 Spielstunden vor Niederschlag (stetiger Übergang), Auflösung bei Schönwetter, dünne Wolken durchscheinender. Shader-Uniform `drift` heißt jetzt `offset`. | Zug 32 px bei Wind 0,1, dreifacher Wind Faktor 2,25; Deckung klar 0 %, Regen und Schnee 86 %; Bildzeit −1,0 % gegen den alten Shader (A/B); Render `35_clouds_clear`, `35_clouds_rain` |
| T52 | `60f1387` | Prozedurale Maserung der Bauteile (Holz, Stein), zwei Texturen im Code erzeugt, keine Dateien, Objekt-Triplanar im bestehenden `StandardMaterial3D`. Eine Materiallogik (`PieceMaterial`) für Module, Fachwerk, Türblatt, Möbel, Werkbank. | Kontrast Faktor 1,65, Helligkeit −7,6 %, Kanten 106 %, Draw-Calls 131 gegen 131, Bildzeit +1,8 %; Render `36_modules_plain` gegen `36_modules_textured` |

Neue Prüfskripte: `tools/debug_check.sh`, `tools/cloud_check.sh`, `tools/texture_check.sh` (je Xvfb/Vulkan).

## Bekannte Grenzen

- T51: Der gemessene Zug in 20 s liegt unter dem Soll (333 m gegen 416 m), weil das Messraster 8 px grob ist und nur horizontal
  gesucht wird. Der Verdichtungstest zählt nur Fronten mit drei klaren Vorabschnitten.
- T52: Kontrastfaktor knapp über der Schwelle (1,65 gegen 1,5), Helligkeit im unteren Drittel der Toleranz (−7,6 % von ±10 %).
  Stellschraube: Amplitude `grain` in `PieceMaterial.shade()`. Ruinen (`ruins.gd`) bleiben glatt, sie waren nicht Teil des Tickets.
- Bildzeitmessungen unter llvmpipe schwanken um einige Prozent.
- T50: F12-Foto nimmt das Debug-Menü mit auf, wenn es offen ist (es liegt nicht in der HUD-Ebene).

## Offen

- Rückmeldung von Dennis zu F3-Menü, Wolken und Bauteil-Textur im laufenden Spiel.
- Nichts begonnen, nichts gepusht.
