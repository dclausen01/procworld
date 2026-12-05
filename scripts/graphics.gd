class_name Graphics
extends RefCounted

## T235: Grafik-Preset "Hoch" (Vorgabe) und "Sparsam" fuer schwache GPUs (Intel UHD). Einstellung "gfx_low" in der Spieler-Datei (PlayerSettings), wirkt sofort.
## Sparsam: Schatten aus, Sichtweite 60 % (Nebel, Kameraende, Gelaende-Stufen, Pflanzen-Sichtbereich), MSAA aus, Bildrate auf 60 begrenzt.
const VIEW_LOW := 0.6
const FPS_LOW := 60
const FAR_M := 8000.0
const META_VIS := &"gfx_vis_base"

## T256: weicheres Licht (Dennis 05.12.: Grafik "runder"). Weiche Schattenkanten (Unschaerfe), breitere, sanftere Kontaktschatten (SSAO),
## leichter Glanz auf hellen Flaechen (Glow). `soft_light = false` liefert das Licht vor T256 (Vergleichsrender, Gegenprobe).
## Sparsam: kein Glow (Schatten sind dort ohnehin aus).
static var soft_light := true
const SHADOW_BLUR := 2.0        ## Godot-Vorgabe 1,0
const SSAO_RADIUS := 2.2        ## Vorgabe 1,0 m: Schatten unter Baeumen, Tieren und an Hauswaenden laufen weicher aus
const SSAO_INTENSITY := 2.4     ## Vorgabe 2,0
const SSAO_POWER := 1.2         ## Vorgabe 1,5: weicherer Verlauf
const SSAO_DETAIL := 0.3        ## Vorgabe 0,5: weniger harte Kleinkanten
const SHADOW_OPACITY := 0.82   ## Vorgabe 1,0: Schatten bleiben sichtbar, saufen aber nicht ab (Himmel hellt sie auf)
const AMBIENT_K := 1.15         ## Umgebungslicht x Faktor (TimeOfDay setzt die Energie je Bild): weichere Kontraste
const GLOW_INTENSITY := 0.35
const GLOW_BLOOM := 0.04
const GLOW_THRESHOLD := 1.1     ## nur echte Lichter (Sonne auf Wasser, Schnee, Lampen) leuchten nach

static func soften_env(env: Environment) -> void:
	if not soft_light:
		return
	env.ssao_radius = SSAO_RADIUS
	env.ssao_intensity = SSAO_INTENSITY
	env.ssao_power = SSAO_POWER
	env.ssao_detail = SSAO_DETAIL
	env.glow_enabled = not low()
	env.glow_intensity = GLOW_INTENSITY
	env.glow_bloom = GLOW_BLOOM
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

## Licht wie vor T256 (Godot-Vorgaben), fuer Vergleichsrender zur Laufzeit.
static func harden(env: Environment, sun: DirectionalLight3D) -> void:
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.glow_enabled = false
	sun.shadow_blur = 1.0
	sun.shadow_opacity = 1.0
	soft_light = false   # Umgebungslicht (TimeOfDay, je Bild) wie vorher

static func soften_sun(sun: DirectionalLight3D) -> void:
	if not soft_light:
		return
	sun.shadow_blur = SHADOW_BLUR
	sun.shadow_opacity = SHADOW_OPACITY

static func ambient_k() -> float:
	return AMBIENT_K if soft_light else 1.0

static func low() -> bool:
	return PlayerSettings.get_bool("gfx_low")

static func view_scale() -> float:
	return VIEW_LOW if low() else 1.0

static func shadows() -> bool:
	return not low()

## Wendet das Preset auf die laufende Welt an (Aufruf nach dem Aufbau und beim Umschalten im F1-Menue).
static func apply(w: Node) -> void:
	if w == null or not is_instance_valid(w):
		return
	var s := view_scale()
	var vp := w.get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED if low() else Viewport.MSAA_4X   # project.godot: msaa_3d=2 (4x)
	Engine.max_fps = FPS_LOW if low() else 0
	var sun: DirectionalLight3D = w.get("sun")
	if sun != null and low():
		sun.shadow_enabled = false   # Hoch: setzt TimeOfDay je Bild nach Tageszeit
	var moon: DirectionalLight3D = w.get("moon")
	if moon != null and low():
		moon.shadow_enabled = false
	var cam := vp.get_camera_3d()
	if cam != null:
		cam.far = FAR_M * s
	var env: Environment = w.get("env")
	if env != null:
		env.fog_depth_begin = float(w.FOG_BEGIN) * s
		env.glow_enabled = soft_light and not low()   # T256
	var wx: Node = w.get("weather")
	if wx != null and wx.has_method("refresh_fog"):
		wx.refresh_fog()
	var veg: Node = w.get("vegetation")
	if veg != null:
		_scale_vis(veg, s)

static func _scale_vis(n: Node, s: float) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D and c.visibility_range_end > 0.0 or c.has_meta(META_VIS):
			if not c.has_meta(META_VIS):
				c.set_meta(META_VIS, c.visibility_range_end)
			c.visibility_range_end = float(c.get_meta(META_VIS)) * s
		_scale_vis(c, s)
