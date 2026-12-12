class_name Knowledge
extends CanvasLayer

## T382: Erkenntnisse - die zweite Freischalt-Waehrung neben den Fundstuecken. Jede erste gelungene Handlung zaehlt einmal (erste Ernte eines Stoffs,
## erster Bau eines Modultyps, erstes Gekochtes, erste Ueberfahrt, erster besiegter Gegnertyp, erste Nacht draussen). Je STEP Erkenntnisse eine Stufe
## (6 / 12 / 18 / 24). Rezepte mit {"art": &"wissen", "stufe": n} sind ab Stufe n baubar (Unlocks.check). Lokal je Spieler, steht im Spielstand.
## Taste J: Wissensbuch (Stufe, Fortschritt, was als naechstes frei wird).
const STEP := 6
const MAX_LEVEL := 4
const NIGHT_HOURS := 6.0     ## so viele Nachtstunden ohne Dach am Stueck = eine Nacht draussen
const NIGHT_FROM := 21.0
const NIGHT_TO := 6.0

signal gained(key: String)
signal level_up(level: int)

var world: Node
var got := {}                ## Schluessel -> true
var is_open := false
var _night := 0.0
var _last_hours := -1.0
var _panel: PanelContainer
var _text: Label

func _init() -> void:
	name = "Knowledge"
	layer = 30

func count() -> int:
	return got.size()

static func level_of(n: int) -> int:
	return mini(n / STEP, MAX_LEVEL)

func level() -> int:
	return level_of(count())

## Eine Errungenschaft melden. true, wenn sie neu war.
func add(key: String) -> bool:
	if got.has(key):
		return false
	var before := level()
	got[key] = true
	gained.emit(key)
	if level() > before:
		level_up.emit(level())
		if world != null and world.ui != null:
			world.ui.flash("Wissen: Stufe %d erreicht (J zeigt das Wissensbuch)" % level())
	if is_open:
		_refresh()
	return true

func to_list() -> Array:
	return got.keys()

func restore(list: Variant) -> void:
	got = {}
	if typeof(list) == TYPE_ARRAY:
		for k in list:
			got[str(k)] = true

# ---------------------------------------------------------------- Beobachten

## Signale anschliessen; die Welt baut manche Teile beim Segmentwechsel neu, darum jedes Bild nachsehen.
func _hook() -> void:
	var g: Node = world.gathering
	if g != null and not g.harvested.is_connected(_on_harvest):
		g.harvested.connect(_on_harvest)
	var b: Builder = world.builder
	if b != null and not b.piece_placed.is_connected(_on_placed):
		b.piece_placed.connect(_on_placed)
	var c: Node = world.cooking
	if c != null and not c.cooked.is_connected(_on_cooked):
		c.cooked.connect(_on_cooked)
	var s: Node = world.segments
	if s != null and not s.switched.is_connected(_on_crossed):
		s.switched.connect(_on_crossed)
	var cr: Node = world.creatures
	if cr != null and not cr.hit_landed.is_connected(_on_hit):
		cr.hit_landed.connect(_on_hit)

func _on_harvest(_id: int, kind: StringName, amount: int, _pos: Vector3) -> void:
	if amount > 0:
		add("ernte:%s" % kind)

func _on_placed(id: StringName, _uid: int) -> void:
	if world.builder.last_place_mine:
		add("bau:%s" % id)

func _on_cooked() -> void:
	add("gekocht")

func _on_crossed(_from: Vector2i, _to: Vector2i) -> void:
	add("ueberfahrt")

func _on_hit(i: int, killed: bool, _pos: Vector3) -> void:
	if killed and i >= 0 and i < world.creatures.list.size():
		add("sieg:%s" % Creatures.kind_of(world.creatures.list[i]))

func _process(_delta: float) -> void:
	if world == null or world.player == null:
		return
	_hook()
	if got.has("nacht") or world.time_of_day == null:
		return
	var th: float = world.time_of_day.total_hours()
	var step := th - _last_hours if _last_hours >= 0.0 else 0.0
	_last_hours = th
	var h := fposmod(th, 24.0)
	var dark := h >= NIGHT_FROM or h < NIGHT_TO
	# Zeitspruenge (Schlafen, Debug) zaehlen nicht: nur stetig vergehende Zeit unter freiem Himmel
	if dark and step > 0.0 and step < 0.5 and not world.builder.sheltered(world.player.global_position + Vector3(0, 1.0, 0)):
		_night += step
		if _night >= NIGHT_HOURS:
			add("nacht")
	elif not dark or step >= 0.5:
		_night = 0.0

# ---------------------------------------------------------------- Wissensbuch

## Namen der Rezepte, die genau auf Stufe n frei werden.
static func unlocks_at(n: int) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in Recipes.list():
		var u: Variant = r.get("unlock", {})
		if typeof(u) == TYPE_DICTIONARY and StringName((u as Dictionary).get("art", &"")) == &"wissen" and int(u.get("stufe", 0)) == n:
			out.append(str(r["name"]))
	return out

func book_text() -> String:
	var lines: Array[String] = ["Stufe %d - %d Erkenntnisse" % [level(), count()]]
	if level() >= MAX_LEVEL:
		lines.append("Hoechste Stufe erreicht.")
	else:
		var need := (level() + 1) * STEP - count()
		var next := unlocks_at(level() + 1)
		lines.append("Noch %d %s bis Stufe %d" % [need, "Erkenntnis" if need == 1 else "Erkenntnisse", level() + 1])
		lines.append("Dann frei: %s" % (", ".join(next) if not next.is_empty() else "noch nichts Neues"))
	lines.append("")
	lines.append("Erkenntnisse kommen vom ersten Mal: einen Stoff ernten, ein Modul bauen,")
	lines.append("etwas kochen, zu einer anderen Insel fahren, eine Gegnerart besiegen,")
	lines.append("eine Nacht unter freiem Himmel ueberstehen.")
	lines.append("")
	lines.append("J oder Esc schliesst")
	return "\n".join(lines)

func _ready() -> void:
	_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.10, 0.11, 0.14, 0.97)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(20.0)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	var title := Label.new()
	title.text = "Wissensbuch"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.30))
	v.add_child(title)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 16)
	v.add_child(_text)

func _refresh() -> void:
	_text.text = book_text()

func set_open(open: bool) -> void:
	if open == is_open:
		return
	if open and (Modals.any_open() or (world != null and world.ui != null and world.ui.panel_open)):
		return
	is_open = open
	_panel.visible = open
	if open:
		_refresh()
		Modals.open(&"wissen")
	else:
		Modals.close(&"wissen")
	if world != null and world.ui != null:
		world.ui._set_blocked(open)
		world.ui._set_mouse(not open)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if is_open and (event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_J) and Modals.top() == &"wissen":
		set_open(false)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_J and not is_open:
		if world != null and world.player != null and not world.player.ui_blocked:
			set_open(true)
			get_viewport().set_input_as_handled()
