class_name GameUi
extends Control

## Grafische UI (T32): Rohstoffleiste, Hotbar, Panel mit Inventar und Rezeptliste.
## Liegt als Kind in der HUD-CanvasLayer, damit die Foto-Taste sie mit ausblendet.
## Freischaltung (T35): `Unlocks.check` wertet `unlock` aus (Bezugspunkt = Spieler); das Panel zeigt gesperrte Rezepte grau mit Grund
## ("Werkbank noetig"). Durchgesetzt wird es im Builder; die UI waehlt gesperrte Rezepte nicht.

const SLOTS := 9
const MATERIALS: Array[StringName] = [&"wood", &"stone", &"fiber", &"wax"]
const MAT_NAMES := {&"schlitten": "Schlitten", &"coconut": "Kokosnuss", &"bamboo": "Bambus", &"frost_crystal": "Frostkristall", &"peat": "Torf", &"obsidian": "Obsidian", &"arrow": "Pfeile", &"explosive_arrow": "Explosivpfeile", &"wood": "Holz", &"stone": "Stein", &"fiber": "Faser", &"wax": "Wachs", &"resin": "Harz", &"honey": "Honig", &"mushroom": "Pilz", &"ice": "Eiskristall", &"rosemary": "Rosmarin", &"thyme": "Thymian", &"sage": "Salbei", &"mugwort": "Beifuss",
	&"waystone_shard": "Heimstein-Splitter", &"shadow_tooth": "Schattenzahn", &"wolf_pelt": "Wolfsfell", &"stone_shard": "Steinsplitter", &"old_coin": "Alte Muenze", &"rock_heart": "Felsenherz", &"armor_plate": "Panzerplatte", &"frost_pelt": "Frostfell", &"lizard_skin": "Echsenhaut", &"ember_stone": "Glutstein", &"dragon_scale": "Drachenschuppe",
	&"water": "Wasser", &"leather": "Leder", &"clay": "Lehm", &"retted_flax": "Roestflachs", &"stew": "Eintopf", &"smoked_fish": "Räucherfisch",
	&"sulfur": "Schwefel", &"coal": "Kohle", &"gunpowder": "Schiesspulver", &"pot": "Topf",
	&"seed": "Saatgut", &"grain": "Korn", &"flour": "Mehl", &"bread": "Brot",
	&"feather": "Feder", &"fishnet": "Fischernetz", &"jerky": "Trockenfleisch", &"salt": "Salz", &"herbs": "Kraeuterbuendel", &"plank": "Bretter", &"rope": "Tau", &"fish": "Fisch", &"iron_ore": "Eisenerz", &"barren": "Eisenbarren", &"egg": "Ei", &"milk": "Milch", &"wool": "Wolle", &"crystal": "Kristall", &"pickaxe": "Spitzhacke"}   # T412: Fisch; T191, T353, T383, T403
## T76: Zusatzstoffe, im Panel getrennt von Holz/Stein/Faser (nur mit Bestand). T166: dazu die Beute der Gegner.
const SEASONAL_MATS: Array[StringName] = [&"bamboo", &"frost_crystal", &"peat", &"obsidian", &"resin", &"honey", &"mushroom", &"ice", &"shadow_tooth", &"wolf_pelt", &"stone_shard", &"old_coin", &"rock_heart", &"armor_plate", &"frost_pelt", &"lizard_skin", &"ember_stone", &"dragon_scale", &"leather", &"clay", &"retted_flax", &"sulfur", &"coal", &"gunpowder", &"pot", &"seed", &"grain", &"flour", &"bread", &"feather", &"jerky", &"salt", &"herbs", &"plank", &"rope", &"fish", &"iron_ore", &"crystal", &"barren", &"egg", &"milk", &"wool", &"rosemary", &"thyme", &"sage", &"mugwort"]   # T419: Zuchtertrag; T418: Erz, Barren; T412: Fisch; T403; T383; T191: Erzeugnisse aus Wasser; T353: aus Steinen, Topf
const MAT_COLORS := {&"wood": Color(0.58, 0.40, 0.21), &"stone": Color(0.62, 0.63, 0.67), &"fiber": Color(0.42, 0.72, 0.30), &"wax": Color(0.95, 0.80, 0.30), &"resin": Color(0.85, 0.55, 0.15), &"honey": Color(1.0, 0.72, 0.10), &"mushroom": Color(0.72, 0.45, 0.30), &"ice": Color(0.65, 0.88, 1.0),
	&"shadow_tooth": Color(0.90, 0.88, 0.80), &"wolf_pelt": Color(0.36, 0.35, 0.42), &"stone_shard": Color(0.55, 0.55, 0.58), &"old_coin": Color(0.90, 0.72, 0.25), &"rock_heart": Color(0.62, 0.24, 0.18), &"armor_plate": Color(0.46, 0.52, 0.58), &"frost_pelt": Color(0.80, 0.86, 0.94), &"lizard_skin": Color(0.34, 0.44, 0.18), &"ember_stone": Color(1.0, 0.42, 0.08), &"dragon_scale": Color(0.70, 0.12, 0.10),
	&"water": Color(0.35, 0.62, 0.95), &"leather": Color(0.55, 0.34, 0.18), &"clay": Color(0.70, 0.48, 0.32), &"retted_flax": Color(0.86, 0.78, 0.52), &"stew": Color(0.66, 0.40, 0.22), &"smoked_fish": Color(0.78, 0.52, 0.18), &"coconut": Color(0.55, 0.40, 0.24), &"bamboo": Color(0.62, 0.70, 0.30), &"frost_crystal": Color(0.55, 0.92, 1.0), &"peat": Color(0.45, 0.28, 0.14), &"obsidian": Color(0.45, 0.30, 0.62),
	&"sulfur": Color(0.92, 0.86, 0.30), &"coal": Color(0.20, 0.20, 0.22), &"gunpowder": Color(0.38, 0.37, 0.40), &"pot": Color(0.66, 0.42, 0.28),
	&"seed": Color(0.62, 0.52, 0.22), &"grain": Color(0.93, 0.76, 0.22), &"flour": Color(0.95, 0.93, 0.86), &"bread": Color(0.76, 0.50, 0.22),
	&"feather": Color(0.88, 0.90, 0.92), &"fishnet": Color(0.45, 0.78, 0.80), &"jerky": Color(0.62, 0.30, 0.22), &"salt": Color(0.94, 0.94, 0.92), &"herbs": Color(0.40, 0.75, 0.32), &"rosemary": Color(0.30, 0.52, 0.55), &"thyme": Color(0.85, 0.40, 0.65), &"sage": Color(0.62, 0.66, 0.85), &"mugwort": Color(0.80, 0.76, 0.28), &"stew_rosemary": Color(0.45, 0.50, 0.40), &"stew_sage": Color(0.55, 0.50, 0.62), &"stew_thyme": Color(0.72, 0.40, 0.45), &"stew_mugwort": Color(0.68, 0.55, 0.22), &"plank": Color(0.72, 0.52, 0.28), &"rope": Color(0.78, 0.68, 0.45), &"fish": Color(0.62, 0.74, 0.86), &"iron_ore": Color(0.62, 0.36, 0.26), &"barren": Color(0.70, 0.72, 0.78), &"egg": Color(0.96, 0.92, 0.80), &"milk": Color(0.96, 0.96, 0.98), &"wool": Color(0.90, 0.88, 0.82), &"crystal": Color(0.55, 0.88, 0.96)}   # T412; T353, T383, T403
const COL_MISSING := Color(1.0, 0.38, 0.33)
const COL_TEXT := Color(0.96, 0.96, 0.94)
const COL_DIM := Color(0.70, 0.72, 0.74)
const COL_PANEL := Color(0.09, 0.11, 0.14, 0.94)
const COL_SELECT := Color(1.0, 0.82, 0.30)
const FLASH_S := 4.0
## T37: Panel mit einer Spalte je Stufe; unten bleibt Platz fuer die Hotbar (kein Ueberlappen).
const PANEL_W_FRAC := 0.9    # T92: Panelbreite = 90 % der Fensterbreite, Hoehe 80 % (ohne die Hotbar zu ueberlappen)
const PANEL_H_FRAC := 0.8
## T446: feste Untergruppen je Stufe in dieser Reihenfolge (Feld cat im Rezept)
const CAT_ORDER: Array[StringName] = [&"moebel", &"landwirtschaft", &"lichtquellen", &"bauen", &"sonstiges"]
const CAT_NAMES := {&"moebel": "Moebel", &"landwirtschaft": "Landwirtschaft", &"lichtquellen": "Lichtquellen", &"bauen": "Bauen", &"sonstiges": "Sonstiges"}
const TREE_COLUMNS := 3      # T92: Stufen in 3 Spalten, bei mehr Stufen/Rezepten waechst das Panel nach unten (vertikales Scrollen)
const PANEL_BOTTOM_GAP := 122

var inventory: Inventory
var builder: Builder
var player: PlayerController
var gathering: Gathering
var hand: HandTool    ## optional (T59): Handplatz
var clothing: Clothing   ## optional (T411): Kleidung (Panel-Block "Kleidung")
var boats: Boats      ## optional (T105): getragenes Boot im Bereich Gepaeck
var cooking: Cooking   ## T373: Topf im Gepaeck
var sleds: Sleds   ## T456: Schlitten im Gepaeck (Auslegen)
var glider: Glider   ## T173: Flugdrache im Gepaeck (Auslegen)
var waystone: Waystone   ## T187: Heimstein-Splitter im Gepaeck (Heimkehr)
var water_skin: WaterSkin   ## T191: Wasserschlauch und Eintopf im Gepaeck, Bereich Verarbeiten
var vitals: Vitals    ## optional (T60): Herzen
var _hearts: Control
var _hand_label: Label
var quest: QuestLog   ## optional (T33): Aufgabenkarte
var island_quests: IslandQuests   ## T322: Aufgabe der Insel unter dem Tutorial
var pois: Pois        ## optional (T33): Richtungshinweis zur Ruine
var panel_open := false
## Soll die Maus gefangen sein (Spiel) oder frei (Panel)? Zusaetzlich in Input.mouse_mode gesetzt; der Display-Server
## `headless` speichert den Modus nicht, daher steht der Wunsch hier lesbar bereit.
var mouse_captured := true

var _res_bar: HBoxContainer
var _res_labels := {}
var _special_bar: HBoxContainer   ## T104: Sonderstoffe (Harz, Honig, Pilz, Eiskristall) in einer eigenen Zeile, nur mit Bestand
var _special_labels := {}
var _special_boxes := {}
var _status: Label
## T245/T364: V blendet die Bauliste (Hotbar) in jedem Modus aus. Spieler-Einstellung (build_list_hidden), ueberlebt den Neustart; nur ein erneutes V holt
## sie zurueck (nicht Baumodus, Inventar oder Rezeptwahl). Im Baumodus nennt eine schmale Zeile unten das gewaehlte Modul.
var list_hidden := false
var _build_line: Label
var _quest_label: Label
var _hint: Label
var _hive_label: Label   ## T65: Bienen-Status, nur in Reichweite eines Korbs
var _hotbar: HBoxContainer
var _slot_buttons: Array[Button] = []
var _backdrop: ColorRect
var _hotbar_wrap: Control
var _panel: PanelContainer
var _panel_wrap: MarginContainer
var _scroll: ScrollContainer
var _inv_box: VBoxContainer
var _rows_box: GridContainer
var search_text := ""        ## T497: Suchtext des Rezeptmenues (leer = der Baum wie bisher)
var search_hits: Array[StringName] = []   ## T497: Treffer in Anzeigereihenfolge (nur waehrend einer Suche)
var _search: LineEdit
## T166-Nachtrag: eingeklappte Gruppen (Stufe -> true); die Trophaeen beginnen eingeklappt, der Zustand gilt fuer die Sitzung.
var collapsed := {Unlocks.STAGE_TROPHY: true}
var collapsed_cat := {}   # T446: eingeklappte Untergruppen, Schluessel "<Stufe>_<cat>" (nur Sitzung)
var hide_missing_plans := true   ## T195: Zeilen ohne gefundenen Plan ausblenden (false nur im Pruefstand: Vergleich mit vorher)
var _sticky: Control   ## Kopfleiste ueber dem Scrollbereich: Koepfe der Zeile, deren eigene Koepfe weggescrollt sind
var _sticky_labels: Array[Label] = []
var _detail: Label
var _row_buttons := {}   ## Rezept-ID -> Button
var _flash := ""
var _flash_t := 0.0
var _flash_important := false
var _sig := ""

# ---------------------------------------------------------------- reine Logik (testbar)

## Gesperrt unter Kontext ctx (siehe Unlocks). Ohne Kontext zaehlen Werkbank-Rezepte als gesperrt.
static func is_locked(r: Dictionary, ctx: Dictionary = {}) -> bool:
	return not Unlocks.check(r, ctx)["ok"]

## T195: Zeile im Baumenue verborgen? Nur Rezepte, deren Plan (Fundstueck) fehlt: was man nicht wissen kann, steht nicht da. Werkbank-Rezepte
## bleiben sichtbar (grau, "Werkbank noetig"), Start und Trophaeen wie bisher.
static func plan_hidden(r: Dictionary, ctx: Dictionary) -> bool:
	var u: Variant = r.get("unlock", {})
	if typeof(u) != TYPE_DICTIONARY or StringName((u as Dictionary).get("art", &"")) != &"fundstueck":
		return false
	return not (ctx.get("funde", {}) as Dictionary).has(StringName(u.get("id", &"")))

