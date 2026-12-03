class_name Graphics
extends RefCounted

## T235: Grafik-Preset "Hoch" (Vorgabe) und "Sparsam" fuer schwache GPUs (Intel UHD). Einstellung "gfx_low" in der Spieler-Datei (PlayerSettings), wirkt sofort.
## Sparsam: Schatten aus, Sichtweite 60 % (Nebel, Kameraende, Gelaende-Stufen, Pflanzen-Sichtbereich), MSAA aus, Bildrate auf 60 begrenzt.
const VIEW_LOW := 0.6
const FPS_LOW := 60
const FAR_M := 8000.0
const META_VIS := &"gfx_vis_base"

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
