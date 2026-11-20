# Stand 20.11.2026

Nachtrag zu `docs/stand-19-11.md`: Runde M7 (T50 bis T52), Runde M8 (T53 bis T57 samt T54-Nachtrag) die Reihe T58 bis T60 und Runde M10 (T61 bis T63 samt Nachträgen).
Quellen: `docs/TICKETS.md` (je Ticket Umsetzung, Messwerte
und Grenzen). Alle Commits sind lokal, **es wurde nichts gepusht**. Alle Tickets bis T63 sind abgenommen, der T63-Nachtrag ist umgesetzt und wartet auf Rückmeldung.

## Fertig

| Ticket | Commit | Inhalt | Abnahme |
|---|---|---|---|
| T50 | `a522894` | Debug-Menü (F3): Uhrzeit (Schieber, ±1 h, 02:00/12:00/22:00), Jahreszeit, Wetter (klar/bedeckt/Regen/Schnee), Schalter „Freies Wetter“. Esc schließt. Sperrt Spieler, Sammeln, Bauen und Forschen, solange es offen ist. Spielstand ändert sich nur um `hour` und `day`. | Test `_test_debug_panel`, `tools/debug_check.sh`, Render `34_debug_panel` |
| (Runner) | `eb0bdc1` | `tools/test.sh` schreibt in eine Datei statt in eine Shell-Variable (NUL-Bytes in Godots Leak-Warnungen schnitten `TESTS OK` ab). Von Dennis behoben, 5 von 5 Läufen grün. | |
| T51 | `cafebf9` | Wolken: Echtzeit-Zug nach Wind (`4 + 56 × Wind` m/s), `Weather.wind_at`, Verdichtung in den 6 Spielstunden vor Niederschlag (stetiger Übergang), Auflösung bei Schönwetter, dünne Wolken durchscheinender. Shader-Uniform `drift` heißt jetzt `offset`. | Zug 32 px bei Wind 0,1, dreifacher Wind Faktor 2,25; Deckung klar 0 %, Regen und Schnee 86 %; Bildzeit −1,0 % gegen den alten Shader (A/B); Render `35_clouds_clear`, `35_clouds_rain` |
| T52 | `60f1387` | Prozedurale Maserung der Bauteile (Holz, Stein), zwei Texturen im Code erzeugt, keine Dateien, Objekt-Triplanar im bestehenden `StandardMaterial3D`. Eine Materiallogik (`PieceMaterial`) für Module, Fachwerk, Türblatt, Möbel, Werkbank. | Kontrast Faktor 1,65, Helligkeit −7,6 %, Kanten 106 %, Draw-Calls 131 gegen 131, Bildzeit +1,8 %; Render `36_modules_plain` gegen `36_modules_textured` |

Neue Prüfskripte: `tools/debug_check.sh`, `tools/cloud_check.sh`, `tools/texture_check.sh` (je Xvfb/Vulkan).

## Bekannte Grenzen (M7)

- T51: Der gemessene Zug in 20 s liegt unter dem Soll (333 m gegen 416 m), weil das Messraster 8 px grob ist und nur horizontal
  gesucht wird. Der Verdichtungstest zählt nur Fronten mit drei klaren Vorabschnitten.
- T52: Kontrastfaktor knapp über der Schwelle (1,65 gegen 1,5), Helligkeit im unteren Drittel der Toleranz (−7,6 % von ±10 %).
  Stellschraube: Amplitude `grain` in `PieceMaterial.shade()`. Ruinen (`ruins.gd`) bleiben glatt, sie waren nicht Teil des Tickets.
- Bildzeitmessungen unter llvmpipe schwanken um einige Prozent.
- T50: F12-Foto nimmt das Debug-Menü mit auf, wenn es offen ist (es liegt nicht in der HUD-Ebene).

# Runde M8 (T53 bis T57), Rückmeldung aus dem echten Spiel

Je Ticket ein Durchgang mit Abnahme. Die Bauteil-Textur (T52) blieb unverändert, wie gewünscht.

