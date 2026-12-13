# Kreaturen: Tabelle und Ausweich-Regel (T425, T437)

Die einzige Wahrheit je Art steht in `data/creatures.gd` (`CreatureTable`). Diese Datei erklaert nur die **Ausweich-Regel**
und haelt die Zahlen fest, die `tools/creature_table_check.sh` prueft.

## Regel (Dennis, 13.12.2026)

**Pfeil-Ausweichen liegt im Korridor 25-33 %.** Zwei Arten sind **benannte Ausnahmen**: Schattenwolf 45 % und Riese 5 %.
`creature_table_check` verlangt fuer jede Art (auch fuer Zeilen, die erst spaeter dazukommen): *im Korridor* **oder**
*in der Ausnahmeliste mit genau diesem Wert* (`CreatureTable.DODGE_EXCEPTIONS`). Eine neue Art mit z. B. 0,40 ohne
Eintrag macht die Pruefung rot; eine Ausnahme mit anderem Wert ebenfalls.

## Tabelle (Stand T437)

| Art | Schluessel | Ausweichen | Regel | Begruendung |
|---|---|---|---|---|
| Nachtkreatur | `""` | 0,25 | Korridor | Standardgegner: weicht gelegentlich aus, damit Pfeile nie sicher treffen. |
| Steinlaeufer | `runner` | 0,33 | Korridor | Schneller Springer, weicht unter den Regelarten am oeftesten aus (zusaetzlich 0,40 gegen Hiebe). |
| Ruinenwaechter | `guard` | 0,25 | Korridor | Schwer und standhaft am Posten: weicht selten aus. |
| Schattenwolf | `wolf` | 0,45 | **Ausnahme** | Flinkster Gegner (Jagdtempo 5 m/s): weicht oefter aus als der Korridor erlaubt. |
| Bergriese | `giant` | 0,05 | **Ausnahme** | Traeger Koloss: weicht fast nie aus, ist aber nicht unfehlbar (vorher 0). |

## Hinweise

- Der Moor-Bonus (+0,1, T306) gilt fuer alle Arten **ausser dem Riesen**; der Riese bleibt im Moor bei 0,05.
- Ausweichen ist ein gemischter Beutel aus 100 Losen je Kreatur (T161): der Riese weicht ueber je 100 Pfeile genau 5-mal aus,
  der Wolf 45-mal.
- Aenderung seit Stand 2965: **nur** der Riese (0 -> 0,05). Leben und Beute aller Arten sind unveraendert
  (`creature_table_check` druckt den Vergleich, die Aenderung steht dort als "BESCHLOSSEN (T437)").
