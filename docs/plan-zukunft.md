# Zukunftsplan: Inseltypen, Baumarten, Gegner und Fortschritt (Entwurf, 05.12.2026)

Dennis (05.12.2026): „… und gerne auch die ganzen Ideen für die Zukunft (verschiedene
Inseltypen, Baumtypen usw., neue Gegner …) konkretisiert und geplant."

Dieses Dokument bündelt die verstreuten Ideen aus `design-next.md`,
`design-archipel-motivation.md`, `design-inventar-wissen.md`, `world-variety.md`,
`tech-tree.md` und den offenen Tickets zu **einem** Plan mit Zahlen, Abhängigkeiten und
Reihenfolge. Die zugehörigen Tickets stehen in `docs/TICKETS.md` unter
**M40 — Zukunftsplan** (T300–T335).

**Status: Entwurf. Nichts davon wird gebaut, bevor Dennis die Etappe freigibt.**
Die offenen Fragen stehen in Abschnitt 8.

**Nummernkreis:** T300–T340 ist für diesen Plan reserviert (06.12.: ab T341 vergibt Hermes fortlaufend), damit parallel geschriebene
Tickets (T255 ff.) nicht kollidieren. Wer hier weitermacht (Hermes, Claude), nimmt die
nächste freie Nummer **in diesem Kreis**.

---

## 1. Ausgangslage (aus der Quelle, nicht aus dem Kopf)

| Bereich | Stand heute | Quelle |
|---|---|---|
| Segmente | Gitter −2..+2 → **25 Segmente**, Landfläche je Segment `land_m` 10 000 m Gitter, Meer 1 500 m | `segments.gd:19,21,51` |
| Unterschiede je Segment | nur Umriss und Relief aus `segment_seed`; Farben, Bäume, Kreaturen sind überall gleich | `segments.gd`, `height_field.gd:689` |
| Biomfarbe | aus Höhe, Feuchte, Neigung; Schnee ab **165 m**, im Winter bis **100 m** tiefer | `height_field.gd:689`, `seasons.gd:13–14` |
| Bäume | **eine** Nadelbaumform in **2** Varianten (Kegelstufen), Büsche und Felsen je 2 Varianten | `vegetation.gd:53,602` |
| Ernte | Holz **3**, Stein **3**, Faser **2** je Ernte | `gathering.gd:22` |
| Wildtiere | Reh, Hase (keine Gefahr) | `wildlife.gd:19–20` |
| Gegner | Nachtkreatur 6 HP · Steinläufer 10 · Ruinenwächter 14 · Schattenwolf 8 (4 je Segment) · Bergriese 40 (2 je Segment) | `creatures.gd:13,46,70,102,115,118,130` |
| Varianten | vier Farbstufen, Leben ×0,7 / 1,0 / 1,4 / 2,0 | `creature_sim.py:58` (T154) |
| Gegner-KI | Zustände `rest/patrol/chase/stun/dead`, A* um Module (T223), Pfeil-Ausweichen (T161), Reizung nach Treffer (T224). **Kein** Rudel, kein Flankieren, kein Rückzug bei wenig Leben, keine Pausen in der Jagd | `creature_sim.py:29,226,67,25` |
| Beute | Schattenzahn, Wolfsfell, Steinsplitter ×2, alte Münze, Felsherz | `loot.gd:10` |
| Pläne/Fundstücke | 7: Verwitterter Plan, Werkzeugkiste, Zimmermann, Karte, Bernsteinherz, Steinmetz, Brunnenbauer — **nur** in Segment (0,0) und (1,0) | `funde.gd:8–18,43` |
| Quests | nur das Tutorial; **keine Belohnungslogik** | `quests.gd:9` |
| Hub | Zustand je Segment autoritativ (T188a erledigt) | `creature_sim.py:83` |

**Folgerung:** 23 von 25 Segmenten haben heute keinen eigenen Grund, sie zu besuchen.
Sie sehen aus wie die Heimat und tragen dieselben Gegner. Genau das soll dieser Plan
ändern, ohne neue Grundsysteme zu erfinden: Fast alles hier sind **Parameter aus dem
Segment-Seed** und **Daten** in vorhandenen Tabellen.

### Was Hermes gerade abarbeitet (Etappe 0, wird hier nicht angefasst)

Offene Tickets ohne Erledigt-Eintrag (Stand `master` 2faeb13, Build 2921):
T236 Spielerfiguren · T237 Bau-Gitter · T238 Mitspieler auf der Karte · **T239 Schmiede** ·
**T241 Explosivpfeile** · T243 Insel verschwindet · **T246 Baupläne** · **T247 Angeln** ·
**T248 Organische Inselformen** · T249/T250 Welten anlegen · T251 Gras nachts · T252 Stufe 3 ·
T253 Release-Pakete · T254 Wächter an der Reviergrenze · T188b Vielfalt (wird durch T300–T304 und T306
ersetzt, siehe dort).

