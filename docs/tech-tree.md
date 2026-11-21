# Tech-Tree — Design v1 (Entscheidung Dennis, 18.11.2026)

Freischaltung durch **Werkbank plus Fundstücke**. Kein Grind, kein Forschungsbaum
mit Punkten: Die Werkbank öffnet die handwerkliche Stufe, Fundstücke öffnen die
interessanten Zweige.

## Stufen

| Stufe | Freischaltung | Rezepte |
|---|---|---|
| 0 | von Anfang an | Boden, Wand, Tür-Rahmen, Dachschräge |
| 1 | **Werkbank** in der Nähe (4 Holz + 4 Stein) | Steinboden, Steinwand, Leiter, Fackel |
| 2 | **Fundstück "Verwitterter Plan"** (in der Ruine) | Steinturm-Wand, Schieferdach |
| 3 | **Fundstück "Alte Werkzeugkiste"** (in der Ruine) | Fachwerkwand, Schräge Wand |
| 4 | **Fundstück "Zimmermannsplan"** (Werkstatt-Ruine, T68) — Zweig BAUEN | (T69/T70: Treppe, Lagerkiste, Kamin, Bett) |
| 5 | **Fundstück "Verwitterte Karte"** (Aussichtsturm, T68) — Zweig ERKUNDUNG | (T71/T72/T74: Karte, Kompass, Laterne, Ruderboot) |

## Datenmodell

Jedes Rezept trägt ein Feld `unlock`:

```gdscript
{ "art": "start" }
{ "art": "werkbank" }
{ "art": "fundstueck", "id": "verwitterter_plan" }
```

Regeln:
- `start` = immer verfügbar.
- `werkbank` = verfügbar, wenn eine Werkbank im Umkreis von 8 m steht.
- `fundstueck` = verfügbar, wenn das Fundstück einmal aufgesammelt wurde —
  danach dauerhaft, unabhängig vom Ort (ein Plan bleibt Wissen).
- Das Panel zeigt gesperrte Rezepte **grau mit Grund**: "Werkbank nötig",
  "Fundstück fehlt".

## Fundstücke

Fundstücke liegen in POIs (v1: Ruine), sind einmalig, und werden im Spielstand
unter `funde` gespeichert. Sie sind kein Material und zählen nicht ins Inventar.

## Was der Tree nicht ist

Keine Punktleiste, keine Forschung mit Zeit, keine linearen Ketten von zwanzig
Rezepten. Wenn später mehr Inhalte dazukommen, hängen sie als weitere Stufe an
dieselbe Liste — der Bau-Code ändert sich dafür nicht.