| Ticket | Commit | Inhalt | Abnahme |
|---|---|---|---|
| T53 | `2a2ab81` | Regen und Schnee enden an gebauten Dächern (und Mauerkronen der Ruinen). Abdeckungskarte (80 × 80 Zellen zu 0,5 m um die Kamera, Höhe der obersten Dach-/Bodenfläche, Schrägen folgen der Dachfläche) im Niederschlags-Shader, kein zusätzlicher Draw-Call. | Teilchenzählung: unter dem Dach 0 von 181 (Regen) bzw. 0 von 164 (Schnee) sichtbar, im Freien 204 von 204 bzw. 144 von 144; Bild innen 0,0000 gegen 0,0053 ohne Abdeckung; Renders `37_rain_under_roof*` |
| T54 | `c8bb1c6` | Fadenkreuz in der Bildmitte (Canvas): neutral oder gültiges Ziel (größer, warm, Ring); aus bei offenem Panel/Debug-Menü. | Schwerpunkt auf 0,6 px an der Bildmitte; Render `38_crosshair` |
| T54-Nachtrag | `bf5753a` | Zielbestimmung per Blickstrahl (`Aim`): Ernten, Tür und Wachs wirken nur auf das Objekt unter dem Kreuz, Reichweite 3,5 m; Toleranz am Busch 20° bei 2 m, 13° bei 3 m. | Zwei Büsche, Blick ins Leere, 6 m, Strahl mit zwei Büschen; Render `38_crosshair_side` |
| T55 | `28132b7` | Dachschräge richtet sich auf einer Wand selbst nach außen aus (Traufe zur Wand, First innen), R übersteuert bis zur nächsten Auswahl. | Vier Wandrichtungen je 0° Abweichung; Render `39_roof_orient` |
| T56 | `bd738f4` | Eine Fackel, zwei Setzarten: Wandfläche angezielt = Wandfackel (verstecktes Rezept `walltorch`, 1,5 bis 2,5 m über dem Wandfuß), sonst stehend. | Wandfackel 1,75 m, keine Überlappung, 13:00 aus / 22:00 an (1,40), je 1 Holz + 1 Faser; Render `40_torch_wall` |
| T57 | `f8df2c5` | Fenster (Stufe 1, 3 Holz + 1 Stein): wie eine Wand gesetzt, durchsichtige Scheibe, blockiert, deckt Niederschlag im Volumen. | Scheibe 0,224 gegen Wand 0,933 Abweichung; Regen im Fenstervolumen 0 von 45; Renders `41_window_inside`, `22_ui_panel_window` |

Neue Prüfskripte: `rain_cover_check`, `crosshair_check`, `roof_orient_check`, `torch_check`, `window_check` (je `tools/*.sh`).

# Reihe T58 bis T60 (Entscheidung: Wildtiere, Werkzeuge, erster Gegner)

| Ticket | Commit | Inhalt | Abnahme |
|---|---|---|---|
| T58 | `278374b` | Wildtiere: Rehe an Waldrändern, Hasen auf Wiesen, deterministisch aus dem Seed (Seed 1337: 102 Tiere, 67 Rehe, 35 Hasen), Flucht vor dem Spieler, keine Hindernisse, zwei MultiMeshes ohne Sichtweite. | Flucht 6 auf 28 m (Reh) bzw. 21 m (Hase); 10 min im Revier und im Lebensraum; Tier bei 676 m Kartenabstand sichtbar; +2 Draw-Calls; Simulation 0,59 ms je Bild (mit LOD); Renders `42_wildlife*` |
| T59 | `91b0a4e`, `3524ca8` | Werkzeuge in der Hand: Handplatz mit Q (leer, Axt, Fackel), Ansichtsmodell, Hieb, zeitliches Ernten (leer 1,2 s, Axt Holz 0,4 s, Faser 0,6 s, Stein 0,9 s), Fackel leuchtet nachts, Herstellen im Panel (Axt 3 Holz + 2 Stein, Fackel 1 Holz + 1 Faser, Werkbank), im Spielstand. Panel-Spalte scrollt. | Axt 42 496 Pixel im unteren Drittel, Hieb 29 261 Pixel, Fackel tags 0,00 / nachts 1,40, Luma 0,244 gegen 0,083; Renders `43_tools_hand*` |
| T60 | `5666cde` | Erster Gegner: eine Kreatur je Ruine (ohne Tutorial-Ruine), Revier 18 m, tags träge, nachts aktiv, meidet Licht (Fackel 5,4 m), 3 Herzen für den Spieler, Ohnmacht statt Tod (Startpunkt, Inventar unverändert). | Revier nie verlassen (18,0 m in 20 min); Nacht 661 m gegen Tag 112 m (5,9×); ohne Licht Ohnmacht, mit Fackel Abstand 5,4 m; 3 Axt-Treffer, leere Hand 0; Renders `44_creature*` |
| T61 | `4534af3` | Linksklick = Hieb: Axt erntet Baum/Fels/Busch in einem Hieb (0,22 s statt 0,4 s per E), trifft Kreaturen; Fackel schlägt schwächer, leere Hand nichts, E bleibt. Nachtrag Treffer sichtbar: Aufblitzen 0,15 s, Rückstoß 1,5 m, Trefferklang, Lebensanzeige bis 8 m. | Reichweite 3,5 m (Ernte) / 2,6 m und ±37° (Kreatur), Schaden Axt 2 / Fackel 1 (Kreatur 6 HP); Render `46_hit_feedback` |
| T62 | `9fb4f51` | Eine Fackel, ein Rezept (`torch`): Q stellt sie beim ersten Wechsel her, Bauen setzt sie (steht oder hängt), alte Stände laden unverändert. | Nacht 1,40 / Tag 0 für Hand und gesetzt |
| T63 | `f048c93` | Schneetreiben: Flocken 4000 → 2000, Fall 1,3 → 0,9 m/s, Decke nach 20 Spielminuten 0,16 → 0,80. Ernte-/Bauzeiten schon vorher wetterunabhängig. | Renders `45_snow_before` / `45_snow_after` |
| T63-Nachtrag | `5a0a114` | Erntedauer klar gegen Schnee: 3 Läufe je Fall, Abweichung 0,00 %. Ernten (E halten) zeigt Fortschrittsring am Kreuz, Ziel wackelt, Loslassen/Wegsehen bricht sichtbar zurück. | `harvest_check`, Render `47_harvest_progress` |

