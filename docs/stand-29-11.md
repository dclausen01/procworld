# Stand 29.11.2026 — Build 2911

Gebaut aus `master` nach T210 (Steinmetz + Brunnenbauer), `TESTS OK`, `EXPORT OK`
(Linux 72 M, Windows 106 M, macOS 59 M).

## Was seit Build 2811 neu ist

| Ticket | Inhalt | Kernzahl |
|---|---|---|
| T204 | Rundbogen-Fenster verglast, Zwickel dicht | Wandlücke 0,000 m (alt 1,700), 5 Glasboxen, 0 px Himmel |
| T205 | Silhouetten folgen der Tageszeit, nachts kühl | Nacht 0,198 statt 0,632, +0,087 über dem Himmel, Tag −0,00 % |
| T206 | Bauten nach Inselwechsel geprüft | 0,0000 m, 0 Fremdmodule; alter Hub: 8 Module, 21,53 m Wand |
| T207 | Drache wie das Boot, Maus steuert | Maus = A (0,3000 rad/1 s), Radius 40,00 m, 0 px Dauerhinweis |
| T208 | Wirbel deckt vor dem Sprung das Bild | 18,4 / 58,2 / 100 %, Gelände 0,0 %, aus nach 0,4 s |
| T209 | Alte Spielstände heilen beim Laden | Wand 32,06 → 0,04 m, 10 Teile entfernt, idempotent |
| T210 | Pläne Steinmetz + Brunnenbauer | 6 Bauteile, Treppe +3,000 m, Bogen 0 Treffer, Zisterne +1/2 min |

## Prüfungen, die für diesen Stand liefen

`test.sh` (TESTS OK) sowie `archwindow`, `silhouette_night`, `glider_control`,
`waystone_vortex`, `save_heal`, `stone_plans`, `segment_build_roundtrip` — alle rc=0,
Messwerte in den jeweiligen Tickets.

## Bekannte Grenzen (unverändert)

- Audio nur formal geprüft; Dach ohne Kollision; Bäume decken keinen Regen;
  T121 spielt Türen/Wachstum/Honig offline nicht nach.
- Prüfungen laufen unter `llvmpipe` — Bildzeiten 300–800 ms, aussagekräftig ist nur der
  Codeanteil.
- Godot meldet beim Beenden **23 nicht freigegebene Ressourcen**; die Prüfkette ist
  trotzdem grün. Als eigenes Ticket vorgemerkt (T211), damit es nicht untergeht.

## Für den Dritten

`docs/review-paket.md` — Umfang, Fragen je Bereich, meine eigenen Unsicherheiten.