## Grund der Sperre als Text ("Werkbank noetig"), leer wenn frei.
static func unlock_text(r: Dictionary, ctx: Dictionary = {}) -> String:
	return Unlocks.check(r, ctx)["reason"]

## Fehlende Menge je Material (leer = bezahlbar).
static func missing(r: Dictionary, inv: Inventory) -> Dictionary:
	var miss := {}
	for m: StringName in r["cost"]:
		var lack: int = int(r["cost"][m]) - inv.count(m)
		if lack > 0:
			miss[m] = lack
	return miss

static func missing_text(miss: Dictionary) -> String:
	var parts: Array[String] = []
	for m: StringName in MATERIALS + SEASONAL_MATS:
		if miss.has(m):
			parts.append("%s %d%s" % [MAT_NAMES[m], miss[m], Seasons.season_note(m)])   # T76: Jahreszeit als Grund
	return ", ".join(parts)

## Zustandstext einer Rezeptreihe.
static func state_text(r: Dictionary, inv: Inventory, ctx: Dictionary = {}) -> String:
	var lock := Unlocks.check(r, ctx)
	if not lock["ok"]:
		return "Gesperrt: " + lock["reason"]
	var miss := missing(r, inv)
	return "Baubar" if miss.is_empty() else "Fehlt: " + missing_text(miss)

## Aufgabenkarte als Text: Titel, je Schritt [x] erledigt / [ ] offen (T468: keine Reihenfolge), beim offenen Schritt "Ruine finden" Richtung und Entfernung.
static func quest_text(log: QuestLog, hint: Dictionary) -> String:
	if log == null or log.quest.is_empty():
		return ""
	if log.done:
		return "Aufgabe erledigt: %s" % log.quest["title"]
	var lines: Array[String] = ["Aufgabe: %s" % log.quest["title"]]
	for i in log.steps().size():
		var mark := "[x] " if log.state_of(i) == 0 else "[ ] "
		var line := mark + log.step_text(i)
		if log.state_of(i) != 0 and log.steps()[i]["on"] == &"discover" and not hint.is_empty():
			line += " - ca. %d m nach %s" % [roundi(float(hint["dist"]) / 10.0) * 10, hint["dir"]]
		lines.append(line)
	return "\n".join(lines)

## Rezept auf Hotbar-Platz i (0-basiert) oder leeres Dictionary.
static func slot_recipe(i: int) -> Dictionary:
	var all := Recipes.menu()
	return all[i] if i >= 0 and i < SLOTS and i < all.size() else {}

# ---------------------------------------------------------------- Aufbau

func setup(inv: Inventory, b: Builder, p: PlayerController, g: Gathering = null) -> void:
	inventory = inv
	builder = b
	player = p
	gathering = g
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)
	_build_resource_bar()
	_build_hotbar()
	_build_panel()
	if vitals != null:
		_hearts = HeartsBar.new()   # T60: Herzen oben in der Mitte
		_hearts.name = "Hearts"
		(_hearts as HeartsBar).vitals = vitals
		_hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_hearts)
		_hearts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
		_hearts.offset_top = 12.0
		_hearts.offset_left -= 34.0   # T158/T159: ein Platz mehr nach links (das vierte Herz waechst nach links; drei Herzen stehen wie bisher)
		_hearts.offset_right = _hearts.offset_left + 4 * 34.0
		vitals.changed.connect(func(): _hearts.queue_redraw())
	_hand_label = Label.new()   # T59: Handplatz im HUD (unten rechts)
	_hand_label.name = "HandSlot"
	_style_label(_hand_label, 20, COL_TEXT)
	_hand_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hand_label)
	_hand_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	_hand_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hand_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hand_label.offset_right = -24.0
	_hand_label.offset_bottom = -128.0
	_hint = Label.new()
	_hint.text = "Tab Rezepte   B bauen   E ernten   Q Hand   F5 speichern   F12 Foto   N Ton   M Karte"
	_hint.visible = PlayerSettings.get_bool("hud_hints")   # T157-Ergaenzung: nie kurz sichtbar, wenn abgeschaltet
	_style_label(_hint, 13, COL_DIM)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -16.0
	_hint.offset_top = 14.0
	_hive_label = Label.new()
	_style_label(_hive_label, 14, COL_DIM)
	_hive_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hive_label.visible = false
	add_child(_hive_label)
	_hive_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_hive_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hive_label.offset_bottom = -150.0
	# T473: Menue ueber die ganze Anzeige (Herzen, Tasten- und Handzeile lagen als Text auf dem Menue), nur die Hotbar bleibt darueber
	for c: Control in [_backdrop, _panel_wrap, _hotbar_wrap]:
		move_child(c, -1)
	_refresh(true)

## Unter einer CanvasLayer liefern Anker keine Flaeche (gemessen: Groesse 0); die Wurzel nimmt die Viewport-Groesse selbst.
func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size

func _style_label(l: Label, size: int, col: Color) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)

func _build_resource_bar() -> void:
	_res_bar = HBoxContainer.new()
	_res_bar.position = Vector2(16, 12)
	_res_bar.add_theme_constant_override("separation", 18)
	_res_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_res_bar)
	for m in MATERIALS:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(_mat_icon(m, 30))
		var l := Label.new()
		_style_label(l, 24, COL_TEXT)
		box.add_child(l)
		_res_labels[m] = l
		_res_bar.add_child(box)
	_special_bar = HBoxContainer.new()   # T104: unter den Grundstoffen, nur sichtbar, wenn etwas davon im Besitz ist
	_special_bar.name = "SpecialBar"
	_special_bar.position = Vector2(16, 46)
	_special_bar.add_theme_constant_override("separation", 16)
	_special_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_bar.visible = false
	add_child(_special_bar)
	for sm in SEASONAL_MATS:
		var sbox := HBoxContainer.new()
		sbox.name = String(sm)
		sbox.add_theme_constant_override("separation", 5)
		sbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sbox.add_child(_mat_icon(sm, 24))
		var sl := Label.new()
		_style_label(sl, 20, COL_SELECT)
		sbox.add_child(sl)
		sbox.visible = false
		_special_labels[sm] = sl
		_special_boxes[sm] = sbox
		_special_bar.add_child(sbox)
	_status = Label.new()
	_style_label(_status, 16, COL_TEXT)
	_status.position = Vector2(16, 52)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status)
	_quest_label = Label.new()
	_style_label(_quest_label, 15, COL_TEXT)
	_quest_label.position = Vector2(16, 84)
	_quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quest_label)
	_build_line = Label.new()   # T245: schmale Zeile unten, solange die Bauliste aus ist
	_build_line.name = "BuildLine"
	_style_label(_build_line, 16, COL_TEXT)
	_build_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_line.visible = false
	add_child(_build_line)
	list_hidden = PlayerSettings.get_bool("build_list_hidden")

func _build_hotbar() -> void:
	var wrap := VBoxContainer.new()
	_hotbar_wrap = wrap
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(spacer)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(center)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(gap)
	_hotbar = HBoxContainer.new()
	_hotbar.add_theme_constant_override("separation", 6)
	_hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_hotbar)
	for i in SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(98, 100)
		b.focus_mode = Control.FOCUS_NONE
		b.clip_contents = true
		var idx := i
		b.pressed.connect(func(): choose_slot(idx))
		_hotbar.add_child(b)
		_slot_buttons.append(b)

## T92: Panelgroesse an die Fensterbreite binden (max. 90 %), Hoehe 80 %, nie unter die Hotbar.
func panel_size_for(vp: Vector2) -> Vector2:
	return Vector2(floorf(vp.x * PANEL_W_FRAC), floorf(minf(vp.y * PANEL_H_FRAC, vp.y - PANEL_BOTTOM_GAP - 8.0)))

## T416: linke Spalte (Inventar) hoechstens LEFT_MAX px und hoechstens LEFT_FRAC der Panelbreite - nie durch Text breiter; der Platz geht an die Rezeptspalten.
const LEFT_MAX := 460.0
const LEFT_FRAC := 0.34   # Ticket: hoechstens 0,38; 0,34 laesst "Decke mit Treppenloch" und "Schiefer-Dachschraege" einzeilig in die Rezeptspalte
static func left_width_for(panel_w: float) -> float:
	return minf(LEFT_MAX, floorf(panel_w * LEFT_FRAC))

var _left: Control

func _fit_panel() -> void:
	if _panel == null:
		return
	var sz := panel_size_for(get_viewport().get_visible_rect().size)
	_panel.custom_minimum_size = sz
	_panel.size = sz
	if _left != null:
		_left.custom_minimum_size = Vector2(left_width_for(sz.x), 0)

func _build_panel() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.05, 0.06, 0.08, 1.0)   # T473: eigener Hintergrund, nichts scheint durch
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)
	# Aussen: voller Rahmen mit Luft unten fuer die Hotbar; darin zentriert das Panel (T37: breit genug fuer eine Spalte je Stufe)
	_panel_wrap = MarginContainer.new()
	_panel_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_wrap.add_theme_constant_override("margin_bottom", PANEL_BOTTOM_GAP)
	_panel_wrap.visible = false
	add_child(_panel_wrap)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_wrap.add_child(center)
	_panel = PanelContainer.new()
	_fit_panel()
	get_viewport().size_changed.connect(_fit_panel)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_panel.add_child(outer)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(left_width_for(panel_size_for(get_viewport().get_visible_rect().size).x), 0)   # T182: Material-Raster mit 3 Spalten; T416: gedeckelt (460 px / 38 %)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.clip_contents = true
	_left = left
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	var t1 := Label.new()
	t1.text = "Inventar"
	_style_label(t1, 22, COL_SELECT)
	left.add_child(t1)
	# T59: die linke Spalte scrollt, damit der Werkzeugblock die Panelhoehe nicht ueber die Hotbar treibt
	var inv_scroll := ScrollContainer.new()
	inv_scroll.name = "InvScroll"
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(inv_scroll)
	_inv_box = VBoxContainer.new()
	_inv_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_box.add_theme_constant_override("separation", 6)
	inv_scroll.add_child(_inv_box)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	var t2 := Label.new()
	t2.text = "Rezepte nach Stufe"
	_style_label(t2, 22, COL_SELECT)
	right.add_child(t2)
	# T497: Suchfeld, eine Zeile unter der Ueberschrift (verdeckt keine Karte); filtert bei jedem Zeichen
	_search = LineEdit.new()
	_search.name = "RecipeSearch"
	_search.placeholder_text = "Rezept suchen ..."
	_search.clear_button_enabled = true
	_search.max_length = 40
	_search.custom_minimum_size = Vector2(0, 30)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(func(_t: String): _choose_first_hit())
	right.add_child(_search)
	# T166-Nachtrag: klebende Gruppenkoepfe. Ein eigener Streifen (verdeckt keine Karte); leer, solange die Koepfe der obersten Zeile selbst zu sehen sind.
	_sticky = Control.new()
	_sticky.name = "StickyHeads"
	_sticky.custom_minimum_size = Vector2(0, 22)
	_sticky.clip_contents = true
	_sticky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_sticky)
	for k in TREE_COLUMNS:
		var sl := Label.new()
		sl.name = "StickyHead_%d" % k
		_style_label(sl, 15, COL_SELECT)
		sl.clip_text = true
		sl.visible = false
		_sticky.add_child(sl)
		_sticky_labels.append(sl)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # Pfeiltasten scrollen mit, wenn es mehr Rezepte als Platz gibt
	right.add_child(scroll)
	_scroll = scroll
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)  # Platz fuer den Scrollbalken
	scroll.add_child(margin)
	_rows_box = GridContainer.new()   # T92: Stufen in TREE_COLUMNS Spalten, Zeilenumbruch nach unten
	_rows_box.columns = TREE_COLUMNS
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("h_separation", 10)
	_rows_box.add_theme_constant_override("v_separation", 14)
	margin.add_child(_rows_box)
	_detail = Label.new()
	_detail.custom_minimum_size = Vector2(0, 28)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_detail, 15, COL_DIM)
	outer.add_child(_detail)
	var hint := Label.new()
	hint.text = "Klick oder Enter waehlt   Pfeiltasten bewegen   Tab / Esc schliesst"
	_style_label(hint, 13, COL_DIM)
	outer.add_child(hint)

# ---------------------------------------------------------------- Symbole

func _mat_icon(m: StringName, px: float) -> Control:
	var c := MaterialIcon.new()
	c.material_id = m
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _piece_icon(r: Dictionary, size: Vector2, locked: bool) -> Control:
	var c := PieceIcon.new()
	c.recipe = r
	c.locked = locked
	c.custom_minimum_size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## Kosten als Symbol + Zahl; fehlendes Material rot. `have` zeigt zusaetzlich Vorrat/Bedarf.
