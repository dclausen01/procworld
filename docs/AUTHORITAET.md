# Autoritaet: wer darf was schreiben (T422)

Regel (Dennis, 12.12.2026, woertlich): **„Alles, was der Client verwalten kann, ohne dass es zu Sync-Problemen im
Koop-Game kommen kann, macht der Client. Alles sync-relevante der Hub.“**

Umsetzung: `data/authority.gd` (`HUB_ONLY`, `CLIENT_ONLY`, `assert_authority(kind, who)`). `who` ist `hub`
(Hub-Nachricht angewendet), `solo` (kein Hub: der Client ist allein zustaendig) oder `client` (lokale Eingabe im
Koop-Spiel). Ein Schreibzugriff als `client` auf eine Hub-Art wird abgewiesen: Zustand bleibt, `Authority.violations`
zaehlt hoch, im Debug-Build kommt eine Fehlermeldung, im Release nur der Zaehler. Das Weltobjekt-Register
(`set_state`, `remove`) ruft den Waechter an jeder Schreibstelle. Eine **neue Art** braucht eine Zeile in
`HUB_ONLY` oder `CLIENT_ONLY` und eine Zeile hier — sonst meldet `tools/authority_check.sh` „unklar“.

## Hub-autoritativ (`HUB_ONLY`)

| Art | Begruendung |
|---|---|
| `module` | Baut oder reisst ein Mitspieler ein Modul ab, muessen alle dasselbe sehen; nur der Hub kann Konflikte (belegte Zelle, fremdes Modul) entscheiden. |
| `creature` | Leben und Tod einer Kreatur betreffen alle Spieler gleichzeitig; zwei Clients duerften sie sonst doppelt toeten oder nie. |
| `pony` | Zutraulichkeit und Herde sind gemeinsamer Zustand, die Bewegung rechnet der Hub fuer alle. |
| `harvest_stock` | Ernte mit begrenztem Bestand (Ader, Baum, Beet): zwei Clients duerfen denselben Rest nicht beide bekommen. |
| `tame_animal` | (geplant, T419) Ein gezaehmtes Tier gehoert genau einem Spieler und ist fuer alle sichtbar. |
| `trade` | (geplant, T420) Tausch braucht eine atomare Buchung, sonst entstehen Waren aus nichts. |
| `lock` | Tueren und Schloesser (Zugang) muessen fuer alle gleich gelten, sonst oeffnet ein Client, was der andere sperrt. |
| `ore` | (T418 Teil B, gebaut: `scripts/objects/kind_ore.gd`, Hub-Nachricht `ore_mine`) Erz-Adern sind knapper gemeinsamer Bestand; der Hub bucht jede Ernte genau einmal gegen das Limit. |

## Client-autoritativ (`CLIENT_ONLY`)

| Art | Begruendung |
|---|---|
| `poi` | Ruinen und Landmarken entstehen aus dem Seed; jeder Client rechnet dasselbe, es gibt nichts abzugleichen. |
| `place` | Fischer-/Einsiedlerhuetten, Signalsteine, Wracks: der Vorrat ist je Spieler (T403), nicht gemeinsam. |
| `find` | Fundstuecke zaehlen je Spieler als geborgen (T198); der Hub fuehrt dafuer keinen Bestand. |
| `camera` | Blickrichtung und Pose gehen nie ueber das Netz (unveraenderliche Entscheidung). |
| `animation` | Wurf, Schwung, Fischnetz: reine Darstellung, jeder Client zeichnet fuer sich. |
| `particles` | Staub, Funken, Todeseffekt: Darstellung ohne Spielwirkung. |
| `audio` | Ton hoert nur der eigene Spieler. |
| `water_foam` | Wasserschaum und Ringe sind Schmuck, kein Zustand. |
| `daylight` | Tageslicht folgt der Uhr, die der Hub ohnehin sendet; Helligkeit rechnet jeder selbst. |
| `bird_flight` | Voegel sind Kulisse; abweichende Flugbahnen schaden niemandem. |
| `grass_wind` | Gras im Wind ist Kulisse. |
| `hud` | Anzeigen, Hinweise und Fenster betreffen nur den eigenen Bildschirm. |

## Zuordnung der bestehenden Arten im Register

`poi` → Client, `place` → Client, `find` → Client, `module` → Hub, `creature` → Hub. Offen („unklar“): **keine**.