Fett = Ticket, auf das dieser Plan aufbaut. **T248 ist die wichtigste Voraussetzung**
(organische Form, Versionsschlüssel `coast` im `gen`).

---

## 2. Leitlinien (Entscheidungen von Dennis, nicht neu verhandeln)

1. **Ruhiges Erkunden** bleibt der Kern — kein Zeitdruck, keine Level, keine Loot-Tabellen
   (`design-next.md` Abschnitt 2, `design-archipel-motivation.md` „Was ich nicht empfehle").
2. **Pläne nur auf den ersten Inseln**, danach ortsgebundene Ziele (27.11.2026).
3. **Je Insel höchstens ein Herz** als Belohnung (27.11.2026).
4. **Skalierend statt Gruppenzwang:** allein schaffbar, in der Gruppe leichter (29.11.2026).
5. **Alles aus dem Segment-Seed**, deterministisch, Hub autoritativ je Segment (T188).
6. **Keine Asset-Dateien**: Formen aus Primitiven im Skript (wie Boot, Drachen, Figuren).
7. **Drache als Boss nur auf einer fernen Insel**, ausdrücklich „später" (29.11.2026).

---

## 3. Inseltypen

Zwei Achsen, beide aus dem Segment-Seed: **Klima** (wie die Insel aussieht und was wächst)
und **Form** (wie die Küste läuft, aufbauend auf T248). Daraus ergeben sich sechs
Inseltypen. Die Heimat und die Nachbarinsel bleiben fest, damit die Pläne-Verteilung aus
T198 gültig bleibt.

### 3.1 Die sechs Typen

| Typ | Klima | Form | Bäume (Anteile) | Schnee ab | Eigene Ressource | Gegner-Schwerpunkt | Ziel auf der Insel |
|---|---|---|---|---|---|---|---|
| **Heimat** (0,0) | gemäßigt | wie heute / T248 | Fichte 60, Eiche 25, Birke 15 | 165 m | — | wie heute | Pläne Stufe 2–3, Bernsteinherz |
| **Mischwald** | gemäßigt | Hauptinsel | Eiche 40, Buche 30, Birke 15, Fichte 15 | 165 m | **Honig ×2**, Flachs | Nachtkreatur, Wolf | Bauwerk: Aussichtsturm |
| **Nordinsel** | nordisch | Fjord (lange Buchten) | Fichte 50, Kiefer 30, Birke 20 | **120 m** | **Frostkristall** (ganzjährig; Eiskristall gibt es im Winter überall), Harz ×2 | **Frostwolf-Rudel** (T331) | NSC: Fallensteller |
| **Tropeninsel** | tropisch | Atoll / Lagune | Palme 55, Baumfarn 25, Mangrove 10, Bambus 10 | kein Schnee | **Bambus**, Kokosnuss | **Krabbenpanzer** (T330), Sumpfechse (T332) | Bauwerk: Leuchtturm |
| **Felsinsel** | nordisch/gemäßigt | Hochinsel, steile Klippen | Kiefer 60, Fichte 40, nur 40 % der Dichte | 140 m | **Erzadern ×3** (T239) | Steinläufer, **Klippenadler** (T333) | Gipfelrätsel |
| **Moorinsel** | gemäßigt feucht | flach, viele Seen | Birke 40, Weide 30, Totbaum 30 | 165 m | **Torf** (Brennstoff), Pilze ×2 | Sumpfechse (T332), Irrlicht (nachts) | NSC: Kräuterfrau (Kräuter, T321) |
| **Vulkaninsel** | heiß | Kegel mit Krater | Totbaum 70, Kiefer 30, Dichte 25 % | kein Schnee | **Schwefel ×3**, Obsidian | **Glutgeist** (T334), **Drache** (T335) | Boss |

**Gegner-Schwerpunkt** heißt: Die Art kommt dort **zusätzlich** oder **häufiger** vor. Dazu
prägt jeder Typ Farbe, Stärke und Spezialisierung aller Gegner (Abschnitt 5.1b, T306).

### 3.2 Zuordnung zu den Segmenten (deterministisch)

- (0,0) = Heimat, (1,0) = Mischwald — fest (Pläne T198).
- **Ring 1** (die 8 Segmente um die Heimat, Chebyshev-Abstand 1, ohne (1,0)): je **mindestens
  eine** Nord-, Tropen- und Felsinsel; Rest gewichtet Mischwald 40 / Nord 20 / Tropen 20 /
  Fels 10 / Moor 10.
- **Ring 2** (16 Segmente): gewichtet Mischwald 20 / Nord 20 / Tropen 20 / Fels 15 / Moor 15 /
  Vulkan 10, aber **genau eine** Vulkaninsel je Welt, und zwar in Ring 2.
- Verfahren: `splitmix64(base, i, j)` liefert die Rangfolge; zuerst werden die Pflichttypen
  den Segmenten mit dem kleinsten Hash zugeteilt, dann der Rest nach Gewicht. So bleibt die
  Zuordnung eine reine Funktion des Welt-Seeds, ohne Laden der Nachbarn (Silhouetten).
- **Alte Welten:** Der Typ hängt am Versionsschlüssel im `gen` (wie `coast` in T248).
  Gespeicherte Welten ohne Schlüssel bleiben überall „gemäßigt wie heute".

### 3.3 Klima-Parameter (was sich technisch ändert)

| Parameter | nordisch | gemäßigt | tropisch | heiß (Vulkan) | heute benutzt in |
|---|---|---|---|---|---|
| Grasfarbe (feucht) | (0,30; 0,40; 0,24) | (0,20; 0,38; 0,16) | (0,16; 0,46; 0,12) | (0,28; 0,26; 0,20) | `height_field.gd:690` |
| Sand am Wasser | grau, schmal | wie heute | **weiß, 2× breit** | schwarz (Asche) | `terrain.gdshader` |
| Schneegrenze Basis | 120 m | 165 m | aus | aus | `seasons.gd:13` |
| Winterabsenkung | 100 m (→ 20 m im Winter) | 100 m | 0 | 0 | `seasons.gd:14` |
| Regen/Schnee-Gewicht | Schnee ×2 | wie heute | Regen ×1,5, kein Schnee | trocken ×0,3 | `weather.gd` |
| Temperatur-Versatz (Regen oder Schnee, später Abschnitt 6, B) | −11 °C (Fels −3) | 0 | +10 °C | +6 °C | neu (T301) |
| Farbton-Offset je Segment | ±8°, Sättigung ±6 % (T188 Stufe 2) | | | | neu |

---

## 4. Baumarten

Heute gibt es einen Nadelbaum in zwei Fassungen. Geplant sind **zehn Arten**, alle aus
Primitiven (Kegel, Zylinder, abgeflachte Ikosphären für runde Kronen — passt zum Wunsch
„runder", siehe Thread „Grafik runder gestalten"). **Höchstens vier Arten je Insel**, damit
je Kachel höchstens vier Baum-MultiMeshes entstehen (heute zwei).

| Art | Form (Primitiven) | Höhe | Stamm-Ø (Kollision) | Ernte | Jahreszeit | Inseltypen |
|---|---|---|---|---|---|---|
| Fichte (heute V0) | 2 Kegel, 8 Seiten | 9–11 m | 0,35 | 3 Holz | immergrün | Heimat, Nord, Mischwald, Fels |
| Tanne breit (heute V1) | 3 flache Kegel | 7–8 m | 0,35 | 3 Holz | immergrün | wie Fichte |
| **Kiefer** | hoher kahler Stamm, Schirmkrone aus 2 flachen Ellipsoiden | 10–13 m | 0,30 | 3 Holz + **1 Harz** je 3. Ernte | immergrün | Nord, Fels, Vulkan |
| **Birke** | weißer Stamm mit schwarzen Ringen, schmale ovale Krone | 8–10 m | 0,22 | 2 Holz + 1 Faser (Rinde) | **Herbst gelb, Winter kahl** | Heimat, Nord, Moor, Mischwald |
| **Eiche** | kurzer dicker Stamm, Krone aus 4 Kugeln | 8–11 m | 0,45 | **4 Holz** | Herbst braun-orange, Winter kahl | Heimat, Mischwald |
| **Buche** | glatter grauer Stamm, hohe ovale Krone aus 3 Kugeln | 11–14 m | 0,38 | 3 Holz | Herbst kupfer, Winter kahl | Mischwald |
| **Weide** | geneigter Stamm, hängende Krone (Kegel nach unten) | 6–8 m | 0,35 | 2 Holz + 2 Faser | Herbst gelb | Moor (nur am Ufer ≤ 8 m) |
| **Palme** | gebogener Stamm aus 6 Segmenten, 7 Wedel (flache Dreiecke) | 7–10 m | 0,25 | 2 Holz + **1 Kokosnuss** | immergrün | Tropen |
| **Mangrove** | 5 Stelzwurzeln, runde Krone | 4–6 m | 0,30 | 2 Holz | immergrün | Tropen (Flachwasser bis 0,5 m) |
| **Bambus** | Horst aus 5–9 Halmen mit Knoten | 5–8 m | 0,6 (Horst) | **3 Bambus** | immergrün | Tropen |
| Baumfarn (Unterwuchs) | kurzer Stamm, 8 Wedel | 2–3 m | 0,15 | 2 Faser | immergrün | Tropen |
| **Totbaum** | Stamm + 2–3 Aststummel, dunkelgrau | 5–8 m | 0,30 | 2 Holz | — | Moor, Vulkan |

**Neue Rohstoffe aus Bäumen:** Kokosnuss (Nahrung **und** Rohstoff: essen gibt ¼ Herz
sofort, ersetzt Wasser im Eintopf, die Schale gibt **2 Faser**; Entscheid Dennis 05.12.), Bambus (leichtes Baumaterial für eine dritte Plan-Welle, siehe 6). Beide sind
**Material**, keine Werte (wie Wasser).

**Laub im Jahreslauf:** Laubbäume tragen die Jahreszeit sichtbar: Frühjahr hellgrün,
Sommer satt, Herbst Laubfarbe, Winter kahl (Krone 0 % sichtbar, Äste als 3 dünne Zylinder).
Umsetzung über eine Instanzfarbe im Baum-Shader (`tree.gdshader`), **kein** Neuaufbau der
Kacheln beim Wechsel.

---

## 5. Gegner: klüger und neu

### 5.1 Klüger (gleiche Gegner, besseres Verhalten)

Heute laufen die Gegner auf direktem Weg zum Spieler, bis sie ihn verlieren
(`creature_sim.py`, Zustand `chase`). Das wirkt mechanisch. Der Plan verbessert das in
**fünf messbaren Schritten**, alle im Hub (Python, je Segment autoritativ) mit derselben
Formel im Client (`creatures.gd`), wie es T149/T223 vormachen.

| Schritt | Verhalten | Messgröße | Ticket |
|---|---|---|---|
| 0 | Messstand: 20 Begegnungen je Art aufzeichnen (Weg, Abstand, Treffer, Dauer) | Ausgangswerte | T310 |
| 1 | **Bogen statt Linie:** seitlicher Versatz beim Anlaufen (±25°), kurze Pausen nach einem Schlag (0,6–1,2 s, umkreisen statt draufbleiben) | Krümmung des Anlaufwegs, Anteil Zeit in direkter Linie | T311 |
| 2 | **Suchen und Rückzug:** verliert er den Spieler, läuft er zur letzten Sichtung und sucht 8 s (heute nur nach Pfeiltreffer, T224); unter 25 % Leben zieht er sich zurück und regeneriert 1 HP je 10 s | Weg zur letzten Sichtung, Rückzugsquote | T312 |
| 3 | **Gruppen:** bis zu 3 Gegner im Umkreis 20 m stimmen sich ab — einer greift an, die anderen umkreisen und flankieren (Winkelabstand ≥ 90°) | Winkelverteilung der Angreifer um den Spieler | T313 |
| 4 | **Koop-Skalierung:** Leben × (1 + 0,5 · (n−1)) für n Spieler im 40-m-Umkreis beim Aggro, gleichzeitige Angreifer +1 je zweitem Spieler | HP und Angreiferzahl bei 1/2/3 Spielern | T314 |

**Bewusst nicht:** Lernen über Sitzungen, Schwierigkeitsstufen im Menü, Fernkampf für alle.

### 5.1b Prägung je Inseltyp (Wunsch Dennis, 05.12.2026)

Jeder Inseltyp prägt **alle** Gegner, die dort leben: eigene Farbe, eigene Stärke, **eine**
Spezialisierung. Die Prägung multipliziert sich mit der Entfernungsvariante aus T154
(A–D); Deckel: Leben-Faktor gesamt **≤ 2,5**, Schaden-Faktor gesamt **≤ 2,0**. Heimat bleibt
unverändert (alles ×1,0), Mischwald ist die Bezugsgröße.

| Inseltyp | Farbe (Körper / Akzent) | Leben | Tempo | Schaden | Spezialisierung | Mechanik (vorhandene Bausteine) |
|---|---|---|---|---|---|---|
| Heimat | wie heute | ×1,0 | ×1,0 | ×1,0 | — | — |
| Mischwald | Moosgrün / Rindenbraun | ×1,0 | ×1,0 | ×1,0 | **Lauern**: rastet am Waldrand, Sicht tags 8 m statt 5 | Sichtweite (`SIGHT_DAY`) |
| Nord | Reifweiß / Eisblau | ×1,2 | ×0,9 | ×1,0 | **Frostbiss**: Treffer bremst den Spieler 2 s auf 70 % Tempo; auch tagsüber wach | Tempo-Faktor wie Schild (T149) |
| Tropen | Blattgrün / Gelb gefleckt | ×0,85 | ×1,15 | ×1,0 | **Giftbiss**: 3 s nach dem Treffer 1 Viertel extra; verfolgt auch ins Wasser | Viertel (T158), Schwimmen |
| Fels | Schiefergrau / Quarzweiß | ×1,3 | ×0,85 | ×1,0 | **Steinhaut**: Pfeile machen nur halben Schaden, Axt voll | Schaden je Werkzeug (T161) |
| Moor | Torfbraun / Olivgrün | ×1,0 | ×1,0 | ×1,0 | **Nebelgänger**: nachts erst ab 8 m sichtbar (ausgeblendet), Pfeil-Ausweichen +0,1 | Sichtbarkeit wie Schattenwolf (T153) |
| Vulkan | Rußschwarz / Glutorange (leuchtet) | ×1,4 | ×1,0 | ×1,3 | **Glut**: Treffer brennt nach, 1 Viertel nach 2 s; Wasser (≥ 0,6 m) löscht | Viertel (T158), Wassertiefe |

**Welche Arten wo leben** (Anzahl je Segment; heute überall: Nachtkreaturen, Steinläufer,
Wächter an Fundruinen, 4 Wölfe, 2 Riesen):

| Inseltyp | Nachtkreatur | Steinläufer | Schattenwolf | Bergriese | Eigene Art (5.2) |
|---|---|---|---|---|---|
| Mischwald | wie heute | wie heute | 4 | 2 | — |
| Nord | ½ | wie heute | **ersetzt** durch Frostwolf-Rudel | 2 | Frostwolf-Rudel |
| Tropen | wie heute | ½ | **ersetzt** durch Sumpfechsen | 1 | Krabbenpanzer, Sumpfechse |
| Fels | ½ | **×2** | 2 | **3** | Klippenadler |
| Moor | **×1,5** | ½ | 4 | 1 | Sumpfechse |
| Vulkan | ½ | wie heute | 0 | 2 | Glutgeist, Drache |

Ticket: **T306**.

### 5.2 Neue Gegner

Jeder neue Gegner bringt **eine** neue Spielidee, die vorhandene Werkzeuge belohnt, und
lebt an **einem** Inseltyp (Abschnitt 3). Werte in derselben Größenordnung wie die
heutigen Arten (6–40 HP, 1–3 Schaden).

| Gegner | Insel | Leben | Tempo | Angriff | Neue Idee | Beute | Ticket |
|---|---|---|---|---|---|---|---|
| **Krabbenpanzer** | Tropen (Strand) | 12 | 1,5 seitwärts | Zange 1,5 m, 1 Schaden | **Panzer vorn**: frontal 0 Schaden (Schild-Kegel umgekehrt, 45°), von hinten ×2 | Panzerplatte → Schild-Veredelung (T325) | T330 |
| **Frostwolf-Rudel** | Nord | 8 (Leitwolf 12) | 5,0 | Biss 2,2 m, 2 Schaden | **Rudel aus 3–4** mit Leitwolf, nutzt T313; fällt der Leitwolf, flieht der Rest | Frostfell → Schild-Veredelung (T325) | T331 |
| **Sumpfechse** | Moor, Tropen | 12 | 1,0 an Land, 4,0 im Wasser | Schnappen 2 m, 2 Schaden | **Lauert getaucht** (nur Augen sichtbar), greift am Ufer an | Echsenhaut → Bogen-Veredelung (T325) | T332 |
| **Klippenadler** | Fels | 6 | 9,0 im Flug | Sturzflug, 2 Schaden | **Erster Flieger**: in der Luft nur mit Bogen treffbar, nach dem Sturz 1,5 s am Boden verwundbar | Feder → Bogen-Veredelung (T325) | T333 |
| **Glutgeist** | Vulkan | 10 | 2,0 | Feuerstoß 4 m Fläche, 2 Schaden, Vorwarnung 1,2 s | **Feuer**: Schild hilft nicht (außer Feuerschild, T325); Wasser löscht (Spieler im Wasser 0 Schaden) | Glutstein → Axt-Veredelung (T325), Brennstoff | T334 |
| **Drache** (Boss) | Vulkan, einmal je Welt | 750 | 4,0 / 14 im Flug | Feuerschlag 9 m, 3 Schaden, Vorwarnung 1,8 s | **Boss mit Flugphasen**, nutzt Adler-Flug (T333) und Feuer (T334) | Drachenschuppe → **Feuerschild** (T325) | T335 |
| Irrlicht (nur notiert) | Moor, nachts | — | — | keiner | lockt vom Weg ab, flieht | — | später |

Der Drache folgt den vorgemerkten Zahlen aus `design-archipel-motivation.md`
(„~600–900"); hier **750**. Rechnung: Mit Stahlbogen (T239, 5 Schaden) sind das allein
**150 volle Treffer** — viel, aber mit Explosivpfeilen (T241, 4 Fläche) und Axt am Boden
machbar. In der Gruppe wächst das Leben mit T314, die Arbeit verteilt sich aber.

---

## 6. Fortschritt: wie das ineinandergreift

Die bisherigen Entwürfe (Kräuter A, Temperatur B, Rucksack, Wissensbuch, God Mode, dritte
Plan-Welle) hängen alle an denselben zwei Dingen: **Inseln mit eigener Ressource** und
**Quests mit Belohnung**. Deshalb stehen diese beiden in der Reihenfolge vorne.

```
T248 Organische Form ──┐
                       ▼
                 T300 Inseltyp je Segment ──► T301 Klima-Parameter ──► T305 Inselformen (Fjord, Atoll, Hochinsel, Krater)
                       │                         │
                       ▼                         ▼
              T302/T303 Baumarten ──► T304 Laub im Jahreslauf
                       │
                       ▼
              T320 Ortsgebundene Ressourcen ──► T321 Kräuter je Jahreszeit ──► T336 Temperatur (B)
                       │                                                    
                       ▼
              T322 Inselquests mit Belohnung ──► T323 Bauwerk-Ziel (Leuchtturm/Aussichtsturm)
                       │                    └──► T324 NSC je Insel
                       ▼
              T337 Wissensbuch ──► T338 Rucksack ──► T339 God Mode (Wanderer I–III)

T310 KI-Messstand ──► T311 Bogen/Pausen ──► T312 Suchen/Rückzug ──► T313 Gruppen ──► T314 Koop-Skalierung
                                                                         │
T300 + T313 ──► T330 Krabbe, T331 Frostwolf-Rudel, T332 Sumpfechse       │
T300 ──► T333 Klippenadler (erster Flieger) ──┐                          │
T239 Schmiede + T241 Explosivpfeile ──► T334 Glutgeist ──► T335 Drache ◄─┘
```

### 6.1 Tech Tree: neue Stufen und Zweige

Der Tree (`tech-tree.md`) bekommt keine Punkte und keine Forschung — neue Rezepte hängen
wie bisher an `unlock` (`start`, `werkbank`, `fundstueck`). Neu ist nur eine vierte Art:

```gdscript
{ "art": "material", "id": "bambus" }   # verfügbar, sobald man das Material einmal hatte
```

Damit schalten **ortsgebundene Ressourcen** Rezepte frei, ohne neue Pläne in die Welt zu
streuen (Leitlinie 2).

| Stufe | Freischaltung | Rezepte (Vorschlag) | Ticket |
|---|---|---|---|
| 8 Schmiede | T239: Schmelzofen an der Werkbank | Eisen-/Stahl-Aufwertung (T239), dazu Bogen-Veredelung **Eisenspitzen** (T325) | T239, T325 |
| 9 Bambus | Material `bambus` (Tropen) | Bambusboden (leicht, 2 Bambus), Bambuszaun, Floß | T320 |
| 10 Eis | Material `frost_crystal` (Frostkristall, Nord) | **Eisvitrine** (Zier, leuchtet kalt), Bogen-Veredelung **Frostsehne** (T325); die vorhandene Eislampe `icelamp` bleibt unverändert | T320, T325 |
| 11 Torf | Material `torf` (Moor) | Torf als Brennstoff im Ofen (1 Torf = 2 Holz), Räucherofen | T320 |
| 12 Obsidian | Material `obsidian` (Vulkan) | Axt-Veredelung **Obsidianschneide** (T325) | T320, T325 |
| — | Inselquest-Belohnung | dritte Plan-Welle: **Töpferei, Webstuhl, Stall, Garten** (T190 vorgemerkt) je als Quest-Belohnung einer Insel | T322 |

---

### 6.2 Veredelungen statt neuer Waffen (Entscheid Dennis 05.12.2026)

Dennis: „Ich möchte prinzipiell (fast) nur Modifikationen für die bestehenden Dinge (Schild,
Bogen, Axt) haben." Deshalb gibt es **keine neuen Waffen**. Inselbeute und Inselmaterial
werden zu **Veredelungen** der drei vorhandenen Werkzeuge. Sie kommen **zusätzlich** zu den
Stufen Eisen/Stahl aus T239.

| Werkzeug | Veredelung | Material | Wirkung |
|---|---|---|---|
| Axt | **Obsidianschneide** | 3 Obsidian (Vulkan) | Schaden +1 |
| Axt | **Glutklinge** | 2 Glutstein (Glutgeist) | Treffer brennt nach: +1 Schaden nach 2 s |
| Bogen | **Befiederung** | 4 Feder (Klippenadler) | Pfeilflug 35 → 42 m/s, Reichweite +20 % |
| Bogen | **Echsengriff** | 2 Echsenhaut (Sumpfechse) | Spannzeit 1,2 → 0,9 s |
| Bogen | **Frostsehne** | 3 Frostkristall (Nord) | Treffer bremst die Kreatur 3 s auf 50 % |
| Bogen | **Eisenspitzen** | 1 Barren (T239) | 75 % statt 50 % der Pfeile aufsammelbar |
| Schild | **Panzerplatte** | 3 Panzerplatte (Krabbe) | halber Winkel +5° |
| Schild | **Frostfellbezug** | 2 Frostfell (Frostwolf) | Frostbiss und Giftbiss (T306) wirken nicht |
| Schild | **Feuerschild** | 5 Drachenschuppe (Drache) | blockt **Feuer** im Kegel (Glutgeist, Drache, Glut-Prägung) |

Regeln: **höchstens zwei** Veredelungen je Werkzeug gleichzeitig; einmal gebaut, bleibt eine
Veredelung freigeschaltet und lässt sich an der Werkbank kostenlos umstecken. Freigeschaltet
werden die Rezepte über die Freischaltart **Material** (6.1) — wer die Beute einmal hatte,
sieht das Rezept. Ticket: **T325**.

## 7. Reihenfolge (Etappen, jede für sich spielbar)

| Etappe | Inhalt | Tickets | Voraussetzung | Aufwand |
|---|---|---|---|---|
| 0 | was Hermes gerade abarbeitet | T236–T254 | — | läuft |
| **1 Inseln sehen anders aus** | Typ je Segment, Klima-Parameter, Laub- und Nadelbäume, Laub im Jahreslauf | T300–T304 | T248 | mittel |
| **1b Gegner je Insel geprägt** | Farbe, Stärke, Spezialisierung je Inseltyp | T306 | T300 | mittel, Hub + Client |
| **2 Gegner werden klüger** | Messstand, Bogen/Pausen, Suchen/Rückzug, Gruppen, Koop-Skalierung | T310–T314 | — (kann parallel zu 1) | mittel, Hub |
| 3 Inseln haben einen Grund | eigene Ressourcen, Kräuter, Inselquests, Bauwerk, NSC; Inselformen | T305, T320–T324 | 1 | groß |
| 4 Neue Gegner | Krabbe, Rudel, Echse, Adler, Glutgeist | T330–T334 | 1, 2 (Rudel: T313) | mittel je Gegner |
| 5 Boss | Drache | T335 | T333, T334, T239, T241 | groß |
| 6 Wissen und Wanderer | Temperatur, Wissensbuch, Rucksack, God Mode | T336–T339 (nur vorgemerkt, früher T340–T343) | 3 | groß |

**Empfehlung:** Etappe 1 und 2 parallel — 1 ist Client (Godot), 2 ist Hub (Python); sie
berühren sich nicht. Nach Etappe 1 lohnt sich ein Spielabend, bevor Etappe 3 beginnt:
Erst sehen, ob die Inseln sich schon „anders genug" anfühlen.

---

## 8. Offene Fragen für Dennis

1. **Sechs Inseltypen** (Mischwald, Nord, Tropen, Fels, Moor, Vulkan) — passt die Liste,
   oder fehlt/stört einer?
2. **Etappe 1 und 2 parallel** (Inseln und Gegner-KI gleichzeitig) oder nacheinander?
3. **Drache mit 750 Leben** und Feuer, gegen das das Schild nicht hilft — passt das, oder
   soll ein Feuer-Schild aus der Drachenschuppe die Belohnung sein (wie vorgemerkt)?
4. **Neue Freischaltart „Material"** (wer Bambus hatte, kann Bambus bauen) — einverstanden,
   oder sollen auch diese Rezepte an Plänen hängen?
5. **Kokosnuss als Nahrung** — oder bleibt Essen beim Eintopf (T191) und Fisch (T247)?

---

## 9. Pflege dieses Dokuments

- Neue Entscheidungen von Dennis als Abschnitt **„Entscheidungen Dennis (Datum)"** unten
  anhängen, wie in `design-next.md` Abschnitt 4.
- Wird ein Ticket gebaut, gehört der Erledigt-Eintrag nach `TICKETS.md` (Format
  `### T3xx — erledigt (Datum)`), hier nur die Etappe in Abschnitt 7 abhaken.
- Zahlen, die sich beim Bauen als falsch erweisen: Ticket korrigieren, nicht die Prüfung
  verbiegen (CLAUDE.md).


## Entscheidungen Dennis (05.12.2026)

1. **Die sechs Inseltypen passen** (Mischwald, Nord, Tropen, Fels, Moor, Vulkan).
2. **Etappe 1 und 2 laufen parallel** (Inseln im Client, Gegner-KI im Hub).
3. **Neu:** Jeder Inseltyp soll eigene Gegner bzw. Gegnerfarben, -stärken und
   Spezialisierungen haben → Abschnitt 5.1b, Ticket T306.

## Entscheidungen Dennis (05.12.2026, zweite Runde)

4. **Drachenbeute = Feuerschild als Veredelung des Schilds.** Grundsatz: (fast) nur
   **Modifikationen** für Schild, Bogen und Axt, keine neuen Waffen → Abschnitt 6.2, T325.
5. **Freischaltart „Material" ist freigegeben:** neue Rezepte automatisch durch Materialfunde (T320).
6. **Kokosnuss ja**, als Nahrung **und** Rohstoff (Schale → Faser) (T303).

Damit sind alle Fragen aus Abschnitt 8 beantwortet.

## Freigabe Dennis (05.12.2026, 19:34)

**Etappe 1 (T300–T304) ist freigegeben.** T300 braucht T248 nicht (eigener Schlüssel
`islands` im `gen`); erst T305 (Inselformen) wartet auf T248.

## Stand der Umsetzung (Übergabe an Hermes, 06.12.2026, abends nachgezogen)

| Ticket | Stand | Branch / PR | Hub-Commit | Prüfung |
|---|---|---|---|---|
| T300 Inseltyp je Segment | **gebaut** | `claude/project-thread-jow1gl`, PR #12 + Server-PR #2 | `29d968e` | `tools/island_type_check.sh`, `procworld-server/tools/t300_test.py` |
| T301 Klima je Inseltyp | **gebaut** (nur Client) | `claude/project-thread-jow1gl`, PR #12 | — | `tools/climate_check.sh` |
| T302–T304 Baumarten, Laub | **gebaut**, auf master (PR #16); Nachtrag Mangroven/Bildzeit/Speichern in eigenem PR | `claude/baumarten-rest` | — | `tools/tree_species_check.sh`; offen: Weide nach Uferabstand statt Höhe, Kokosnuss im Eintopf |
| T305 Inselformen | wartet auf T248 | — | — | — |
| T306 Gegner je Inseltyp | **gebaut** (06.12.) | `claude/project-thread-6olikv` | `b472819` | Hub + Client, `tools/island_enemies_check.sh`; „verfolgt ins Wasser“ offen |
| T310–T314 Gegner-KI | im Thread „Tickets übernehmen" | PR #13 / Server-PR #1 | siehe dort | — |

**Zum Mergen:** PR #12 und Server-PR #2 gehören zusammen (die Client-Prüfung liest
`procworld-server/tools/t300_reference.json`). PR #12 ist mit master Build 2922 zusammengeführt,
`tools/test.sh` meldet TESTS OK. Neue Welten bekommen `gen.islands = "types1"`; alte Spielstände
bleiben überall Heimat-Typ und sehen unverändert aus.

## Geparkt: mobiler Client (Android/iOS), Entscheid Dennis 11.12.2026

**Liegt, bis Nutzer danach fragen.** Nicht neu recherchieren — hier steht, was am 11.12.2026
im Repo gemessen wurde.

| Befund (gemessen) | Wert |
|---|---|
| Code | 94 GDScript-Dateien, 33.700 Zeilen, **keine Binaer-Assets** (alles prozedural) |
| Startwelt | **157 MB** statisch, 1827 Nodes, 160.390 Vertices direkt + 31.080 Multimesh-Instanzen |
| Renderer | Forward Plus; SSAO, MSAA 4x, Shadow-Blur, Nebel, `far = 8000 m` |
| Presets | `gfx_low` („Sparsam", Intel UHD) existiert: Schatten aus, Sicht 60 %, MSAA aus, 60 fps |
| Steuerung | `MOUSE_MODE_CAPTURED`, Tasten direkt im Code, `[input]`-Map leer; Maus/Klick in 25+ Skripten |
| UI | Control-basiert, geprueft nur fuer 16:9 (1280x720, 2560x1440, 1120x720) |
| Export-Templates da | nur Linux, Windows, macOS — kein Android, kein iOS, kein SDK/JDK |

**Aufwand:** Spike 2–3 Tage · Touch 4–6 · UI klein/Hochformat 4–6 · Mobil-Preset 3–5 ·
Android-Paket 2–3 · iOS 3–5 zusaetzlich (braucht Mac + Xcode + 99 $/Jahr; auf dem Server
nicht baubar). Also Android spielbar 2–3 Wochen, Android fertig 4–5 Wochen.

**Billigere Alternative fuer Familie/Unterricht:** Remote-Play (Sunshine auf dem PC,
Moonlight auf Handy/iPad) — ca. 1 Tag, volle Grafik, kein Portierungsrisiko; braucht
laufenden PC im Netz. Erst pruefen, bevor ein Port gebaut wird.
