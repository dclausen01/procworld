class_name WorldConfig
extends Resource

## Alle Stellschrauben der Weltgenerierung an einer Stelle.

@export var world_seed: int = 1337
## Kantenlänge der Welt in Metern.
@export var size_m: float = 1100.0
## Vertices pro Kante. Unter ~200 wirkt das Gelände wie eine gefaltete Decke.
@export_range(64, 512) var resolution: int = 300
## Höhe der höchsten Erhebung über dem Meeresspiegel (m).
@export var max_height_m: float = 240.0

## T77: Staerke der Grate ausserhalb schroffer Zonen (1,0 = Gelaende wie vor T77, kleiner = sanfter).
@export_range(0.1, 1.0) var ridge_soft: float = 0.30
## T103: Rundung der Gipfel ausserhalb schroffer Zonen (0 = spitze Grate wie vor T103, 1 = gerundete Kuppen).
@export_range(0.0, 1.0) var peak_round: float = 1.0
## T300: Versionsschluessel der Inseltypen (IslandTypes.VERSION fuer neue Welten, "" = alte Welt: ueberall Heimat-Typ).
@export var islands: String = "types2"   # T448: neue Welten; aeltere behalten types1 aus dem Spielstand
## T380: Fluesse (1 fuer neue Welten, 0 = Welt von frueher: ihr Gelaende bleibt unveraendert).
@export var rivers: int = 1
## T426: Welt-Fassung 2 (Kleinkram am Wegrand, dichtere Fundstellen, spaeter Pfade); 0 = alte Welt, unveraendert. Im gen als "world2".
@export var world2: int = 1
## T547: eigene Gelaendeform, Tuempel und Walddichte je Inseltyp (IslandShapes); 0 = Welt von frueher, 1 = nur Moor (b3046), 2 = alle Typen (T548). Im gen als "shapes".
@export var shapes: int = 2
## T301: Inseltyp des Segments, fuer das diese Konfiguration gilt (setzt der Segmentaufbau; Farben und Gipfelschnee der Gelaendefarbe).
@export var island_type: StringName = &"heimat"

## Anteil der Fläche, der unter Wasser liegt (Perzentil, ab dem Land beginnt).
@export_range(0.0, 0.6) var sea_fraction: float = 0.22

## Detail der Vegetations-/Feuchteverteilung.
@export var moisture_frequency: float = 0.0045

## Augenhöhe über der Wasseroberfläche beim Schwimmen (m). Klein = tief im Wasser;
## über 0 halten, sonst gerät die Kamera unter die Wasserfläche.
@export_range(0.02, 0.12) var swim_eye_above_water: float = 0.08

## T88: Welt-Voreinstellungen. "klein" ist die Welt wie bisher (eine Hauptinsel); "archipel" ist doppelt so breit mit hohem Meeresanteil:
## der niederfrequente Kontinent-Rauschwert zerfaellt dann von selbst in mehrere Landmassen (kein Sonderfall im Code, nur Parameter).
const PRESETS := {
	&"klein": {"size_m": 1100.0, "resolution": 300, "sea_fraction": 0.22},
	&"archipel": {"size_m": 2200.0, "resolution": 598, "sea_fraction": 0.5},
	&"archipel_gross": {"size_m": 10000.0, "resolution": 2711, "sea_fraction": 0.5},   # T93: 3,69-m-Zelle wie bisher; Hoehenfeld kachelweise (HeightField.lazy)
}

func apply_preset(id: StringName) -> bool:
	if not PRESETS.has(id):
		return false
	for k in PRESETS[id]:
		set(k, PRESETS[id][k])
	return true

## Zellgroesse in Metern (Gelaendegitter).
func cell_m() -> float:
	return size_m / float(resolution - 1)