func _cost_row(r: Dictionary, icon_px: float, font: int, have: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m: StringName in MATERIALS + SEASONAL_MATS:
		if not r["cost"].has(m):
			continue
		var need: int = int(r["cost"][m])
		var got := inventory.count(m)
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(_mat_icon(m, icon_px))
		var l := Label.new()
		l.text = ("%d/%d" % [got, need]) if have else str(need)
		_style_label(l, font, COL_MISSING if got < need else COL_TEXT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(l)
		row.add_child(chip)
	return row

## T446: Kosten als kleine Chips: ein Chip je Materialsorte, "<Menge> <Name>" in dunkler Schrift auf der Materialfarbe, einzeilig (Reihe wird
## abgeschnitten statt umzubrechen). Fehlt vom Material etwas, hat der Chip einen hellen Rahmen (nicht ausgegraut; der Grund steht in Reason_*).
func _chip_row(r: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Chips_%s" % r["id"]
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.clip_contents = true
	for m: StringName in MATERIALS + SEASONAL_MATS:
		if not r["cost"].has(m):
			continue
		var need: int = int(r["cost"][m])
		var short := inventory.count(m) < need
		var base: Color = MAT_COLORS.get(m, Color(0.7, 0.7, 0.7))
		var sb := StyleBoxFlat.new()
		sb.bg_color = base
		sb.set_corner_radius_all(4)
		sb.set_border_width_all(1)
		sb.border_color = Color(1.0, 1.0, 1.0) if short else base
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		var chip := PanelContainer.new()
		chip.name = "Chip_%s_%s" % [r["id"], m]
		chip.add_theme_stylebox_override("panel", sb)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.text = "%d %s" % [need, MAT_NAMES.get(m, str(m))]
		_style_label(l, 11, Color(0.08, 0.07, 0.06))
		l.add_theme_constant_override("outline_size", 0)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(l)
		row.add_child(chip)
	return row

func _slot_style(selected: bool, active: bool, locked: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.15, 0.80 if not locked else 0.62)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(5)
	sb.border_color = COL_SELECT if selected else Color(1, 1, 1, 0.16)
	sb.set_border_width_all(3 if (selected and active) else (2 if selected else 1))
	return sb

# ---------------------------------------------------------------- Aktualisieren

## T243: `important` (z. B. "Ueberfahrt nicht moeglich") wird von einer gewoehnlichen Meldung (Autosave "Gespeichert") nicht verdraengt, solange sie steht.
func flash(msg: String, important := false) -> void:
	if not important and _flash_important and _flash_t > 0.0:
		return
	_flash = msg
	_flash_t = FLASH_S
	_flash_important = important

func _process(delta: float) -> void:
	if panel_open:
		update_sticky()
		if waystone != null and _inv_box != null:   # T187: Abklingzeit im Gepaeck laufend
			var ws := _inv_box.find_child("LuggageState_waystone", true, false) as Label
			if ws != null:
				ws.text = waystone.status_text()
		if water_skin != null and _inv_box != null:   # T191: Eintopf wirkt (Viertel laufen herunter)
			var st := _inv_box.find_child("LuggageState_stew", true, false) as Label
			if st != null:
				st.text = water_skin.status_text()
	if _hint != null:
		_hint.visible = PlayerSettings.get_bool("hud_hints")   # T157-Ergaenzung: wirkt sofort
	if _flash_t > 0.0:
		_flash_t -= delta
	_update_build_list()
	_update_hive_label()
	_refresh(false)

## T65: In Reichweite eines Bienenkorbs zeigt das HUD, ob gerade Wachs entsteht.
func hive_text() -> String:
	if builder != null and player != null:
		var wm := builder.warmth_at(player.global_position)   # T69: Kamin
		if wm >= 1.0:
			return "Der Kamin waermt: +%d Grad" % roundi(wm)
	if builder == null or player == null or builder.nearest_hive(player.global_position) < 0:
		return ""
	if builder.hive_rate <= 0.0:
		return "Die Bienen ruhen im Winter - kein neues Wachs"
	if builder.hive_rate > 1.0:
		return "Bienen fleissig: doppelt so viel Wachs"
	return ""

func _update_hive_label() -> void:
	if _hive_label == null:
		return
	var t := hive_text()
	_hive_label.text = t
	_hive_label.visible = t != ""

## Kontext fuer Unlocks: Spieler und gesetzte Module (aendert sich beim Laufen: Werkbank-Naehe).
func _ctx() -> Dictionary:
	var pos := player.global_position if player != null else Vector3.ZERO
	var ctx := {"pos": pos, "pieces": builder.pieces}
	if pois != null:
		ctx["funde"] = pois.funde
	ctx["wissen"] = builder.knowledge.level() if builder.knowledge != null else 0   # T382
	ctx["materials"] = inventory.known() if inventory != null else {}   # T511: wie im Bauer, sonst bleiben die Bambus-Rezepte gesperrt
	return ctx

func _signature() -> String:
	var items := []
	for m in MATERIALS:
		items.append(inventory.count(m))
	var extra := [inventory.capacity(), inventory.count(&"resin"), inventory.count(&"honey"), inventory.count(&"mushroom"), inventory.count(&"ice"), pois.funde.size() if pois != null else 0, hand.owned.size() if hand != null else 0, str(hand.current) if hand != null else "", boats.carried if boats != null else -1, inventory.count(&"drachen"), inventory.count(&"schlitten"), boats != null and boats.has_sail(boats.carried), inventory.count(&"waystone_shard"), waystone.bindings.size() if waystone != null else 0, inventory.count(&"water"), inventory.count(&"stew"), inventory.count(&"bread"), inventory.count(&"smoked_fish"), inventory.count(&"coconut"), inventory.count(&"bamboo"), inventory.count(&"leather"), inventory.count(&"clay"), inventory.count(&"retted_flax"), inventory.count(&"pot"), inventory.count(&"pot_queue"), clothing.owned.size() if clothing != null else 0, inventory.count(&"wolf_pelt")]   # T191   # T173: Flugdrache im Gepaeck; T174: Segel; T187: Splitter, Bindung
	extra.append_array([str(vitals.buff) if vitals != null else "", inventory.count(&"mushroom")])   # T321
	for m: StringName in [&"feather", &"fishnet", &"jerky", &"salt", &"herbs", &"plank", &"rope", &"fish", &"frost_crystal", &"peat", &"obsidian", &"rosemary", &"thyme", &"sage", &"mugwort", &"stew_rosemary", &"stew_sage", &"stew_thyme", &"stew_mugwort"]:   # T403, T320, T321
		extra.append(inventory.count(m))
	var locks := ""
	var ctx := _ctx()
	for r in Recipes.list():
		locks += "1" if Unlocks.check(r, ctx)["ok"] else "0"
	return "%s|%s|%s|%s|%d|%s|%s" % [str(items) + str(extra) + locks, str(builder.selected), builder.active, panel_open, Recipes.list().size(), "".join(PackedStringArray(Recipes.list().map(func(r): return str(r["unlock"])))), ""]

func _refresh(force: bool) -> void:
	for m in MATERIALS:
		(_res_labels[m] as Label).text = str(inventory.count(m))
	var any_special := false
	for sm in SEASONAL_MATS:
		var cnt := inventory.count(sm)
		(_special_labels[sm] as Label).text = str(cnt)
		(_special_boxes[sm] as Control).visible = cnt > 0
		any_special = any_special or cnt > 0
	_special_bar.visible = any_special
	var drop := 34.0 if any_special else 0.0   # Status und Aufgabe ruecken eine Zeile nach unten
	_status.position.y = 52.0 + drop
	var msg := ""
	if builder.active and builder.message != "":
		msg = builder.message
	elif _flash_t > 0.0:
		msg = _flash
	elif builder.active:
		msg = "Bauen: %s   (LMB setzt, RMB entfernt, R dreht, B beendet)" % Recipes.find(builder.selected).get("name", "?")
		if not is_nan(builder.ghost_level):
			msg += "   -   Ebene %s m" % ("%.2f" % builder.ghost_level).replace(".", ",")   # T388
	var status_h := _set_status(msg)
	_quest_label.position.y = 84.0 + drop + status_h   # T544: mehrzeilige Meldung schiebt die Aufgabe nach unten
	if _hand_label != null:
		_hand_label.text = "[Q] Hand: %s" % (hand.current_name() if hand != null else "leer")
		if hand != null and hand.current == &"bow" and inventory != null:   # T152: Pfeile und Spannung
			_hand_label.text += "  -  Pfeile: %d" % inventory.count(&"arrow")
			if hand.bow != null:
				_hand_label.text += "  -  F: %s" % hand.bow.ammo_label()   # T241
			if hand.bow != null and hand.bow.drawing:
				_hand_label.text += "  -  Spannung %d %%" % int(round(hand.bow.draw_frac() * 100.0))
		_hand_label.add_theme_color_override("font_color", COL_SELECT if hand != null and hand.current != &"" else COL_DIM)
	var hint := {}
	if pois != null and player != null:
		hint = pois.hint_from(player.global_position)
	var isle_text := island_quests.text() if island_quests != null else ""
	_quest_label.text = quest_text(quest, hint) + ("\n\n" + isle_text if isle_text != "" else "")
	var sig := _signature()
	if not force and sig == _sig:
		return
	_sig = sig
	_rebuild_hotbar()
	if panel_open:
		_rebuild_panel()

## T544: Meldung setzen; breiter als das Fenster (hoechstens 900) bricht sie um. Rueckgabe: Hoehe der Zeilen nach der ersten.
func _set_status(msg: String) -> float:
	var max_w := minf(900.0, size.x - 32.0)
	if _status.text != msg or _status.get_meta("max_w", 0.0) != max_w:
		_status.set_meta("max_w", max_w)
		_status.autowrap_mode = TextServer.AUTOWRAP_OFF
		_status.text = msg
		var wide := _status.get_minimum_size().x > max_w
		if wide:
			_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_status.size = Vector2(max_w if wide else 0.0, 0.0)
	return float(maxi(_status.get_line_count() - 1, 0) * _status.get_line_height())

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func _rebuild_hotbar() -> void:
	for i in SLOTS:
		var b := _slot_buttons[i]
		_clear(b)
		var r := slot_recipe(i)
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 1)
		b.add_child(vb)
		var num := Label.new()
		num.text = str(i + 1)
		_style_label(num, 13, COL_DIM)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(num)
		var selected := false
		var locked := false
		if r.is_empty():
			b.add_theme_stylebox_override("normal", _slot_style(false, false, true))
			b.add_theme_stylebox_override("hover", _slot_style(false, false, true))
			b.add_theme_stylebox_override("pressed", _slot_style(false, false, true))
			b.tooltip_text = ""
			continue
		locked = is_locked(r, _ctx())
		selected = r["id"] == builder.selected
		var st := _slot_style(selected, builder.active, locked)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("pressed", st)
		var hv := st.duplicate() as StyleBoxFlat
		hv.bg_color = hv.bg_color.lightened(0.12)
		b.add_theme_stylebox_override("hover", hv)
		b.tooltip_text = "%s - %s" % [r["name"], state_text(r, inventory, _ctx())]
		var ic := _piece_icon(r, Vector2(0, 34), locked)
		ic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(ic)
		var nm := Label.new()
		nm.text = r["name"]
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_style_label(nm, 13, COL_DIM if locked else COL_TEXT)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nm)
		if locked:
			var l := Label.new()
			l.text = "gesperrt"
			_style_label(l, 12, COL_DIM)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(l)
		else:
			vb.add_child(_cost_row(r, 13, 13, false))

func _rebuild_panel() -> void:
	var focus_id: StringName = &""
	for id in _row_buttons:
		if (_row_buttons[id] as Button).has_focus():
			focus_id = id
	_clear(_inv_box)
	# T182: vier Bloecke mit Ueberschrift und Trennlinie: Materialien (Raster mit 3 Spalten), Gepaeck, Werkzeuge, Funde
	_section("Rohstoffe", "Materials")   # T412: Kategorie-Ueberschrift (Items.Kat.ROHSTOFF)
	var grid := GridContainer.new()
	grid.name = "MatGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_inv_box.add_child(grid)
	for m in MATERIALS:
		grid.add_child(_mat_cell(m, "Mat_" + String(m), COL_TEXT))
	for sm in SEASONAL_MATS:   # T104: Zusatzstoffe und Beute nur mit Bestand
		if inventory.count(sm) > 0:
			grid.add_child(_mat_cell(sm, "Special_" + String(sm), COL_SELECT))
	if inventory.capacity() >= 0:
		var capl := Label.new()
		capl.name = "CapInfo"
		capl.text = "Lager je Material: %d" % inventory.capacity()
		_style_label(capl, 12, COL_DIM)
		_inv_box.add_child(capl)
	_build_luggage_block()   # T105
	if water_skin != null:
		_build_craft_block()   # T191; T438: vor den Werkzeugen - Verarbeiten wird taeglich gebraucht, Werkzeuge und Funde duerfen darunter liegen
	if hand != null:
		_build_tools_block()
	if clothing != null:
		_build_clothing_block()   # T411
	_section("Funde", "Finds")
	if pois != null:
		var cnt := Label.new()
		cnt.name = "FundCount"
		cnt.text = "Fundstuecke: %d/%d" % [pois.funde.size(), Funde.ALL.size()]
		_style_label(cnt, 13, COL_DIM if pois.funde.is_empty() else COL_SELECT)
		_inv_box.add_child(cnt)
		for f in Funde.ALL:
			if pois.funde.has(f["id"]):
				var lab := Label.new()
				lab.text = f["name"]
				_style_label(lab, 15, COL_SELECT)
				_inv_box.add_child(lab)
	_wrap_left()
	_clear(_rows_box)
	_row_buttons.clear()
	_build_tree()
	if focus_id != &"" and _row_buttons.has(focus_id):
		(_row_buttons[focus_id] as Button).grab_focus()

## T416: Texte der linken Spalte brechen an der Spaltenbreite um (hoechstens 2 Zeilen, danach "..."); Namen (meta "single") und Ueberschriften bleiben einzeilig.
func _wrap_left() -> void:
	for c in _inv_box.find_children("*", "Label", true, false):
		var l := c as Label
		l.custom_minimum_size.x = 0
		if l.has_meta("single") or l.name.begins_with("Head_"):
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			continue
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = 2
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## T105: Bereich Gepaeck: getragene Dinge (heute das Boot) mit Aktion. Knoten: LuggageHead, Luggage_boat, LuggageBtn_boat.
func _build_luggage_block() -> void:
	var head := _section("Verbrauch", "Luggage")   # T412: Kategorie Verbrauch; darunter "Platzierbares" (Kategorie Platzierbar)
	head.name = "LuggageHead"
	var has_boat := boats != null and boats.carried >= 0
	var has_glider := glider != null and inventory.count(Glider.ITEM) > 0 and not glider.player.gliding   # T173
	var has_sled := sleds != null and inventory.count(Sleds.ITEM) > 0 and sleds.player.sledding < 0   # T456
	var has_shard := waystone != null and waystone.has_shard()   # T187
	var has_water := water_skin != null and inventory.count(WaterSkin.WATER) > 0   # T191
	var has_stew := water_skin != null and inventory.count(WaterSkin.STEW) > 0
	var has_coco := water_skin != null and inventory.count(WaterSkin.COCONUT) > 0   # T303
	var has_bread := water_skin != null and inventory.count(WaterSkin.BREAD) > 0   # T384
	var has_smoked := water_skin != null and inventory.count(WaterSkin.SMOKED) > 0   # T553
	var has_pot := cooking != null and inventory.count(Cooking.POT_ID) > 0   # T373
	var has_herbs := water_skin != null and inventory.count(WaterSkin.HERBS) > 0   # T403
	var has_flute := hand != null and hand.owned.has(&"flute")   # T481
	var herb_stews: Array = WaterSkin.HERB_STEWS.keys().filter(func(id): return water_skin != null and inventory.count(id) > 0)   # T321
	if not has_boat and not has_glider and not has_sled and not has_shard and not has_water and not has_stew and not has_coco and not has_pot and not has_bread and not has_smoked and not has_herbs and not has_flute and herb_stews.is_empty():
		var none := Label.new()
		none.name = "LuggageEmpty"
		none.text = "Nichts getragen"
		_style_label(none, 13, COL_DIM)
		_inv_box.add_child(none)
		_section("Platzierbares", "Placeables")   # T412: auch leer sichtbar, damit man sieht, wo Boot, Drache und Topf hingehoeren
		return
	var n := 0
	if has_water:   # T191: Wasserschlauch mit Tropfen, Fuellstand n/3
		_inv_box.add_child(_item_row("Luggage_water", "", MAT_COLORS[&"water"], "Wasserschlauch", "Wasser %d/%d" % [inventory.count(WaterSkin.WATER), water_skin.cap() if water_skin != null else WaterSkin.CAP], [], n, "LuggageState_water"))
		n += 1
	if has_stew:   # T191: Eintopf essen
		var ebtn := _row_button("LuggageBtn_stew", "Essen", func():
			water_skin.eat_stew()
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_stew", "", MAT_COLORS[&"stew"], "Eintopf", water_skin.status_text(), [ebtn], n, "LuggageState_stew"))
		n += 1
	if has_bread:   # T384: Brot essen (20 min satt, im Koop fuer alle in 6 m)
		var bbtn := _row_button("LuggageBtn_bread", "Essen", func():
			water_skin.eat_bread()
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_bread", "", MAT_COLORS[&"bread"], "Brot", "%d im Gepaeck - 20 min satt, teilt im Koop" % inventory.count(WaterSkin.BREAD), [bbtn], n, "LuggageState_bread"))
		n += 1
	if has_smoked:   # T553: Räucherfisch essen (sofort alle Herzen)
		var fbtn := _row_button("LuggageBtn_smoked_fish", "Essen", func():
			water_skin.eat_smoked()
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_smoked_fish", "", MAT_COLORS[&"smoked_fish"], "Räucherfisch", "%d im Gepaeck - heilt sofort alle Herzen, 10 min satt" % inventory.count(WaterSkin.SMOKED), [fbtn], n, "LuggageState_smoked_fish"))
		n += 1
	if has_coco:   # T303: Kokosnuss essen (1 Viertel, 2 Faser)
		var cbtn := _row_button("LuggageBtn_coconut", "Essen", func():
			water_skin.eat_coconut()
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_coconut", "", MAT_COLORS[&"coconut"], "Kokosnuss", "%d im Gepaeck - 1 Viertel Herz, Schale gibt 2 Faser" % inventory.count(WaterSkin.COCONUT), [cbtn], n, "LuggageState_coconut"))
		n += 1
	for sid: StringName in herb_stews:   # T321
		var sbtn := _row_button("LuggageBtn_%s" % sid, "Essen", func():
			water_skin.eat_herb_stew(sid)
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_%s" % sid, "", MAT_COLORS[sid], WaterSkin.herb_stew_name(sid), "%d im Gepaeck - %s" % [inventory.count(sid), WaterSkin.HERB_STEWS[sid][2]], [sbtn], n, "LuggageState_%s" % sid))
		n += 1
	if has_herbs:   # T403: Kraeuterbuendel essen (1 Viertel sofort)
		var hbtn2 := _row_button("LuggageBtn_herbs", "Essen", func():
			water_skin.eat_herbs()
			_sig = ""
			_refresh(true))
		_inv_box.add_child(_item_row("Luggage_herbs", "", MAT_COLORS[&"herbs"], "Kraeuterbuendel", "%d im Gepaeck - heilt 1 Viertel Herz" % inventory.count(WaterSkin.HERBS), [hbtn2], n, "LuggageState_herbs"))
		n += 1
	if has_shard:   # T187: Heimkehr (Zustand bereit / 42 s / Kein Heimstein gebunden wird laufend nachgefuehrt)
		var hbtn := _row_button("LuggageBtn_waystone", "Heimkehr", func():
			if waystone.start_jump() == "":
				close_panel())
		_inv_box.add_child(_item_row("Luggage_waystone", "H", Color(0.70, 0.55, 0.95), "Heimstein-Splitter", waystone.status_text(), [hbtn], n, "LuggageState_waystone"))
		n += 1
	var ph := _section("Platzierbares", "Placeables")   # T412: Kategorie Platzierbar (Topf, Drache, Boot liegen als Stueck im Inventar)
	ph.name = "PlaceablesHead"
	if has_pot:   # T373: der Topf wird wie Boot und Drache aus dem Gepaeck ausgelegt; Fuellstand des naechsten Topfes
		var pbtn := _row_button("LuggageBtn_pot", "Auslegen", _on_place_pot)
		_inv_box.add_child(_item_row("Luggage_pot", "T", MAT_COLORS[&"pot"], cooking.luggage_text(), "", [pbtn], n))
		n += 1
	if has_glider:
		var gbtn := _row_button("LuggageBtn_glider", "Auslegen", _on_place_glider)
		_inv_box.add_child(_item_row("Luggage_glider", "D", Color(0.55, 0.75, 0.95), "Flugdrache", "", [gbtn], n))
		n += 1
	if has_flute:   # T481
		var fbtn := _row_button("LuggageBtn_flute", "Wegstecken" if hand.flute_out else "Spielen", func():
			hand.toggle_flute()
			close_panel())
		_inv_box.add_child(_item_row("Luggage_flute", "F", Color(0.72, 0.50, 0.24), "Floete", "Ziffern 1-8 spielen, Q steckt sie weg", [fbtn], n))
		n += 1
	if has_sled:   # T456
		var sbtn := _row_button("LuggageBtn_sled", "Auslegen", _on_place_sled)
		_inv_box.add_child(_item_row("Luggage_sled", "S", Color(0.75, 0.62, 0.40), "Schlitten", "", [sbtn], n))
		n += 1
	if has_boat:
		var sail := boats.has_sail(boats.carried)
		var btns: Array[Button] = []
		if not sail:   # T174 Etappe 3: Segel anbringen
			var sbtn := _row_button("LuggageBtn_sail", "Segel anbringen", func(): boats.rig_sail(inventory))
			sbtn.disabled = inventory.count(&"fiber") < 3 or inventory.count(&"wood") < 2
			btns.append(sbtn)
		btns.append(_row_button("LuggageBtn_boat", "Ins Wasser setzen", _on_place_boat))
		_inv_box.add_child(_item_row("Luggage_boat", "B", Color(0.62, 0.45, 0.28), "Floss" if boats.rafts.has(boats.carried) else ("Segelboot" if sail else "Boot"), "" if sail or boats.rafts.has(boats.carried) else "Segel: 3 Faser, 2 Holz", btns, n))

## T182: Blockueberschrift mit Trennlinie darunter (Luft darueber, ausser beim ersten Block). Knoten Head_<key>, Sep_<key>.
func _section(title: String, key: String) -> Label:
	var top := Control.new()
	top.custom_minimum_size = Vector2(0, 0 if _inv_box.get_child_count() == 0 else 3)   # T438: 6 -> 3 px Luft, damit Verarbeiten bei 1280x720 noch mit der ersten Zeile ins Bild kommt
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inv_box.add_child(top)
	var head := Label.new()
	head.name = "Head_" + key
	head.text = title
	_style_label(head, 15, COL_SELECT)
	_inv_box.add_child(head)
	var line := ColorRect.new()
	line.name = "Sep_" + key
	line.color = SEP_COL
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inv_box.add_child(line)
	return head

const SEP_COL := Color(0.62, 0.86, 1.0, 0.55)   ## T182: Trennlinie (gut erkennbar, im Panel sonst nicht vorkommend)
const CELL_H := 34.0
const ROW_H := 36.0

## T182: Materialzelle: Symbol 18 px, Name 13 px, Menge 17 px fett, Hoehe 34 px.
func _mat_cell(m: StringName, node_name: String, amount_col: Color) -> Control:
	var cell := PanelContainer.new()
	cell.name = node_name
	cell.custom_minimum_size = Vector2(0, CELL_H)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	cell.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	cell.add_child(row)
	var ic := _mat_icon(m, 18)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var nl := Label.new()
	nl.name = "Name"
	nl.text = MAT_NAMES[m]
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(nl, 13, COL_DIM)
	row.add_child(nl)
	var cl := Label.new()
	cl.name = "Count"
	cl.text = str(inventory.count(m))
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(cl, 17, amount_col)
	cl.add_theme_font_override("font", _bold_font())
	row.add_child(cl)
	return cell

static var _bold: FontVariation
static func _bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
	return _bold

## T182: Zeile (36 px) mit Symbol, Name, Zustand und Knoepfen rechts; jede zweite Zeile leicht hinterlegt.
func _item_row(node_name: String, letter: String, col: Color, title: String, state: String, buttons: Array[Button], index: int, state_name := "", state_col := COL_DIM, reason := "", reason_name := "") -> Control:
	var pc := PanelContainer.new()
	pc.name = node_name
	pc.custom_minimum_size = Vector2(0, ROW_H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06 if index % 2 == 0 else 0.0)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 4
	pc.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	pc.add_child(row)
	var ic := RowIcon.new()
	ic.letter = letter
	ic.col = col
	ic.custom_minimum_size = Vector2(18, 18)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	# Name und Zustand untereinander (Zustand 12 px darunter): die Zeile bleibt schmal, die Rezeptspalte rechts behaelt ihre Breite
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(tv)
	var nl := Label.new()
	nl.text = title
	_style_label(nl, 14, COL_TEXT)
	nl.clip_text = true   # T416: Rezeptname einzeilig (nie breiter als die Spalte)
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.set_meta("single", true)
	tv.add_child(nl)
	var sl := Label.new()
	if state_name != "":
		sl.name = state_name
	sl.text = state
	sl.visible = state != ""
	_style_label(sl, 12, state_col)
	tv.add_child(sl)
	for b in buttons:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	if reason != "":   # T544: Kosten oben, darunter ueber die volle Breite je Grund ein Feld mit hoechstens zwei Zeilen - nichts wird abgeschnitten
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 0)
		pc.remove_child(row)
		rows.add_child(row)
		var k := 0
		for e in CraftHints.entries(reason.replace("Quelle: Verarbeiten (Tab) - ", "Quelle: ")):   # hier ist man schon im Verarbeiten-Fenster
			var rl := Label.new()
			rl.name = reason_name if k == 0 else "%s_%d" % [reason_name, k + 1]
			rl.text = e
			_style_label(rl, 12, COL_MISSING)
			rows.add_child(rl)
			k += 1
		pc.add_child(rows)
	return pc

func _row_button(node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b

## T373: Topf aus dem Gepaeck auf das Feuer in Reichweite stellen.
func _on_place_pot() -> void:
	if cooking != null and cooking.place_carried():
		close_panel()

## T173: Flugdrache aus dem Gepaeck 1,5 m vor dem Spieler auslegen.
func _on_place_glider() -> void:
	if glider != null and glider.place_carried():
		close_panel()

func _on_place_sled() -> void:   # T456
	if sleds != null and sleds.place_carried():
		close_panel()

func _on_place_boat() -> void:
	if boats != null and boats.place_carried():
		close_panel()

## T59: Werkzeuge der Werkzeugstufe (Stufe 1, Werkbank): Besitz oder Herstellen-Knopf. Knoten: Tool_<id>, ToolBtn_<id>, ToolReason_<id>.
## T182: je Werkzeug eine Zeile: Symbol, Name, Zustand (bereit / in der Hand / n Pfeile / im Wasser weggesteckt, sonst der Grund), Knopf rechts.
func _build_tools_block() -> void:
	var head := _section("Werkzeuge", "Tools")
	head.name = "ToolsHead"
	var n := 0
	for id in HandTool.PANEL_ORDER:
		var st := hand.craft_state(id)
		var btns: Array[Button] = []
		var state := ""
		var scol := COL_DIM
		if hand.owned.has(id):
			state = "in der Hand" if hand.current == id else "bereit"
			if hand.stowed == id:
				state = "im Wasser weggesteckt"
			if id == &"bow":
				state += " - %d Pfeile" % inventory.count(&"arrow")
			scol = COL_SELECT if hand.current == id else COL_TEXT
		else:
			var parts: Array[String] = []
			var tcost: Dictionary = HandTool.recipe(id)["cost"]
			for m: StringName in tcost:
				parts.append("%d %s" % [tcost[m], MAT_NAMES[m]])
			var tid: StringName = id
			var btn := _row_button("ToolBtn_%s" % id, "Herstellen", func():
				if hand.craft(tid):
					flash(hand.message)
				_sig = ""
				_refresh(true))
			btn.disabled = not st["ok"]
			btns.append(btn)
			state = "baubar: " + ", ".join(parts) if st["ok"] else st["reason"]
			btn.tooltip_text = "Kosten: " + ", ".join(parts)
			scol = COL_DIM if st["ok"] else COL_MISSING
		var name := HandTool.tool_name(id)
		_inv_box.add_child(_item_row("Tool_%s" % id, name.left(1), Color(0.78, 0.74, 0.62), name, state, btns, n, "ToolReason_%s" % id, scol))
		n += 1
	# T152: Pfeile (wiederholbar, ueberall, sobald ein Bogen da ist)
	var ast := Bow.craft_state(inventory, hand.owned.has(&"bow"))
	var abtn := _row_button("ToolBtn_arrows", "+%d" % Bow.PER_CRAFT, func():
		if Bow.craft_arrows(inventory, hand.owned.has(&"bow")):
			flash("%d Pfeile hergestellt" % Bow.PER_CRAFT)
		_sig = ""
		_refresh(true))
	abtn.disabled = not ast["ok"]
	var astate: String = "%d im Gepaeck - 2 Holz, 1 Faser" % inventory.count(&"arrow") if ast["ok"] else ast["reason"] + " - 2 Holz, 1 Faser"
	_inv_box.add_child(_item_row("Tool_arrows", "P", Color(0.78, 0.74, 0.62), "Pfeile", astate, [abtn], n, "ToolReason_arrows", COL_DIM if ast["ok"] else COL_MISSING))
	# T241: Explosivpfeile (Werkbank in der Naehe)
	var bench: bool = hand.builder != null and Unlocks.check({"unlock": {"art": &"werkbank"}}, hand.builder.unlock_ctx())["ok"]
	var est := Bow.explosive_state(inventory, hand.owned.has(&"bow"), bench)
	var ebtn := _row_button("ToolBtn_explosive", "+%d" % Bow.PER_CRAFT, func():
		if Bow.craft_explosive(inventory, hand.owned.has(&"bow"), bench):
			flash("%d Explosivpfeile hergestellt" % Bow.PER_CRAFT)
		_sig = ""
		_refresh(true))
	ebtn.disabled = not est["ok"]
	var estate: String = "%d im Gepaeck - 1 Schwefel, 1 Kohle, 2 Faser" % inventory.count(&"explosive_arrow") if est["ok"] else est["reason"] + " - 1 Schwefel, 1 Kohle, 2 Faser"
	_inv_box.add_child(_item_row("Tool_explosive", "X", Color(0.85, 0.45, 0.25), "Explosivpfeile", estate, [ebtn], n + 1, "ToolReason_explosive", COL_DIM if est["ok"] else COL_MISSING))
	_mod_rows(bench, n + 2)

## T325: Veredelungen: je Werkzeug eine Zeile mit Stufe und den zwei Plaetzen, darunter die sichtbaren Veredelungen (Bauen / Einsetzen / Abnehmen an der
## Werkbank). Knoten: ModSlots_<werkzeug>, Mod_<id>, ModBtn_<id>, ModReason_<id>.
func _mod_rows(bench: bool, n: int) -> void:
	var ctx: Dictionary = hand.builder.unlock_ctx() if hand.builder != null else {}
	for tool_id: StringName in Veredelung.TOOLS:
		var ids := Veredelung.of_tool(tool_id).filter(func(id): return Veredelung.visible(id, hand, ctx))
		if ids.is_empty():
			continue
		var nm := HandTool.tool_name(tool_id)
		var names: Array = hand.fitted_of(tool_id).map(func(id): return Veredelung.TABLE[id]["name"])
		while names.size() < Veredelung.MAX_FIT:
			names.append("leer")
		var lvl: String = HandTool.LEVEL_NAMES[hand.level(tool_id)]
		_inv_box.add_child(_item_row("ModSlots_%s" % tool_id, "V", Color(0.60, 0.55, 0.85), "%s%s veredeln" % [nm, " (%s)" % lvl if lvl != "" else ""], "Platz 1: %s, Platz 2: %s" % [names[0], names[1]], [], n, "ModSlotText_%s" % tool_id, COL_DIM))
		n += 1
		for id: StringName in ids:
			var row: Dictionary = Veredelung.TABLE[id]
			var st := Veredelung.state(id, hand, bench)
			var btn := _row_button("ModBtn_%s" % id, st["button"], func():
				flash(Veredelung.press(id, hand, bench))
				_sig = ""
				_refresh(true))
			btn.disabled = not st["ok"]
			var info: String = row["text"] + ("" if hand.built.has(id) else " - " + Veredelung.cost_text(row["cost"]))
			if not st["ok"]:
				info = "%s - %s" % [st["reason"], info]
			_inv_box.add_child(_item_row("Mod_%s" % id, row["name"].left(1), Color(0.60, 0.55, 0.85), row["name"], info, [btn], n, "ModReason_%s" % id, COL_DIM if st["ok"] else COL_MISSING))
			n += 1

## T411: Kleidung: drei Stuecke mit Kosten, Waerme und Herstellen-Knopf (an der Werkbank). Knoten: Cloth_<id>, ClothBtn_<id>, ClothReason_<id>. Angezogen wird im K-Fenster.
func _build_clothing_block() -> void:
	var head := _section("Kleidung", "Clothing")
	head.name = "ClothingHead"
	var n := 0
	for id in Clothing.ORDER:
		var st := clothing.craft_state(id)
		var btns: Array[Button] = []
		var state := ""
		var why := ""   # T544: Grund steht in eigenen Zeilen unter den Kosten
		var scol := COL_DIM
		if clothing.owned.has(id):
			state = "angezogen" if clothing.is_worn(id) else "bereit - K oeffnet, E zieht an"
			scol = COL_SELECT if clothing.is_worn(id) else COL_TEXT
		else:
			var parts: Array[String] = []
			var cost: Dictionary = Clothing.PIECES[id]["cost"]
			for m: StringName in cost:
				parts.append("%d %s" % [cost[m], MAT_NAMES[m]])
			var cid: StringName = id
			var btn := _row_button("ClothBtn_%s" % id, "Herstellen", func():
				if clothing.craft(cid):
					flash(clothing.message)
				_sig = ""
				_refresh(true))
			btn.disabled = not st["ok"]
			btns.append(btn)
			state = "baubar: " + ", ".join(parts) if st["ok"] else ", ".join(parts)
			why = "" if st["ok"] else str(st["reason"])
			btn.tooltip_text = "Kosten: " + ", ".join(parts)
			scol = COL_DIM if st["ok"] else COL_MISSING
		var nm: String = Clothing.PIECES[id]["name"]
		_inv_box.add_child(_item_row("Cloth_%s" % id, nm.left(1), Clothing.PIECES[id]["color"], "%s (+%.0f K)" % [nm, float(Clothing.PIECES[id]["warm"])], state, btns, n, ("ClothReason_%s" if why == "" else "ClothCost_%s") % id, scol if why == "" else COL_DIM, why, "ClothReason_%s" % id))
		n += 1

## T191: Bereich Verarbeiten: die vier Wasser-Rezepte, je Zeile Kosten -> Ergebnis und Knopf. Knoten Craft_<id>, CraftBtn_<id>, CraftState_<id>.
func _build_craft_block() -> void:
	var head := _section("Verarbeiten", "Craft")
	head.name = "CraftHead"
	var n := 0
	for r: Dictionary in WaterSkin.RECIPES:
		var id: StringName = r["id"]
		var st := water_skin.craft_state(id)
		var btn := _row_button("CraftBtn_%s" % id, "Herstellen", func():
			water_skin.craft(id)
			_sig = ""
			_refresh(true))
		btn.disabled = not st["ok"]
		var out: StringName = (r["out"] as Dictionary).keys()[0]
		var state := WaterSkin.recipe_text(id)
		_inv_box.add_child(_item_row("Craft_%s" % id, "", MAT_COLORS.get(out, COL_TEXT), r["name"], state, [btn], n, ("CraftState_%s" if st["ok"] else "CraftCost_%s") % id, COL_DIM, "" if st["ok"] else str(st["reason"]), "CraftState_%s" % id))
		n += 1
	for hid: StringName in WaterSkin.HERB_STEWS:   # T321: erst sichtbar, wenn das Kraut im Gepaeck ist
		if inventory.count(WaterSkin.HERB_STEWS[hid][0]) <= 0:
			continue
		var hst := water_skin.craft_state(hid)
		var hbtn := _row_button("CraftBtn_%s" % hid, "Herstellen", func():
			water_skin.craft(hid)
			_sig = ""
			_refresh(true))
		hbtn.disabled = not hst["ok"]
		var cost := water_skin.herb_cost(hid)
		var txt := ", ".join(cost.keys().map(func(m): return "%d %s" % [cost[m], MAT_NAMES[m]])) + " -> 1 " + WaterSkin.herb_stew_name(hid)   # T541: wie die anderen Zeilen
		_inv_box.add_child(_item_row("Craft_%s" % hid, "", MAT_COLORS[hid], WaterSkin.herb_stew_name(hid), txt, [hbtn], n, ("CraftState_%s" if hst["ok"] else "CraftCost_%s") % hid, COL_DIM, "" if hst["ok"] else str(hst["reason"]), "CraftState_%s" % hid))
		n += 1

## Tech-Tree (T37): eine Spalte je Stufe (Kopf mit Titel und Zustand der Stufe, darunter die Rezepte in Listenreihenfolge).
## Knotennamen fuer Tests: Stage_<n>, GroupHeader_<n>, GroupStatus_<n>, Row_<id>, Name_<id>, Reason_<id>.
## T497: Umlaute und Gross/Klein glaetten ("ue" findet "Bruecke", "ü" ebenfalls).
static func fold(s: String) -> String:
	var t := s.to_lower().strip_edges()
	for p: Array in [["ä", "ae"], ["ö", "oe"], ["ü", "ue"], ["ß", "ss"]]:
		t = t.replace(p[0], p[1])
	return t

## T497: Treffer, wenn jedes Wort der Anfrage in Name oder Kategorie vorkommt (Teiltreffer mitten im Wort).
static func search_matches(r: Dictionary, query: String) -> bool:
	var hay := fold(str(r.get("name", ""))) + " " + fold(str(CAT_NAMES[recipe_cat(r)]))
	for w: String in fold(query).split(" ", false):
		if not hay.contains(w):
			return false
	return true

func _on_search_changed(t: String) -> void:
	search_text = t
	_clear(_rows_box)
	_row_buttons.clear()
	_build_tree()

func _clear_search() -> void:
	_search.text = ""
	_on_search_changed("")

func _choose_first_hit() -> void:
	if not search_hits.is_empty():
		choose(search_hits[0])

## T497: waehrend einer Suche die Treffer als fortlaufende Kartenliste (Reihenfolge wie im Baum: Stufe, Gruppe, baubar zuerst); ohne Gruppenkoepfe.
func _build_search_list() -> void:
	var ctx := _ctx()
	var by_stage := {}
	for r in Recipes.menu():
		if hide_missing_plans and plan_hidden(r, ctx):
			continue   # T195 gilt auch in der Suche
		if not search_matches(r, search_text):
			continue
		var st := Unlocks.stage(r)
		if not by_stage.has(st):
			by_stage[st] = []
		(by_stage[st] as Array).append(r)
	var order := by_stage.keys()
	order.sort()
	search_hits.clear()
	for st: int in order:
		for cat: StringName in CAT_ORDER:
			var rows: Array = (by_stage[st] as Array).filter(func(r: Dictionary) -> bool: return recipe_cat(r) == cat)
			for r: Dictionary in sorted_buildable_first(rows, ctx):
				_rows_box.add_child(_make_row(r))
				search_hits.append(r["id"])
	if search_hits.is_empty():
		var none := Label.new()
		none.name = "NoRecipeFound"
		none.text = "Kein Rezept gefunden."
		_style_label(none, 15, COL_DIM)
		_rows_box.add_child(none)
		_detail.text = "Kein Treffer"
	else:
		_detail.text = "%d Treffer" % search_hits.size()

func _build_tree() -> void:
	search_hits.clear()
	if search_text.strip_edges() != "":
		_build_search_list()
		return
	var ctx := _ctx()
	var groups := {}
	for r in Recipes.menu():
		if hide_missing_plans and plan_hidden(r, ctx):
			continue   # T195: fehlender Plan - Zeile und (wenn sonst leer) ihre Gruppe erscheinen gar nicht
		var st := Unlocks.stage(r)
		if not groups.has(st):
			groups[st] = []
		(groups[st] as Array).append(r)
	var order := groups.keys()
	order.sort()
	for st: int in order:
		var col := VBoxContainer.new()
		col.name = "Stage_%d" % st
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size = Vector2(150, 0)
		col.add_theme_constant_override("separation", 4)
		var head := Label.new()
		head.name = "GroupHeader_%d" % st
		head.text = Unlocks.stage_title(st)
		_style_label(head, 15, COL_SELECT)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# T166-Nachtrag: jede Gruppe ein- und ausklappbar (Knopf vor dem Kopf, Maus und Tastatur)
		var hrow := HBoxContainer.new()
		hrow.name = "GroupHead_%d" % st
		hrow.add_theme_constant_override("separation", 4)
		var tg := Button.new()
		tg.name = "GroupToggle_%d" % st
		var is_c: bool = collapsed.get(st, false)
		tg.text = "+" if is_c else "-"
		tg.tooltip_text = "Gruppe aufklappen (%d)" % (groups[st] as Array).size() if is_c else "Gruppe einklappen"
		tg.custom_minimum_size = Vector2(22, 22)
		tg.focus_mode = Control.FOCUS_ALL
		tg.pressed.connect(toggle_group.bind(st))
		hrow.add_child(tg)
		hrow.add_child(head)
		col.add_child(hrow)
		var status := Label.new()
		status.name = "GroupStatus_%d" % st
		var first: Dictionary = groups[st][0]
		var lock := Unlocks.check(first, ctx)
		status.text = "frei" if lock["ok"] else str(lock["reason"])
		if st == Unlocks.STAGE_OTHER:
			status.text = "" if lock["ok"] else "gesperrt"
		_style_label(status, 12, COL_TEXT if lock["ok"] else COL_MISSING)
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(status)
		# T446: Zaehler "<n> von <m> baubar" (wirklich herstellbar jetzt: freigeschaltet, Werkbank in Reichweite, Kosten im Inventar)
		var n_ok := 0
		for r: Dictionary in groups[st]:
			if is_buildable(r, ctx):
				n_ok += 1
		var cnt := Label.new()
		cnt.name = "GroupBuildable_%d" % st
		cnt.text = "%d von %d baubar" % [n_ok, (groups[st] as Array).size()]
		_style_label(cnt, 12, COL_TEXT if n_ok > 0 else COL_DIM)
		col.add_child(cnt)
		if collapsed.get(st, false):
			var more := Label.new()
			more.name = "GroupCollapsed_%d" % st
			more.text = "%d Module - eingeklappt" % (groups[st] as Array).size()
			_style_label(more, 12, COL_DIM)
			col.add_child(more)
		else:
			# T446: feste Untergruppen (Feld cat im Rezept), leere erscheinen nicht; darin baubar zuerst, sonst stabile Reihenfolge
			for cat: StringName in CAT_ORDER:
				var rows: Array = []
				for r: Dictionary in groups[st]:
					if recipe_cat(r) == cat:
						rows.append(r)
				if rows.is_empty():
					continue
				rows = sorted_buildable_first(rows, ctx)
				col.add_child(_make_cat_head(st, cat, rows.size()))
				if not collapsed_cat.get(_cat_key(st, cat), false):
					for r: Dictionary in rows:
						col.add_child(_make_row(r))
		_rows_box.add_child(col)

## T166-Nachtrag: Gruppe ein-/ausklappen; der Fokus bleibt auf dem Knopf.
func toggle_group(st: int) -> void:
	collapsed[st] = not collapsed.get(st, false)
	_sig = ""
	_refresh(true)
	var tg := _rows_box.find_child("GroupToggle_%d" % st, true, false) as Button
	if tg != null:
		tg.grab_focus()

## T446: Untergruppe (Moebel, Landwirtschaft ...) ein-/ausklappen; der Fokus bleibt auf ihrem Knopf.
func toggle_cat(st: int, cat: StringName) -> void:
	var k := _cat_key(st, cat)
	collapsed_cat[k] = not collapsed_cat.get(k, false)
	_sig = ""
	_refresh(true)
	var tg := _rows_box.find_child("CatToggle_%s" % k, true, false) as Button
	if tg != null:
		tg.grab_focus()

static func _cat_key(st: int, cat: StringName) -> String:
	return "%d_%s" % [st, cat]

## T446: Kopfzeile einer Untergruppe: Klappknopf, Name, Zeilenzahl. Knoten CatHead_/CatToggle_/CatHeader_/CatCount_<Stufe>_<cat>.
func _make_cat_head(st: int, cat: StringName, n: int) -> HBoxContainer:
	var k := _cat_key(st, cat)
	var hr := HBoxContainer.new()
	hr.name = "CatHead_%s" % k
	hr.add_theme_constant_override("separation", 4)
	var tg := Button.new()
	tg.name = "CatToggle_%s" % k
	var is_c: bool = collapsed_cat.get(k, false)
	tg.text = "+" if is_c else "-"
	tg.tooltip_text = ("%s aufklappen (%d)" if is_c else "%s einklappen (%d)") % [CAT_NAMES[cat], n]
	tg.custom_minimum_size = Vector2(22, 22)
	tg.focus_mode = Control.FOCUS_ALL
	tg.pressed.connect(toggle_cat.bind(st, cat))
	hr.add_child(tg)
	var l := Label.new()
	l.name = "CatHeader_%s" % k
	l.text = CAT_NAMES[cat]
	_style_label(l, 14, COL_SELECT)
	hr.add_child(l)
	var c := Label.new()
	c.name = "CatCount_%s" % k
	c.text = "(%d)" % n
	_style_label(c, 12, COL_DIM)
	hr.add_child(c)
	return hr

## T446: Kategorie eines Rezepts (Feld cat in data/recipes.gd); ohne Feld "Sonstiges".
static func recipe_cat(r: Dictionary) -> StringName:
	var c := StringName(r.get("cat", &"sonstiges"))
	return c if CAT_NAMES.has(c) else &"sonstiges"

## T446: wirklich herstellbar jetzt: freigeschaltet (Werkbank in Reichweite) und Kosten im Inventar.
func is_buildable(r: Dictionary, ctx: Dictionary) -> bool:
	return not is_locked(r, ctx) and missing(r, inventory).is_empty()

## T446: baubare Zeilen zuerst; innerhalb baubar und innerhalb gesperrt bleibt die bisherige Reihenfolge (stabil, kein sort_custom).
func sorted_buildable_first(rows: Array, ctx: Dictionary) -> Array:
	var ok: Array = []
	var rest: Array = []
	for r: Dictionary in rows:
		(ok if is_buildable(r, ctx) else rest).append(r)
	return ok + rest

## T166-Nachtrag: klebende Koepfe nachfuehren. Oberste sichtbare Zeile des Rasters bestimmen; liegen ihre Koepfe oberhalb des Sichtbereichs, stehen
## ihre Titel im Streifen, ausgerichtet an den Spalten. Gibt die gezeigten Titel zurueck (Pruefstand).
func update_sticky() -> Array:
	var shown := []
	if _sticky == null or _scroll == null or not panel_open:
		return shown
	var vp := _scroll.get_global_rect()
	var cols := _rows_box.get_children()
	var row_start := -1
	for i in range(0, cols.size(), TREE_COLUMNS):
		var bottom := 0.0
		for k in range(i, mini(i + TREE_COLUMNS, cols.size())):
			bottom = maxf(bottom, (cols[k] as Control).get_global_rect().end.y)
		if bottom > vp.position.y + 1.0:
			row_start = i
			break
	for k in TREE_COLUMNS:
		var sl := _sticky_labels[k]
		sl.visible = false
		if row_start < 0 or row_start + k >= cols.size():
			continue
		var col := cols[row_start + k] as Control
		var head := col.find_child("GroupHeader_*", true, false) as Label
		if head == null or head.get_global_rect().position.y >= vp.position.y - 0.5:
			continue   # der echte Kopf ist zu sehen
		sl.text = head.text
		sl.visible = true
		sl.position = Vector2(col.get_global_rect().position.x - _sticky.get_global_rect().position.x, 0)
		sl.size = Vector2(col.get_global_rect().size.x, 22)
		shown.append(head.text)
	return shown

## Rezeptkarte im Tech-Tree: Symbol, Name, darunter Zustand (bei gesperrten der Grund, auch zweizeilig) und Kosten.
func _make_row(r: Dictionary) -> Button:
	var ctx := _ctx()
	var locked := is_locked(r, ctx)
	var id: StringName = r["id"]
	var b := Button.new()
	b.name = "Row_%s" % id
	b.custom_minimum_size = Vector2(0, 70 if locked else 56)   # gesperrte Karten: Platz fuer den dreizeiligen Grund
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	b.clip_contents = true
	var selected: bool = id == builder.selected
	var st := _slot_style(selected, builder.active, locked)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("pressed", st)
	var hv := st.duplicate() as StyleBoxFlat
	hv.bg_color = hv.bg_color.lightened(0.12)
	b.add_theme_stylebox_override("hover", hv)
	var fo := st.duplicate() as StyleBoxFlat
	fo.border_color = Color(0.55, 0.80, 1.0)
	fo.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", fo)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_piece_icon(r, Vector2(40, 32), locked))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := Label.new()
	n.name = "Name_%s" % id
	n.text = r["name"]
	_style_label(n, 15, COL_DIM if locked else COL_TEXT)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(n)
	var sl := Label.new()
	sl.name = "Reason_%s" % id
	sl.text = state_text(r, inventory, ctx)
	var miss := missing(r, inventory)
	_style_label(sl, 11, COL_DIM if locked else (COL_TEXT if miss.is_empty() else COL_MISSING))
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sl)
	if not locked:
		v.add_child(_chip_row(r))   # T446: Kosten als Chips in Materialfarbe statt Icon+Zahl
	h.add_child(v)
	b.pressed.connect(func(): choose(id))
	b.focus_entered.connect(func(): _show_detail(id))
	b.mouse_entered.connect(func(): _show_detail(id))
	_row_buttons[id] = b
	return b

func _show_detail(id: StringName) -> void:
	var r := Recipes.find(id)
	if r.is_empty():
		_detail.text = ""
		return
	var ctx := _ctx()
	var st := state_text(r, inventory, ctx)
	var miss := missing(r, inventory)
	if st.begins_with("Fehlt: ") and not miss.is_empty():
		st = "Fehlt: " + CraftHints.text(miss, inventory)   # T369/T386: woher das Fehlende kommt
	_detail.text = "%s - %s" % [r["name"], st]

# ---------------------------------------------------------------- Bedienung

## Rezept waehlen (Klick, Enter, Zifferntaste). Gesperrte Rezepte werden abgelehnt.
func choose(id: StringName) -> bool:
	var r := Recipes.find(id)
	if r.is_empty():
		return false
	if is_locked(r, _ctx()):
		flash("Gesperrt: %s (%s)" % [r["name"], unlock_text(r, _ctx())])
		return false
	builder.select(id)
	if not builder.active:
		builder.toggle_build()
	if panel_open:
		close_panel()
	return true

## T245/T364: Bauliste aus/ein, sofort in die Spieler-Einstellungen geschrieben.
func set_list_hidden(on: bool) -> void:
	list_hidden = on
	PlayerSettings.set_bool("build_list_hidden", on)
	_update_build_list()

## T245: Mausrad waehlt das naechste freie Modul der Hotbar (dieselbe Liste wie 1-9), gesperrte werden uebersprungen.
func wheel_slot(step: int) -> void:
	var cur := -1
	for i in SLOTS:
		if slot_recipe(i).get("id", &"") == builder.selected:
			cur = i
	for n in range(1, SLOTS + 1):
		var i := posmod(cur + step * n, SLOTS)
		var r := slot_recipe(i)
		if not r.is_empty() and not is_locked(r, _ctx()):
			builder.select(r["id"])
			return

func _update_build_list() -> void:
	if builder == null or _hotbar == null:
		return
	_hotbar.visible = not list_hidden
	_build_line.visible = list_hidden and builder.active   # beim Erkunden bleibt unten alles frei
	if _build_line.visible:
		var slot := 0
		for i in SLOTS:
			if slot_recipe(i).get("id", &"") == builder.selected:
				slot = i + 1
		_build_line.text = "%s%s   -   1-%d / Mausrad waehlt   -   V: Liste" % [("[%d] " % slot) if slot > 0 else "", Recipes.find(builder.selected).get("name", "?"), mini(Recipes.menu().size(), SLOTS)]
		var vp := get_viewport().get_visible_rect().size
		_build_line.size = Vector2(vp.x, 24)
		_build_line.position = Vector2(0, vp.y - 34)

func choose_slot(i: int) -> bool:
	var r := slot_recipe(i)
	return not r.is_empty() and choose(r["id"])

func open_panel() -> void:
	panel_open = true
	search_text = ""   # T497: beim Oeffnen ist das Suchfeld leer
	if _search != null:
		_search.text = ""
	_fit_panel()
	_backdrop.visible = true
	_panel_wrap.visible = true
	_set_mouse(false)
	_set_blocked(true)
	_sig = ""
	_refresh(true)
	var first: StringName = builder.selected if _row_buttons.has(builder.selected) else (Recipes.list()[0]["id"] if not Recipes.list().is_empty() else &"")
	if _row_buttons.has(first):
		(_row_buttons[first] as Button).grab_focus()

func close_panel() -> void:
	panel_open = false
	_backdrop.visible = false
	_panel_wrap.visible = false
	var f := get_viewport().gui_get_focus_owner()
	if f != null:
		f.release_focus()
	_set_mouse(true)
	_set_blocked(false)
	_sig = ""
	_refresh(true)

func toggle_panel() -> void:
	if panel_open:
		close_panel()
	else:
		open_panel()

func _set_mouse(captured: bool) -> void:
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

func _set_blocked(b: bool) -> void:
	if player != null:
		player.ui_blocked = b
	if gathering != null:
		gathering.blocked = b
	if builder != null:
		builder.blocked = b
	if pois != null:
		pois.blocked = b
	if hand != null:
		hand.blocked = b

## Frueher als der GUI-Fokus (Tab wuerde sonst als Fokuswechsel verbraucht), vor Spieler und Bauer.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if list_hidden and builder != null and builder.active and not panel_open and not Modals.any_open():   # T245: Mausrad nur bei ausgeblendeter Liste
			wheel_slot(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if Modals.any_open():
		return   # T155: ein Dialog ist offen: Ziffern, Tab und Esc gehoeren ihm, nicht der Hotbar / dem Panel
	var k: int = event.physical_keycode
	if panel_open and _search != null and k != KEY_TAB:   # T497: Suchfeld
		if k == KEY_ESCAPE and search_text != "":
			_clear_search()   # erstes Esc leert, das zweite schliesst
			get_viewport().set_input_as_handled()
			return
		if k == KEY_DOWN and _search.has_focus() and not search_hits.is_empty() and _row_buttons.has(search_hits[0]):
			(_row_buttons[search_hits[0]] as Button).grab_focus()
			get_viewport().set_input_as_handled()
			return
		if k != KEY_ESCAPE:
			if _search.has_focus():
				return   # Ziffern, Buchstaben und Pfeile gehoeren dem Feld
			if k >= KEY_A and k <= KEY_Z and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
				_search.grab_focus()   # Tippen ohne Klick: der Buchstabe landet im Feld
				return
	if k == KEY_TAB:
		toggle_panel()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and panel_open:
		close_panel()
		get_viewport().set_input_as_handled()
	elif k >= KEY_1 and k <= KEY_8 and hand != null and hand.flute_out and not panel_open:   # T481: in der Hand spielen die Ziffern Toene
		hand.play_note(k - KEY_1)
		get_viewport().set_input_as_handled()
	elif k >= KEY_1 and k <= KEY_9:
		choose_slot(k - KEY_1)
		get_viewport().set_input_as_handled()
	elif k == KEY_V and not event.shift_pressed and builder != null and not panel_open:   # T440: Shift+V gehoert der Minikarte (world.gd)
		set_list_hidden(not list_hidden)
		if list_hidden and not builder.active:
			flash("Bauleiste aus - V holt sie zurueck")
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- Zeichnen

## T60/T158: Herzen mit Viertelfuellung: jedes Herz fuellt sich von unten nach oben (0, 1/4, 1/2, 3/4, voll; je Viertel ein Viertel der Hoehe), dunkler
## T384: kleines Zeichen links neben den Herzen, solange eine Mahlzeit wirkt.
func add_satiety(s: Satiety) -> void:
	var badge := SatietyBadge.new()
	badge.name = "Satiety"
	badge.satiety = s
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	badge.offset_top = 14.0
	badge.offset_left = -170.0
	badge.offset_right = -96.0
	badge.offset_bottom = 40.0
	if vitals != null:   # T322: bei sechs Herzen reicht das erste bis an das Zeichen - dann 4 px nach links
		vitals.changed.connect(func():
			var dx := -4.0 if vitals.heart_slots() >= 6 else 0.0
			badge.offset_left = -170.0 + dx
			badge.offset_right = -96.0 + dx)

## T400: duenner Balken unter den Herzen, so breit wie sie. Keine Zahl, keine Warnung.
func add_stamina(s: Stamina) -> void:
	if _hearts == null:
		return
	var bar := StaminaBar.new()
	bar.name = "Stamina"
	bar.stamina = s
	bar.vitals = vitals
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	# T409: Leiste in die Luecke zwischen Thermometer und Herzen - dort ueberdeckt sie im Koop nichts.
	bar.offset_left = -172.0
	bar.offset_right = -108.0
	bar.offset_top = 32.0     # T413: 11 px hoch (vorher 8) und tiefer (vorher 24..32), auf Hoehe der unteren Herzenhaelfte
	bar.offset_bottom = 43.0
	# T402: Beschriftung "Ausdauer" links neben dem Balken, gleiche Sichtbarkeit wie die Leiste.
	var cap := Label.new()
	cap.name = "StaminaLabel"
	cap.text = "Ausdauer"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_theme_font_size_override("font_size", 11)
	cap.add_theme_color_override("font_color", Color(0.93, 0.95, 0.92, 0.85))
	cap.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	cap.add_theme_constant_override("shadow_offset_x", 1)
	cap.add_theme_constant_override("shadow_offset_y", 1)
	add_child(cap)
	cap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cap.offset_left = -172.0
	cap.offset_right = -108.0
	cap.offset_top = 8.0      # T413: Schriftoberkante (4 px unter der Labelkante) liegt dann bei y 12 = Oberkante des Thermometerfelds
	cap.offset_bottom = 22.0
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.visible = false
	bar.caption = cap

## T401: Thermometer mit der gefuehlten Temperatur, links neben dem Brotzeichen. Warm und trocken unsichtbar.
func add_frost(f: Frost) -> void:
	var badge := FrostBadge.new()
	badge.name = "Frost"
	badge.frost = f
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(badge)
	badge.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	badge.offset_top = 12.0
	badge.offset_left = -286.0
	badge.offset_right = -174.0
	badge.offset_bottom = 42.0

## Farbe nach Stufe: warm (nur nass) weiss, kuehl hellblau, kalt blau, beissend violett.
class FrostBadge extends Control:
	const INK: Array[Color] = [Color(0.96, 0.96, 0.92), Color(0.66, 0.91, 1.0), Color(0.33, 0.60, 1.0), Color(0.80, 0.42, 1.0)]
	var frost: Frost
	var text := ""            ## was gerade dasteht ("" = nichts)
	var stage := Frost.WARM
	var pulse := INF          ## T410: Sekunden seit dem Stufenwechsel (INF: ruhig)
	var pulses := 0           ## Zaehler fuer Pruefungen
	const PULSE_S := 0.4
	var _font: FontVariation

	func _init() -> void:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.8

	func _process(_delta: float) -> void:
		var t := "%d °C" % roundi(frost.felt) if frost != null and frost.shown else ""
		var s: int = frost.stage if frost != null else Frost.WARM
		if pulse != INF:
			pulse += _delta
			if pulse >= PULSE_S:
				pulse = INF
				scale = Vector2.ONE
			else:
				var k := 1.0 + 0.3 * sin(PI * pulse / PULSE_S)
				pivot_offset = size * 0.5
				scale = Vector2(k, k)
		if text != "" and t != "" and s != stage:   # T410: Stufenwechsel bei sichtbarem Thermometer: einmal pulsieren
			pulse = 0.0
			pulses += 1
		if t != text or s != stage:
			text = t
			stage = s
			queue_redraw()

	func _draw() -> void:
		if text == "":
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.55))
		var ink := INK[stage]
		draw_rect(Rect2(7, 5, 6, 16), ink, false, 1.5)   # Roehre
		draw_rect(Rect2(8.5, 13, 3, 9), ink)             # Saeule
		draw_circle(Vector2(10, 22), 5.5, ink)           # Kugel
		# T405: Schrift so gross wie die Ressourcenzahlen (17 px) - 24 war zu wuchtig im HUD.
		draw_string(_font, Vector2(20, 23), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 22.0, 20, ink)

class StaminaBar extends Control:
	var stamina: Stamina
	var vitals: Vitals
	var _shown := -1   ## gezeichnete Fuellung in halben Pixeln (-1 = unsichtbar)
	var caption: Label   ## T402: "Ausdauer" links neben dem Balken, gleiche Sichtbarkeit

	func _width() -> float:
		return minf(vitals.heart_slots() * 34.0 - 8.0, size.x - 8.0)   # T409: in der Luecke schmaler als die Herzen

	func _process(_delta: float) -> void:
		var v := roundi(_width() * 2.0 * stamina.value / Stamina.MAX) if stamina != null and stamina.visible() else -1
		if caption != null:
			var want := v >= 0
			if caption.visible != want:
				caption.visible = want
		if v != _shown:
			_shown = v
			queue_redraw()

	func _draw() -> void:
		if _shown < 0:
			return
		var w := _width()
		var x := size.x - w - 4.0   # rechtsbuendig wie die Herzen
		draw_rect(Rect2(x, 0, w, size.y), Color(0.0, 0.0, 0.0, 0.5))
		var col := Color(0.95, 0.55, 0.20) if stamina.lock > 0.0 or stamina.value < Stamina.LOW else Color(0.62, 0.90, 0.45)
		draw_rect(Rect2(x + 1.0, 1.0, (w - 2.0) * stamina.value / Stamina.MAX, size.y - 2.0), col)

## T384: Brotlaib und Restzeit, kein Balken. Ohne Mahlzeit unsichtbar.
class SatietyBadge extends Control:
	var satiety: Satiety
	var _shown := ""

	func _process(_delta: float) -> void:
		var t := satiety.text() if satiety != null and satiety.full() else ""
		if t != _shown:
			_shown = t
			queue_redraw()

	func _draw() -> void:
		if _shown == "":
			return
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0.0, 0.0, 0.0, 0.35))
		var crust := Color(0.80, 0.55, 0.24)
		draw_circle(Vector2(11, 14), 6.0, crust)
		draw_circle(Vector2(19, 14), 6.0, crust)
		draw_rect(Rect2(11, 8, 8, 12), crust)
		for k in 3:
			draw_line(Vector2(10 + k * 5, 10), Vector2(13 + k * 5, 14), Color(0.95, 0.80, 0.50), 1.5)
		draw_string(ThemeDB.fallback_font, Vector2(30, 19), _shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.98, 0.96, 0.90))

## Grund = verloren. Anzahl = vitals.max_hearts (T159: vier). `pulse` > 0 laesst die Herzen kurz rot pulsieren (T160).
class HeartsBar extends Control:
	var vitals: Vitals
	var pulse := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(4 * 34.0, 30.0)

	func _process(delta: float) -> void:
		if pulse > 0.0:
			pulse = maxf(pulse - delta, 0.0)
			queue_redraw()

	static func heart_points(c: Vector2) -> PackedVector2Array:
		return PackedVector2Array([c + Vector2(0, 12), c + Vector2(-13, -1), c + Vector2(-13, -7), c + Vector2(-8, -12), c + Vector2(-3, -12), c + Vector2(0, -8), c + Vector2(3, -12), c + Vector2(8, -12), c + Vector2(13, -7), c + Vector2(13, -1)])

	## Fuellung (0..1) des Herzens i bei q Vierteln.
	static func fill_of(i: int, q: int) -> float:
		return clampf(float(q - i * Vitals.QUARTERS) / Vitals.QUARTERS, 0.0, 1.0)

	func _draw() -> void:
		if vitals == null:
			return
		var n := vitals.heart_slots()   # T321: mit Rosmarin eines mehr
		var x0 := size.x - n * 34.0   # rechtsbuendig: rechts daneben beginnt die Hinweiszeile
		var red := Color(0.88, 0.18, 0.22).lerp(Color(1.0, 0.55, 0.5), clampf(pulse / 0.6, 0.0, 1.0) * absf(sin(pulse * 18.0)))
		for i in n:
			var c := Vector2(x0 + 17.0 + i * 34.0, 15.0)
			var pts := heart_points(c)
			var amber := i >= Vitals.MAX_HEARTS   # T159: das vierte Herz (Bernstein)
			draw_colored_polygon(pts, Color(0.16, 0.08, 0.09, 0.55))   # leerer Grund
			var fr := fill_of(i, vitals.quarters)
			if fr > 0.0:
				var top := c.y + 12.0 - 24.0 * fr   # Herz reicht von c.y-12 bis c.y+12
				var clip := PackedVector2Array([Vector2(c.x - 20, top), Vector2(c.x + 20, top), Vector2(c.x + 20, c.y + 20), Vector2(c.x - 20, c.y + 20)])
				for part in Geometry2D.intersect_polygons(pts, clip):
					draw_colored_polygon(part, Color(0.95, 0.62, 0.12) if amber else red)
			draw_polyline(pts + PackedVector2Array([pts[0]]), (Color(0.55, 0.32, 0.05) if amber else Color(0.45, 0.05, 0.08)) if fr > 0.0 else Color(0.75, 0.75, 0.78, 0.7), 2.0)

## T182: kleines Zeilensymbol (Kreis mit Anfangsbuchstabe) fuer Gepaeck und Werkzeuge.
## T191: Wassertropfen (Spitze oben) mit Glanzpunkt.
static func draw_drop(c: CanvasItem, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(s * 0.5, s * 0.06))
	for k in 13:
		var a := PI * (-0.15 + 1.3 * k / 12.0)
		pts.append(Vector2(s * 0.5 + cos(a) * s * 0.3, s * 0.62 + sin(a) * s * 0.3))
	c.draw_colored_polygon(pts, col)
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.45), 1.5)
	c.draw_circle(Vector2(s * 0.4, s * 0.6), s * 0.07, col.lightened(0.6))