Neue Prüfskripte: `wildlife_check`, `hand_check`, `creature_check`, `snow_check`, `harvest_check`.

## Bekannte Grenzen (M8 und T58 bis T60)

- Ein senkrechtes Fenster hält Regen nur im 0,25-m-Rahmenvolumen auf; trocken bleibt der Raum durch das Dach (T53). Pro Zelle zählt nur die oberste Fläche
  (zwei Dachebenen übereinander sind ein späterer Fall). Bäume decken nicht.
- Ein Dach ist 4 × 4 m; ein Walmdach mit Neigung nach allen vier Seiten ist mit dem Prisma-Modul nicht möglich. Dächer ohne Wand darunter richten sich nicht aus.
- Ernten, Tür und Wachs zielen auf den Strahl; Bäume trifft man am Stamm (3 m Strecke), nicht an der Krone. Erntepunkte werden von Wänden nicht verdeckt.
- Wandfackel: Setzart allein durch den Zielpunkt, Höhe in 0,25-m-Schritten.
- Tiere und Kreaturen: Boxen ohne Beinanimation, kein Wegfinden (Sackgasse = Stillstand), nicht gespeichert (neu aus dem Seed). Tiere schlafen nachts nicht.
- Hand-Modell hängt an der Kamera und kann in Wänden verschwinden. Wichtig beim Lesen von Echtzeit: Unter llvmpipe dauert ein Bild ca. 0,6 s,
  das Ernten „4,4 s“ im Bildcheck ist Echtzeit, die Spieldauer ohne Werkzeug ist 1,2 s.
- Zeitliches Ernten (E) muss gehalten werden (T63-Nachtrag); Wackeln ist ein Kippen der Instanz, kein Kronenrauschen. Handfackel ist nach dem Herstellen dauerhaft (nicht verbrauchbar).
- Kreatur: kein Bett-Modul (man wacht immer am Startpunkt auf), Herzen nach dem Laden voll, Sicht nur Entfernung (hinter Mauern bleibt sie hängen), kein Waldstück-Revier.
- Messwert zur Simulationszeit der Tiere: Doku und Bericht nennen 0,59 ms, die Rückmeldung 0,42 ms; Ursache nicht geklärt, Messung unter llvmpipe schwankt.
- F12-Foto nimmt das Debug-Menü mit auf, wenn es offen ist (aus T50, unverändert).

## Offen

- Nichts begonnen, nichts gepusht. Alle Commits liegen lokal auf `master`.
- Nächste Schritte entscheidet Dennis: Rückmeldung aus dem Spiel zum T63-Nachtrag (E halten statt tippen), danach eine neue Runde (Kandidaten aus den Grenzen: Bett-Modul,
  Wildtiere speichern, zwei Dachebenen).
