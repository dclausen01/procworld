# ProcWorld

Eine prozedural erzeugte offene Welt in **Godot 4.7** (GDScript): eine Heimatinsel und
Nachbarinseln, Meer und Seen, Tag- und Nachtwechsel, Jahreszeiten, Wetter, Ernten, Bauen mit
Modulen, Werkzeuge und Waffen, Kreaturen, Ponys, Ruder- und Segelboot, Flugdrache — und
**gemeinsames Spielen** über einen eigenen kleinen Server („Hub").

Entstanden als Schulprojekt: gebaut, geprüft und abgenommen mit über 250 nummerierten Tickets.

![Übersicht](docs/preview.png)

_Küste, Wald am Nachmittag, Inselübersicht und Wald am Mittag (Stand Build 2921 + T255/T256, gerendert mit `--only rund`)._

## Spielen

Fertige Pakete liegen unter **Releases** — keine Installation nötig:

| Plattform | Datei | Start |
|---|---|---|
| Windows | `ProcWorld-…-windows.zip` | entpacken, `ProcWorld-Start.bat` (oder `ProcWorld-OpenGL.bat` bei schwacher Grafik) |
| Linux | `ProcWorld-…-linux.tar.gz` | entpacken, `./start.sh` |
| macOS | `ProcWorld-…-mac.zip` | entpacken, `ProcWorld.app` |

Die Version steht im Fenstertitel und unter `F1 > Update`; neue Fassungen werden dort angezeigt
und lassen sich mit einem Klick holen.

**Schwache Grafik (Intel UHD, alte Notebooks):** `ProcWorld-OpenGL.bat` startet ohne Vulkan.
Zusätzlich gibt es in `F1` das Preset **„Sparsam"** (Schatten aus, kürzere Sichtweite, 60 fps).

## Steuerung (Auszug)

| Taste | Wirkung |
|---|---|
| `W A S D` | Gehen; im Sattel: W reiten, A/D lenken |
| `Shift` | Rennen (nicht mit Schild) |
| `Leertaste` | Springen; an der Leiter: loslassen |
| `E` | benutzen, was im Fadenkreuz steht (ernten, nehmen, Tür, Boot, Pony, Wasser) |
| `Shift+E` | Boot oder Flugdrachen aufnehmen |
| Linke Maustaste | schlagen/ernten · im Baumodus setzen · Bogen spannen und schießen |
| Rechte Maustaste | Schild halten · im Baumodus entfernen |
| `Q` | Werkzeug wechseln |
| `Tab` | Rezepte, Gepäck, Werkzeuge |
| `B` | Baumodus an/aus |
| `1`–`9` | Bauplatz wählen |
| `R` | Modul drehen · gedrückt: Fernrohr |
| `Shift+R` | Heimsprung zum Heimkehr-Stein |
| `M` | Karte |
| `T` | Chat (im Koop) · am Steuer: Autopilot |
| `X` | im Boot auf offener See: Zeitraffer 3× (nur allein) |
| `F5` / `F12` | speichern / Bildschirmfoto |
| `F1` | Übersicht aller Tasten und Anzeigen |

Die vollständige Tafel steht im Spiel hinter `F1`.

## Gemeinsam spielen

Das Spiel verbindet sich mit einem **Hub** (eigener Server, siehe
[procworld-server](https://github.com/dclausen01/procworld-server)). Im Menü „Mit anderen
spielen": Adresse, Welt, Passwort, Name. Über einen Tailscale-Funnel läuft die Verbindung
verschlüsselt auf Port `10000` (`tls://…`), im eigenen Netz auch unverschlüsselt auf `8766`.

Im Koop sind Kreaturen, Ponys und die Welt **serverseitig** geführt, das Inventar bleibt lokal.
Jede Insel (Segment) hat ihren eigenen Stand; Überfahrten entscheidet der Hub.

## Selbst bauen

Voraussetzungen: **Godot 4.7** samt Export-Vorlagen und Python 3 für einige Prüfskripte.

```bash
godot --path .                  # Welt im Editor starten
tools/test.sh                   # Kopflose Prüfkette (muss grün sein)
tools/render.sh [ordner]        # drei Ansichten als PNG rendern
tools/export.sh linux|windows|mac|all
tools/release.sh --dry-run      # Release-Paket + latest.json ohne Veröffentlichen
tools/sounds.sh                 # Klänge als WAV
```

Jedes Ticket bringt seinen eigenen Prüfstand unter `tools/` mit; `tools/test.sh` fährt alle
Prüfungen, die ohne Handeingriff laufen können.

## Aufbau

```
scripts/     Spielsysteme (Welt, Spieler, Bauen, Kreaturen, Boote, Ponys, Inventar, …)
data/        Rezepte und Fundstücke (Quelle aller Zahlen im Spiel)
shaders/     Gelände, Gras, Bäume, Wasser, Eis
ui/          Tafel, Karte, Hotbar
tools/       Prüfstände, Renderer, Export und Release
docs/        Spezifikation, Tickets, Designnotizen — TICKETS.md ist das Gedächtnis des Projekts
```

## Stand und Grenzen

- Einzelspieler vollständig spielbar; Koop über den Hub mit eigenen Welten.
- Inseln sind derzeit **quadratisch** aufgebaut (organische Küsten sind geplant).
- Klang ist vorhanden, aber schlicht; Musik gibt es nicht.
- Gespeichert wird lokal (`F5`), im Koop zusätzlich auf dem Hub.

## Lizenz

MIT — siehe [LICENSE](LICENSE).