class RowIcon extends Control:
	var letter := ""
	var col := Color.WHITE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		if letter == "":   # T191: Tropfen
			GameUi.draw_drop(self, s, col)
			return
		draw_circle(Vector2(s, s) * 0.5, s * 0.5, col)
		draw_arc(Vector2(s, s) * 0.5, s * 0.5, 0, TAU, 20, col.darkened(0.5), 1.5)
		var f := ThemeDB.fallback_font
		var fs := int(s * 0.7)
		var tw := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, Vector2((s - tw.x) * 0.5, s * 0.5 + fs * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.1, 0.12))

class MaterialIcon extends Control:
	var material_id: StringName = &"wood"

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var col: Color = GameUi.MAT_COLORS.get(material_id, Color.WHITE)
		var dark := col.darkened(0.45)
		match material_id:
			&"wood":
				# liegender Stamm mit Jahresring
				draw_rect(Rect2(s * 0.08, s * 0.28, s * 0.84, s * 0.44), col)
				draw_rect(Rect2(s * 0.08, s * 0.28, s * 0.84, s * 0.44), dark, false, 2.0)
				draw_circle(Vector2(s * 0.84, s * 0.5), s * 0.2, col.lightened(0.25))
				draw_arc(Vector2(s * 0.84, s * 0.5), s * 0.2, 0, TAU, 20, dark, 1.5)
				draw_arc(Vector2(s * 0.84, s * 0.5), s * 0.09, 0, TAU, 14, dark, 1.2)
			&"stone":
				var pts := PackedVector2Array([Vector2(s * 0.12, s * 0.78), Vector2(s * 0.22, s * 0.36), Vector2(s * 0.52, s * 0.14), Vector2(s * 0.84, s * 0.34), Vector2(s * 0.9, s * 0.78)])
				draw_colored_polygon(pts, col)
				draw_polyline(PackedVector2Array(pts) + PackedVector2Array([pts[0]]), dark, 2.0)
				draw_line(Vector2(s * 0.52, s * 0.14), Vector2(s * 0.5, s * 0.78), dark, 1.2)
			&"wax":
				# Wabe: Sechseck mit Mittellinie
				var hex := PackedVector2Array()
				for k in 6:
					var a := TAU * k / 6.0 + PI / 6.0
					hex.append(Vector2(s * 0.5 + cos(a) * s * 0.4, s * 0.5 + sin(a) * s * 0.4))
				draw_colored_polygon(hex, col)
				draw_polyline(hex + PackedVector2Array([hex[0]]), dark, 2.0)
				draw_circle(Vector2(s * 0.5, s * 0.5), s * 0.12, dark)
			&"shadow_tooth", &"wolf_pelt", &"stone_shard", &"old_coin", &"rock_heart", &"armor_plate", &"frost_pelt", &"lizard_skin", &"ember_stone", &"dragon_scale":
				# T166: Beute als Raute mit Glanzkante
				var dia := PackedVector2Array([Vector2(s * 0.5, s * 0.1), Vector2(s * 0.86, s * 0.5), Vector2(s * 0.5, s * 0.9), Vector2(s * 0.14, s * 0.5)])
				draw_colored_polygon(dia, col)
				draw_polyline(dia + PackedVector2Array([dia[0]]), dark, 2.0)
				draw_line(Vector2(s * 0.5, s * 0.1), Vector2(s * 0.5, s * 0.9), col.lightened(0.35), 1.2)
			&"water", &"stew":
				GameUi.draw_drop(self, s, col)   # T191
			&"leather":
				# T191: Fell mit eingerollten Ecken
				var hide := PackedVector2Array([Vector2(s * 0.2, s * 0.15), Vector2(s * 0.5, s * 0.25), Vector2(s * 0.8, s * 0.15), Vector2(s * 0.75, s * 0.5), Vector2(s * 0.85, s * 0.85), Vector2(s * 0.5, s * 0.75), Vector2(s * 0.15, s * 0.85), Vector2(s * 0.25, s * 0.5)])
				draw_colored_polygon(hide, col)
				draw_polyline(hide + PackedVector2Array([hide[0]]), dark, 1.5)
			&"clay":
				# T191: Lehmklumpen (flacher Ziegel)
				draw_rect(Rect2(s * 0.12, s * 0.4, s * 0.76, s * 0.38), col)
				draw_rect(Rect2(s * 0.12, s * 0.4, s * 0.76, s * 0.38), dark, false, 2.0)
				draw_line(Vector2(s * 0.12, s * 0.4), Vector2(s * 0.3, s * 0.26), dark, 1.5)
				draw_line(Vector2(s * 0.3, s * 0.26), Vector2(s * 0.94, s * 0.26), dark, 1.5)
				draw_line(Vector2(s * 0.94, s * 0.26), Vector2(s * 0.88, s * 0.4), dark, 1.5)
			&"retted_flax":
				# T191: Buendel mit Band
				for k in 4:
					var x := s * (0.3 + 0.13 * k)
					draw_line(Vector2(x, s * 0.9), Vector2(x + (k - 1.5) * s * 0.06, s * 0.1), col, 2.5)
				draw_rect(Rect2(s * 0.24, s * 0.5, s * 0.56, s * 0.1), dark)
			&"seed", &"grain":
				# T383: Koerner
				for q: Vector2 in [Vector2(0.35, 0.62), Vector2(0.65, 0.62), Vector2(0.5, 0.35)]:
					draw_circle(q * s, s * 0.17, col)
					draw_arc(q * s, s * 0.17, 0, TAU, 14, dark, 1.2)
			&"flour":
				# T383: Sack
				var sack := PackedVector2Array([Vector2(s * 0.38, s * 0.15), Vector2(s * 0.62, s * 0.15), Vector2(s * 0.58, s * 0.3), Vector2(s * 0.82, s * 0.85), Vector2(s * 0.18, s * 0.85), Vector2(s * 0.42, s * 0.3)])
				draw_colored_polygon(sack, col)
				draw_polyline(sack + PackedVector2Array([sack[0]]), dark, 1.5)
			&"bread":
				# T383: Laib mit Kerben
				var loaf := PackedVector2Array([Vector2(s * 0.12, s * 0.75), Vector2(s * 0.16, s * 0.48), Vector2(s * 0.34, s * 0.32), Vector2(s * 0.66, s * 0.32), Vector2(s * 0.84, s * 0.48), Vector2(s * 0.88, s * 0.75)])
				draw_colored_polygon(loaf, col)
				draw_polyline(loaf + PackedVector2Array([loaf[0]]), dark, 1.5)
				for k in 3:
					draw_line(Vector2(s * (0.32 + 0.16 * k), s * 0.42), Vector2(s * (0.4 + 0.16 * k), s * 0.56), dark, 1.5)
			&"resin", &"honey", &"mushroom", &"ice":
				# T76: Zusatzstoff als Tropfen/Kristall (Kreis mit Glanzpunkt)
				draw_circle(Vector2(s * 0.5, s * 0.55), s * 0.34, col)
				draw_arc(Vector2(s * 0.5, s * 0.55), s * 0.34, 0, TAU, 20, dark, 2.0)
				draw_circle(Vector2(s * 0.4, s * 0.45), s * 0.08, col.lightened(0.5))
			_:
				for k in 3:
					var x := s * (0.28 + 0.22 * k)
					var tip := Vector2(x + (k - 1) * s * 0.1, s * (0.12 + 0.1 * (k % 2)))
					draw_colored_polygon(PackedVector2Array([Vector2(x - s * 0.08, s * 0.9), tip, Vector2(x + s * 0.08, s * 0.9)]), col)
					draw_line(Vector2(x, s * 0.9), tip, dark, 1.0)

class PieceIcon extends Control:
	var recipe: Dictionary = {}
	var locked := false

	func _draw() -> void:
		if recipe.is_empty():
			return
		var col: Color = recipe["color"]
		if locked:
			col = col.lerp(Color(0.45, 0.45, 0.48), 0.75).darkened(0.15)
		var dark := col.darkened(0.5)
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var shape: StringName = recipe["shape"]
		var place: StringName = recipe["place"]
		if shape == &"slope" and place == &"wall":
			var gw := minf(w * 0.7, h * 1.3)
			var gp := PackedVector2Array([Vector2(cx - gw * 0.5, h * 0.94), Vector2(cx + gw * 0.5, h * 0.94), Vector2(cx + gw * 0.5, h * 0.08)])
			draw_colored_polygon(gp, col)
			draw_polyline(gp + PackedVector2Array([gp[0]]), dark, 2.0)
		elif shape == &"slope":
			var iw := minf(w * 0.8, h * 1.7)
			var pts := PackedVector2Array([Vector2(cx - iw * 0.5, h * 0.92), Vector2(cx + iw * 0.5, h * 0.92), Vector2(cx + iw * 0.5, h * 0.55), Vector2(cx - iw * 0.5, h * 0.1)])
			draw_colored_polygon(pts, col)
			draw_polyline(pts + PackedVector2Array([pts[0]]), dark, 2.0)
		elif place == &"free":
			# Freistehendes Modul (T35): Vorderansicht aus den Boxen des Rezepts (x gegen y), leuchtende Boxen orange
			var lo := Vector2(1e9, 1e9)
			var hi := Vector2(-1e9, -1e9)
			for b: Dictionary in recipe["boxes"]:
				lo = Vector2(minf(lo.x, b["c"].x - b["s"].x * 0.5), minf(lo.y, b["c"].y - b["s"].y * 0.5))
				hi = Vector2(maxf(hi.x, b["c"].x + b["s"].x * 0.5), maxf(hi.y, b["c"].y + b["s"].y * 0.5))
			var span := hi - lo
			var k := minf((w * 0.8) / maxf(span.x, 0.01), (h * 0.9) / maxf(span.y, 0.01))
			var ox := cx - span.x * k * 0.5
			var oy := h * 0.95
			for b: Dictionary in recipe["boxes"]:
				var rc := Rect2(ox + (b["c"].x - b["s"].x * 0.5 - lo.x) * k, oy - (b["c"].y + b["s"].y * 0.5 - lo.y) * k, maxf(b["s"].x * k, 1.5), maxf(b["s"].y * k, 1.5))
				var bc := Color(1.0, 0.62, 0.2) if b.get("emit", false) and not locked else col
				draw_rect(rc, bc)
				draw_rect(rc, dark, false, 1.0)
		elif place == &"wall":
			var iw := minf(w * 0.7, h * 1.3)
			var r := Rect2(cx - iw * 0.5, h * 0.06, iw, h * 0.88)
			draw_rect(r, col)
			draw_rect(r, dark, false, 2.0)
			if recipe.has("replaces"):
				draw_rect(Rect2(cx - iw * 0.2, h * 0.34, iw * 0.4, h * 0.6), Color(0.05, 0.06, 0.08))
			for gb: Dictionary in recipe["boxes"]:
				if gb.get("glass", false):
					# Fenster (T57): Scheibe hell und durchsichtig im Rahmen
					draw_rect(Rect2(cx - iw * 0.32, h * 0.26, iw * 0.64, h * 0.44), Color(0.62, 0.82, 0.92, 0.55) if not locked else Color(0.5, 0.52, 0.55, 0.6))
					draw_rect(Rect2(cx - iw * 0.32, h * 0.26, iw * 0.64, h * 0.44), dark, false, 1.5)
		else:
			var iw := minf(w * 0.85, h * 2.0)
			var r := Rect2(cx - iw * 0.5, h * 0.46, iw, h * 0.34)
			draw_rect(r, col)
			draw_rect(r, dark, false, 2.0)
		if locked:
			# Schloss: Buegel + Koerper
			var lx := w * 0.5
			var ly := h * 0.52
			var u := minf(w, h) * 0.2
			draw_arc(Vector2(lx, ly - u * 0.4), u * 0.8, PI, TAU, 12, Color(0.92, 0.92, 0.9), 2.5)
			draw_rect(Rect2(lx - u, ly - u * 0.4, u * 2.0, u * 1.5), Color(0.92, 0.92, 0.9))
			draw_rect(Rect2(lx - u * 0.18, ly + u * 0.1, u * 0.36, u * 0.5), Color(0.15, 0.15, 0.18))
