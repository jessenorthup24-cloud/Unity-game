class_name Hud
extends CanvasLayer
## Touch HUD: steering buttons (or tilt), gas/brake/drift pedals, horn, camera, lights, time, menu,
## rotating minimap, speedometer, island map with fast travel, toasts and the discovery banner.
## Layout numbers are in a 1920x1080 reference (x from the anchor, y up), like the Unity version.

const MINI_SPAN := 380.0   # world meters within pin range
const DISC_SPAN := 268.0   # world meters across the visible minimap disc
const DARK := Color(0.05, 0.07, 0.1, 0.42)

var game: Game
var car: Car
var safe: Control
var ctl_root: Control
var controls: Array[HudButton] = []
var fingers := {}          # touch index -> HudButton or null (orbit drag)
var steer_l: HudButton
var steer_r: HudButton
var gas: HudButton
var brake: HudButton
var drift: HudButton
var reset_btn: HudButton
var repair_btn: HudButton
var speed_lbl: Label
var unit_lbl: Label
var gear_lbl: Label
var tc_lbl: Label          # dash lamp: flashes "TC" while traction control works, "TC OFF" when off
var clock_lbl: Label
var found_lbl: Label
var area_lbl: Label
var rpm_bar: ColorRect
var mini_mat: ShaderMaterial
var mini_root: Control
var north_lbl: Label
var mini_pins: Array[Label] = []
var toast_panel: PanelContainer
var toast_lbl: Label
var disc_panel: Control
var disc_title: Label
var disc_body: Label
var disc_count: Label
var menu_root: Control
var map_root: Control
var big_map: TextureRect
var big_arrow: TextureRect
var big_pins: Array = []   # [place, icon, label]
var menu_rows := {}
var menu_open := false
var map_open := false
var garage_open := false
var garage_root: Control
var garage_cards := {}     # id -> HudButton
var garage_page := 0
var garage_pages: Array[Control] = []
var garage_page_label: Label
const GARAGE_PER_PAGE := 10
var garage_btn: HudButton
var garage_coins: Label
var garage_prices := {}    # id -> Label
var _buy_id := ""
var _buy_time := 0.0
var coin_lbl: Label
var coin_dot: Panel
var reward_lbl: Label
var trick_lbl: Label
var _coin_pulse := 0.0
var _reward_time := 0.0
var _trick_time := 0.0
var _toast_time := 0.0
var _disc_time := 0.0
var _throttle := 0.0
var _steer_tilt := 0.0
var _area_timer := 0.0
var _font_bold: FontVariation
var _map_tex: Texture2D


class HudButton:
	extends Control
	var base_col := Color.WHITE
	var circle := true
	var icon: Texture2D
	var text := ""
	var font: Font
	var font_size := 28
	var pad := 0.15
	var overlay := false
	var no_tint := false
	var held := false
	var pulse := 0.0
	var tap: Callable
	var icon_col := Color(1, 1, 1, 0.92):
		set(v):
			icon_col = v
			queue_redraw()
	var _sb := StyleBoxFlat.new()
	var _drawn := -1.0
	var _text_drawn := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * 0.5
		resized.connect(func() -> void: pivot_offset = size * 0.5)

	func contains(p: Vector2) -> bool:
		if not is_visible_in_tree():
			return false
		var r := get_global_rect()
		return r.grow_individual(r.size.x * pad, r.size.y * pad, r.size.x * pad, r.size.y * pad).has_point(p)

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		pulse = move_toward(pulse, 0.0, dt * 4.0)
		scale = Vector2.ONE * (0.94 if held else 1.0)
		var k := 1.0 if held else pulse
		if k != _drawn or text != _text_drawn:
			_drawn = k
			_text_drawn = text
			queue_redraw()

	func _draw() -> void:
		var k := 1.0 if held else pulse
		var c := base_col
		if not no_tint:
			c = base_col.lerp(Color(base_col.r + 0.25, base_col.g + 0.25, base_col.b + 0.25, minf(1.0, base_col.a + 0.35)), k)
		if c.a > 0.0:
			_sb.bg_color = c
			_sb.set_corner_radius_all(int(minf(size.x, size.y) * (0.5 if circle else 0.18)))
			_sb.anti_aliasing = true
			draw_style_box(_sb, Rect2(Vector2.ZERO, size))
		var has_label := text != ""
		if icon != null:
			var s := minf(size.x, size.y) * (0.42 if has_label else 0.58)
			var ctr := size * 0.5 - Vector2(0, size.y * 0.12 if has_label else 0.0)
			draw_texture_rect(icon, Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s)), false, icon_col)
		if has_label and font != null:
			var y := size.y * 0.5 + (size.y * 0.25 if icon != null else 0.0) + font_size * 0.35
			draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(1, 1, 1, 0.95))


# ------------------------------------------------------------------------------ helpers
static func place(c: Control, ax: float, ay: float, px: float, py: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = 1.0 - ay
	c.anchor_bottom = 1.0 - ay
	c.offset_left = px - w * 0.5
	c.offset_right = px + w * 0.5
	c.offset_top = -py - h * 0.5
	c.offset_bottom = -py + h * 0.5


static func stretch(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


func icon(n: String) -> Texture2D:
	return load("res://world/icons/" + n + ".res")


func label(parent: Control, text: String, size: int, align: HorizontalAlignment, col: Color, bold := false, shadow := true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = col
	if bold:
		ls.font = _font_bold
	if shadow:
		ls.shadow_color = Color(0, 0, 0, 0.45)
		ls.shadow_size = 3
		ls.shadow_offset = Vector2(1.5, 2)
	l.label_settings = ls
	parent.add_child(l)
	return l


func panel(parent: Control, col: Color, radius: int) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func button(parent: Control, circle: bool, col: Color, ax: float, ay: float, px: float, py: float, w: float, h: float, ic: String, text: String, tap: Callable, overlay := false) -> HudButton:
	var b := HudButton.new()
	b.circle = circle
	b.base_col = col
	b.icon = icon(ic) if ic != "" else null
	b.text = text
	b.font = _font_bold
	b.font_size = int(clampf(h * 0.2, 22.0, 34.0))
	b.tap = tap
	b.overlay = overlay
	parent.add_child(b)
	place(b, ax, ay, px, py, w, h)
	controls.append(b)
	return b


# ------------------------------------------------------------------------------ building
func setup(g: Game) -> void:
	game = g
	car = g.car
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font_bold = FontVariation.new()
	_font_bold.base_font = ThemeDB.fallback_font
	_font_bold.variation_embolden = 0.9
	_map_tex = load("res://world/map.res")
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	stretch(root)
	safe = Control.new()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(safe)
	stretch(safe)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	ctl_root = Control.new()
	ctl_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(ctl_root)
	stretch(ctl_root)
	_build_controls()
	_build_toasts()
	_build_menu(root)
	_build_map(root)
	_build_garage(root)
	car.impact.connect(func(i: float) -> void:
		game.rig.shake(clampf(i / 10.0, 0.0, 1.0))
		Settings.buzz(int(clampf(i * 6.0, 20.0, 70.0)), clampf(i / 10.0, 0.25, 1.0)))
	car.landed.connect(func(a: float) -> void:
		if a > 0.6:
			game.rig.shake(clampf(a * 0.4, 0.0, 1.0))
			Settings.buzz(40, 0.6))


func _apply_safe_area() -> void:
	var win := Vector2(DisplayServer.window_get_size())
	var vis := get_viewport().get_visible_rect().size
	if win.x <= 0 or win.y <= 0:
		return
	var sa := Rect2(DisplayServer.get_display_safe_area())
	var k := vis / win
	if sa.size.x <= 0 or OS.get_name() != "Android":
		sa = Rect2(Vector2.ZERO, win)
	safe.offset_left = sa.position.x * k.x
	safe.offset_top = sa.position.y * k.y
	safe.offset_right = -(win.x - sa.end.x) * k.x
	safe.offset_bottom = -(win.y - sa.end.y) * k.y


func _build_controls() -> void:
	var r := ctl_root
	# steering (bottom-left)
	steer_l = button(r, true, DARK, 0, 0, 170, 190, 250, 250, "left", "", Callable())
	steer_r = button(r, true, DARK, 0, 0, 440, 190, 250, 250, "right", "", Callable())
	steer_l.pad = 0.3
	steer_r.pad = 0.3
	# pedals (bottom-right)
	gas = button(r, false, Color(0.18, 0.62, 0.32, 0.55), 1, 0, -150, 230, 210, 340, "arrow", "GAS", Callable())
	brake = button(r, false, Color(0.72, 0.2, 0.18, 0.5), 1, 0, -390, 170, 210, 220, "", "BRAKE", Callable())
	drift = button(r, true, Color(0.95, 0.62, 0.15, 0.5), 1, 0, -390, 400, 170, 170, "", "DRIFT", Callable())
	gas.pad = 0.2
	brake.pad = 0.2
	drift.pad = 0.1
	# top-right buttons
	var bx := -70.0
	var by := -70.0
	var bs := 104.0
	var gap := 120.0
	button(r, true, DARK, 1, 1, bx, by, bs, bs, "menu", "", open_menu)
	button(r, true, DARK, 1, 1, bx - gap, by, bs, bs, "time", "", func() -> void:
		game.sky.skip_ahead(3.0)
		show_toast(game.sky.clock_text(), 1.6))
	button(r, true, DARK, 1, 1, bx - gap * 2, by, bs, bs, "lights", "", func() -> void:
		car.light_mode = (car.light_mode + 1) % 3
		show_toast("Headlights: " + ["Auto", "On", "Off"][car.light_mode], 1.4))
	garage_btn = button(r, true, DARK, 1, 1, bx - gap * 4, by, bs, bs, "", "", open_garage)
	garage_btn.icon = _car_icon()
	button(r, true, DARK, 1, 1, bx - gap * 3, by, bs, bs, "camera", "", func() -> void:
		game.rig.next_mode()
		show_toast("Camera: " + CameraRig.MODE_NAMES[game.rig.mode] + (". Drag to place it, it stays put" if game.rig.mode == CameraRig.FREE else ""), 1.8 if game.rig.mode == CameraRig.FREE else 1.2))
	button(r, true, DARK, 1, 0, -150, 480, 110, 110, "horn", "", func() -> void:
		game.audio.horn()
		game.ambient.startle(car.global_position, 70.0))
	clock_lbl = label(r, "", 28, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.9))
	place(clock_lbl, 1, 1, -240, -150, 420, 40)
	found_lbl = label(r, "", 26, HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.86, 0.55, 0.95))
	place(found_lbl, 1, 1, -240, -188, 420, 40)
	# coins (top-right, under the places count)
	coin_lbl = label(r, "0", 40, HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.84, 0.3), true)
	place(coin_lbl, 1, 1, -100, -236, 300, 52)
	coin_dot = panel(r, Color(1.0, 0.76, 0.16), 17)
	(coin_dot.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(0.55, 0.33, 0.05)
	(coin_dot.get_theme_stylebox("panel") as StyleBoxFlat).set_border_width_all(4)
	place(coin_dot, 1, 1, -32, -236, 34, 34)
	# trick rewards (upper middle)
	reward_lbl = label(r, "", 54, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.84, 0.3), true)
	reward_lbl.label_settings.outline_size = 10
	reward_lbl.label_settings.outline_color = Color(0.1, 0.06, 0.02, 0.9)
	place(reward_lbl, 0.5, 0.5, 0, 300, 900, 80)
	reward_lbl.modulate.a = 0.0
	trick_lbl = label(r, "", 34, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.95), true)
	trick_lbl.label_settings.outline_size = 8
	trick_lbl.label_settings.outline_color = Color(0, 0, 0, 0.8)
	place(trick_lbl, 0.5, 0.5, 0, 235, 700, 50)
	trick_lbl.modulate.a = 0.0
	# minimap (top-left)
	mini_root = Control.new()
	mini_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(mini_root)
	place(mini_root, 0, 1, 175, -175, 300, 300)
	var bg := panel(mini_root, Color(0.05, 0.07, 0.1, 0.55), 150)
	stretch(bg)
	var map := ColorRect.new()
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_mat = ShaderMaterial.new()
	mini_mat.shader = load("res://shaders/minimap.gdshader")
	mini_mat.set_shader_parameter("map", _map_tex)
	map.material = mini_mat
	mini_root.add_child(map)
	place(map, 0.5, 0.5, 0, 0, 282, 282)
	for i in 10:
		var pin := label(mini_root, "?", 20, HORIZONTAL_ALIGNMENT_CENTER, Color(0.1, 0.1, 0.1), true, false)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.85, 0.3)
		sb.set_corner_radius_all(13)
		pin.add_theme_stylebox_override("normal", sb)
		pin.size = Vector2(26, 26)
		pin.visible = false
		mini_pins.append(pin)
	var ring := TextureRect.new()
	ring.texture = icon("ring")
	ring.modulate = Color(1, 1, 1, 0.65)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_root.add_child(ring)
	stretch(ring)
	var arrow := TextureRect.new()
	arrow.texture = icon("arrow")
	arrow.modulate = Color(1.0, 0.45, 0.2)
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_root.add_child(arrow)
	place(arrow, 0.5, 0.5, 0, 0, 34, 34)
	north_lbl = label(mini_root, "N", 30, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	north_lbl.size = Vector2(40, 40)
	button(r, true, DARK, 0, 1, 345, -300, 84, 84, "map", "", open_map)
	area_lbl = label(r, "", 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.92))
	place(area_lbl, 0, 1, 255, -355, 480, 40)
	# speedometer (bottom-center)
	var sp := panel(r, Color(0.05, 0.07, 0.1, 0.45), 28)
	place(sp, 0.5, 0, 0, 95, 300, 150)
	speed_lbl = label(sp, "0", 84, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	place(speed_lbl, 0.5, 0.5, -20, 12, 220, 100)
	unit_lbl = label(sp, "MPH", 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.7))
	place(unit_lbl, 0.5, 0.5, 110, 0, 80, 30)
	gear_lbl = label(sp, "1", 30, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.8, 0.4), true)
	place(gear_lbl, 0.5, 0.5, 110, 36, 80, 36)
	tc_lbl = label(sp, "TC", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.2), true)
	place(tc_lbl, 0.5, 0.5, -112, 36, 64, 50)
	tc_lbl.visible = false
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.12)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(track)
	place(track, 0.5, 0.5, 0, -52, 240, 12)
	rpm_bar = ColorRect.new()
	rpm_bar.color = Color(1.0, 0.6, 0.25, 0.9)
	rpm_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(rpm_bar)
	rpm_bar.size = Vector2(0, 12)
	# reset (shows when stuck)
	reset_btn = button(r, false, Color(0.95, 0.5, 0.15, 0.85), 0.5, 0.5, 0, -60, 330, 110, "reset", "FLIP BACK", func() -> void: game.flip_upright())
	reset_btn.visible = false
	# repair (shows when the vehicle can't really drive any more)
	repair_btn = button(r, false, Color(0.25, 0.62, 0.95, 0.85), 0.5, 0.5, 0, 70, 330, 110, "reset", "REPAIR", func() -> void: game.repair_vehicle())
	repair_btn.visible = false


func _build_toasts() -> void:
	toast_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.1, 0.6)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	toast_panel.add_theme_stylebox_override("panel", sb)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(toast_panel)
	place(toast_panel, 0.5, 1, 0, -70, 760, 70)
	toast_lbl = label(toast_panel, "", 30, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	toast_panel.modulate.a = 0.0
	disc_panel = panel(safe, Color(0.08, 0.1, 0.14, 0.82), 30)
	place(disc_panel, 0.5, 1, 0, -235, 880, 220)
	disc_panel.modulate.a = 0.0
	var dk := label(disc_panel, "NEW PLACE DISCOVERED", 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.78, 0.4), true)
	place(dk, 0.5, 1, 0, -32, 860, 40)
	disc_title = label(disc_panel, "", 60, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	place(disc_title, 0.5, 1, 0, -90, 860, 74)
	disc_body = label(disc_panel, "", 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	place(disc_body, 0.5, 1, 0, -148, 840, 40)
	disc_count = label(disc_panel, "", 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.86, 0.55))
	place(disc_count, 0.5, 1, 0, -190, 840, 34)


func _menu_row(parent: Control, y: float, key: String, tap: Callable) -> void:
	var b := button(parent, false, Color(1, 1, 1, 0.12), 0.5, 1, 0, y, 620, 78, "", key, tap, true)
	b.font_size = 30
	menu_rows[key] = b


func _build_menu(root: Control) -> void:
	menu_root = ColorRect.new()
	(menu_root as ColorRect).color = Color(0.03, 0.05, 0.08, 0.82)
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu_root)
	stretch(menu_root)
	var p := Control.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(p)
	place(p, 0.5, 0.5, 0, 0, 1400, 1000)
	var title := label(p, "BACKROADS", 70, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.85, 0.6), true)
	place(title, 0.5, 1, 0, -40, 1200, 90)
	var left := Control.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(left)
	place(left, 0.5, 1, -340, -500, 640, 1000)
	var right := Control.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(right)
	place(right, 0.5, 1, 340, -500, 640, 1000)
	var y := -140.0
	var step := 92.0
	_menu_row(left, y, "Resume driving", close_overlays)
	y -= step
	_menu_row(left, y, "Back on the road", func() -> void:
		close_overlays()
		game.respawn_on_road())
	y -= step
	_menu_row(left, y, "Repair vehicle", func() -> void:
		close_overlays()
		game.repair_vehicle())
	y -= step
	_menu_row(left, y, "Island map & fast travel", func() -> void:
		close_overlays()
		open_map())
	y -= step
	_menu_row(left, y, "garage", func() -> void:
		close_overlays()
		open_garage())
	y -= step
	_menu_row(left, y, "Skip to sunset", func() -> void: game.sky.set_time(18.1))
	y -= step
	_menu_row(left, y, "Skip to night", func() -> void: game.sky.set_time(22.5))
	y -= step
	_menu_row(left, y, "Skip to morning", func() -> void: game.sky.set_time(7.2))
	y = -130.0
	for key in ["toon", "weather", "tc", "tilt", "metric", "hq", "dayspeed", "sound", "haptics", "safe"]:
		var k: String = key
		_menu_row(right, y, k, func() -> void: _toggle(k))
		y -= 78.0
	var hint := label(p, "Find every place on the island. Hold DRIFT to slide; turn traction control off for powerslides.", 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(hint, 0.5, 0, 0, 90, 1300, 70)
	var ver := label(p, "", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.4))
	ver.name = "Version"
	place(ver, 0.5, 0, 0, 40, 600, 40)
	menu_root.visible = false
	_refresh_menu()


func _toggle(key: String) -> void:
	match key:
		"dayspeed":
			Settings.set_v(key, (int(Settings.get_v(key)) + 1) % 3)
		_:
			Settings.set_v(key, not Settings.get_v(key))
	if key == "hq" or key == "safe":
		game.apply_quality()
	if key == "tc":
		car.traction_control = Settings.get_v("tc")
	if key == "toon":
		Toon.apply()
	if key == "haptics" and Settings.get_v("haptics"):
		Settings.buzz(50, 0.8)
	_refresh_menu()


func _refresh_menu() -> void:
	var t := {
		"toon": "Cel shading: " + ("On" if Settings.get_v("toon") else "Off"),
		"weather": "Weather: " + ("Changing" if Settings.get_v("weather") else "Always clear"),
		"tc": "Traction control: " + ("On" if Settings.get_v("tc") else "Off"),
		"tilt": "Steering: " + ("Tilt phone" if Settings.get_v("tilt") else "Buttons"),
		"metric": "Units: " + ("km/h" if Settings.get_v("metric") else "mph"),
		"hq": "Graphics: " + ("High" if Settings.get_v("hq") else "Battery saver"),
		"dayspeed": "Day cycle: " + ["Frozen", "Relaxed (18 min)", "Fast (6 min)"][int(Settings.get_v("dayspeed"))],
		"sound": "Sound: " + ("On" if Settings.get_v("sound") else "Off"),
		"haptics": "Vibration: " + ("On" if Settings.get_v("haptics") else "Off"),
		"safe": "Safe mode: " + ("On" if Settings.get_v("safe") else "Off"),
	}
	t["garage"] = "Garage: " + str(car.spec.get("name", "Wagon"))
	for k in t:
		menu_rows[k].text = t[k]
	var tilt: bool = Settings.get_v("tilt")
	steer_l.visible = not tilt
	steer_r.visible = not tilt
	var ver := menu_root.find_child("Version", true, false) as Label
	var up := get_node_or_null("/root/Updater")
	if ver != null and up != null:
		ver.text = "Backroads " + up.version_text()


func _build_map(root: Control) -> void:
	map_root = ColorRect.new()
	(map_root as ColorRect).color = Color(0.03, 0.05, 0.08, 0.9)
	map_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map_root)
	stretch(map_root)
	big_map = TextureRect.new()
	big_map.texture = _map_tex
	big_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_root.add_child(big_map)
	place(big_map, 0.5, 0.5, -120, 0, 980, 980)
	for pl in WorldData.places:
		var uv := WorldData.to_uv(Vector3(pl.x, 0, pl.z))
		var b := HudButton.new()
		b.circle = true
		b.base_col = Color(0, 0, 0, 0)
		b.icon = icon("pin")
		b.no_tint = true
		b.overlay = true
		b.pad = 0.4
		var place_d: Dictionary = pl
		b.tap = func() -> void: _travel_tap(place_d)
		big_map.add_child(b)
		b.anchor_left = uv.x
		b.anchor_right = uv.x
		b.anchor_top = uv.y
		b.anchor_bottom = uv.y
		b.offset_left = -22
		b.offset_right = 22
		b.offset_top = -40
		b.offset_bottom = 4
		controls.append(b)
		var l := label(b, pl.name, 22, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		l.position = Vector2(-128, 40)
		l.size = Vector2(300, 30)
		big_pins.append([pl, b, l])
	big_arrow = TextureRect.new()
	big_arrow.texture = icon("arrow")
	big_arrow.modulate = Color(1.0, 0.45, 0.2)
	big_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big_arrow.size = Vector2(40, 40)
	big_arrow.pivot_offset = Vector2(20, 20)
	big_map.add_child(big_arrow)
	var side := label(map_root, "ISLAND MAP\n\nWhite pins: places you have found. Tap one to drive there instantly.\n\nGray pins: still undiscovered. Go find them!", 30, HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	side.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	side.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(side, 0.5, 0.5, 640, 120, 380, 600)
	button(map_root, true, Color(1, 1, 1, 0.15), 1, 1, -90, -90, 110, 110, "close", "", close_overlays, true)
	map_root.visible = false


func _build_garage(root: Control) -> void:
	garage_root = ColorRect.new()
	(garage_root as ColorRect).color = Color(0.03, 0.05, 0.08, 0.9)
	garage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(garage_root)
	stretch(garage_root)
	var title := label(garage_root, "GARAGE", 60, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.85, 0.6), true)
	place(title, 0.5, 1, 0, -70, 1000, 80)
	var sub := label(garage_root, "Tap a vehicle you own to drive it. Tap a locked one twice to buy it with coins.", 26, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.65))
	place(sub, 0.5, 1, 0, -125, 1400, 40)
	garage_coins = label(garage_root, "", 34, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.84, 0.3), true)
	place(garage_coins, 0, 1, 260, -70, 420, 60)
	var list := VehicleCatalog.available()
	var cols := 5
	var cw := 330.0
	var ch := 250.0
	# pages of ten, flipped with the arrows at the sides
	garage_pages.clear()
	for pg in ceili(list.size() / float(GARAGE_PER_PAGE)):
		var page := Control.new()
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		garage_root.add_child(page)
		stretch(page)
		garage_pages.append(page)
	for i in list.size():
		var spec: Dictionary = list[i]
		var page: Control = garage_pages[i / GARAGE_PER_PAGE]
		var k := i % GARAGE_PER_PAGE
		var col := k % cols
		var row := k / cols
		var on_page := mini(GARAGE_PER_PAGE, list.size() - (i / GARAGE_PER_PAGE) * GARAGE_PER_PAGE)
		var n_in_row := mini(cols, on_page - row * cols)
		var x := (col - (n_in_row - 1) * 0.5) * (cw + 22.0)
		var yy := -290.0 - row * (ch + 22.0)
		var b := button(page, false, Color(1, 1, 1, 0.09), 0.5, 1, x, yy, cw, ch, "", "", func() -> void: _pick_vehicle(spec), true)
		b.pad = 0.0
		var tex := TextureRect.new()
		var ip := "res://vehicles/icons/%s.png" % spec.id
		if ResourceLoader.exists(ip):
			tex.texture = load(ip)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tex)
		tex.position = Vector2(10, 4)
		tex.size = Vector2(cw - 20, ch - 62)
		var nm := label(b, spec.name, 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
		nm.position = Vector2(0, ch - 58)
		nm.size = Vector2(cw, 40)
		var pr := label(b, "", 24, HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.84, 0.3), true)
		pr.position = Vector2(10, 6)
		pr.size = Vector2(cw - 24, 34)
		garage_prices[spec.id] = pr
		garage_cards[spec.id] = b
	if garage_pages.size() > 1:
		button(garage_root, true, Color(1, 1, 1, 0.15), 0.0, 0.5, 90, 30, 130, 130, "left", "", func() -> void: _garage_flip(-1), true)
		button(garage_root, true, Color(1, 1, 1, 0.15), 1.0, 0.5, -90, 30, 130, 130, "right", "", func() -> void: _garage_flip(1), true)
		garage_page_label = label(garage_root, "", 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.75), true)
		place(garage_page_label, 0.5, 0, 0, 70, 600, 44)
	button(garage_root, true, Color(1, 1, 1, 0.15), 1, 1, -90, -90, 110, 110, "close", "", close_overlays, true)
	garage_root.visible = false
	_garage_show(0)


func _garage_show(pg: int) -> void:
	garage_page = posmod(pg, maxi(1, garage_pages.size()))
	for i in garage_pages.size():
		garage_pages[i].visible = i == garage_page
	if garage_page_label != null:
		garage_page_label.text = "Page %d of %d" % [garage_page + 1, garage_pages.size()]


func _garage_flip(d: int) -> void:
	_garage_show(garage_page + d)


func open_garage() -> void:
	if menu_open or map_open:
		close_overlays()
	garage_open = true
	garage_root.visible = true
	get_tree().paused = true
	_release_all()
	# open on the page with the vehicle you are driving
	var list := VehicleCatalog.available()
	for i in list.size():
		if list[i].id == car.spec.get("id", ""):
			_garage_show(i / GARAGE_PER_PAGE)
	_buy_id = ""
	_refresh_garage()


func _refresh_garage() -> void:
	garage_coins.text = "Coins: %d" % Wallet.coins()
	for id in garage_cards:
		var sel: bool = id == car.spec.get("id", "")
		var own := Wallet.owns(id)
		var lbl: Label = garage_prices[id]
		if sel:
			lbl.text = "DRIVING"
		elif own:
			lbl.text = "OWNED"
		elif id == _buy_id:
			lbl.text = "TAP TO BUY"
		else:
			lbl.text = "%d coins" % VehicleCatalog.price(id)
		lbl.label_settings.font_color = Color(0.6, 1.0, 0.6) if own else (Color(1.0, 0.84, 0.3) if Wallet.coins() >= VehicleCatalog.price(id) else Color(1.0, 0.55, 0.45))
		var b: HudButton = garage_cards[id]
		b.base_col = Color(1.0, 0.62, 0.2, 0.42) if sel else (Color(1, 1, 1, 0.09) if own else Color(0, 0, 0, 0.35))
		b.modulate = Color.WHITE if own else Color(1, 1, 1, 0.72)
		b.queue_redraw()


func _pick_vehicle(spec: Dictionary) -> void:
	if not Wallet.owns(spec.id):
		var price := VehicleCatalog.price(spec.id)
		var have := Wallet.coins()
		if have < price:
			_buy_id = ""
			show_toast("%s costs %d coins. You need %d more." % [spec.name, price, price - have], 3.0)
			_refresh_garage()
			return
		var now := Time.get_ticks_msec() / 1000.0
		if _buy_id != spec.id or now - _buy_time > 5.0:
			_buy_id = spec.id
			_buy_time = now
			show_toast("Buy the %s for %d coins? Tap it again." % [spec.name, price], 4.0)
			_refresh_garage()
			return
		_buy_id = ""
		if not Wallet.buy(spec.id):
			_refresh_garage()
			return
		set_coins(Wallet.coins(), false)
		show_reward("NEW RIDE!", true)
	close_overlays()
	if spec.id != car.spec.get("id", ""):
		game.swap_vehicle(spec)
	show_toast("%s. %s" % [spec.name, spec.blurb], 3.0)


func set_coins(n: int, pulse: bool) -> void:
	if coin_lbl == null:
		return
	coin_lbl.text = str(n)
	if pulse:
		_coin_pulse = 1.0


func show_reward(text: String, good: bool) -> void:
	reward_lbl.text = text
	reward_lbl.label_settings.font_color = Color(1.0, 0.84, 0.3) if good else Color(1.0, 0.42, 0.35)
	reward_lbl.modulate.a = 1.0
	reward_lbl.scale = Vector2(1.25, 1.25)
	_reward_time = 2.0
	_trick_time = 0.0
	trick_lbl.modulate.a = 0.0


## A trick that is still going (time in the air, a drift building up), shown while it lasts.
func show_trick(text: String) -> void:
	trick_lbl.text = text
	_trick_time = 0.25


## A simple car silhouette for the garage button (white on transparent, like the other icons).
func _car_icon() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_LA8)
	img.fill(Color(1, 1, 1, 0))
	for y in n:
		for x in n:
			var u := x / float(n)
			var v := y / float(n)
			var on := false
			# body
			if v > 0.48 and v < 0.7 and u > 0.08 and u < 0.92:
				on = true
			# cabin (trapezoid)
			if v > 0.3 and v <= 0.5:
				var t := (v - 0.3) / 0.2
				if u > lerpf(0.3, 0.2, t) and u < lerpf(0.68, 0.78, t):
					on = true
			# windows cut out
			if v > 0.34 and v < 0.47:
				var t2 := (v - 0.34) / 0.13
				if (u > lerpf(0.34, 0.27, t2) and u < 0.47) or (u > 0.51 and u < lerpf(0.65, 0.71, t2)):
					on = false
			# wheels
			for wx in [0.28, 0.72]:
				var d := Vector2(u - wx, v - 0.7).length()
				if d < 0.12:
					on = d < 0.065 or d > 0.085
				elif d < 0.14:
					on = false
			if on:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)


func _travel_tap(pl: Dictionary) -> void:
	if not game.is_found(pl.name):
		show_toast("Undiscovered. Drive there to unlock fast travel.", 2.0)
		return
	close_overlays()
	game.travel_to(pl)


func open_menu() -> void:
	menu_open = true
	menu_root.visible = true
	_refresh_menu()
	get_tree().paused = true
	_release_all()


func open_map() -> void:
	map_open = true
	map_root.visible = true
	get_tree().paused = true
	_release_all()
	for bp in big_pins:
		var f: bool = game.is_found(bp[0].name)
		bp[1].icon_col = Color(1.0, 0.82, 0.35) if f else Color(0.55, 0.58, 0.62, 0.8)
		bp[2].text = bp[0].name if f else "?"


func close_overlays() -> void:
	menu_open = false
	map_open = false
	garage_open = false
	menu_root.visible = false
	map_root.visible = false
	garage_root.visible = false
	get_tree().paused = false
	_release_all()


func _release_all() -> void:
	fingers.clear()
	for c in controls:
		c.held = false


# ------------------------------------------------------------------------------ public API
func show_toast(msg: String, secs: float) -> void:
	toast_lbl.text = msg
	_toast_time = secs


func show_discovery(pl: Dictionary, found: int, total: int) -> void:
	disc_title.text = pl.name
	disc_body.text = pl.blurb
	disc_count.text = "%d / %d places found%s" % [found, total, "  —  the whole island!" if found == total else ""]
	_disc_time = 5.0


func set_reset_hint(on: bool) -> void:
	reset_btn.visible = on


# ------------------------------------------------------------------------------ input
func _hit(p: Vector2) -> HudButton:
	var overlay := menu_open or map_open or garage_open
	for i in range(controls.size() - 1, -1, -1):
		var c := controls[i]
		if c.overlay != overlay:
			continue
		if c.contains(p):
			return c
	return null


func _press(id: int, p: Vector2) -> void:
	var c := _hit(p)
	fingers[id] = c
	if c != null:
		c.pulse = 1.0
		if c.tap.is_valid():
			c.tap.call()
			Settings.buzz(15, 0.35)


func _drag(id: int, p: Vector2, delta: Vector2) -> void:
	if not fingers.has(id):
		_press(id, p)
		return
	var c = fingers[id]
	if c == null:
		if not menu_open and not map_open and game.rig != null:
			game.rig.orbit(delta)
		return
	# allow sliding a thumb between paired controls
	if c == steer_l or c == steer_r:
		if steer_l.contains(p):
			fingers[id] = steer_l
		elif steer_r.contains(p):
			fingers[id] = steer_r
	elif c == gas or c == brake:
		if gas.contains(p):
			fingers[id] = gas
		elif brake.contains(p):
			fingers[id] = brake


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			fingers.erase(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position, event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if menu_open or map_open or garage_open:
					close_overlays()
				else:
					open_menu()
			KEY_M:
				if map_open:
					close_overlays()
				else:
					open_map()
			KEY_C:
				game.rig.next_mode()
				show_toast("Camera: " + CameraRig.MODE_NAMES[game.rig.mode] + (". Drag to place it, it stays put" if game.rig.mode == CameraRig.FREE else ""), 1.8 if game.rig.mode == CameraRig.FREE else 1.2)
			KEY_L:
				car.light_mode = (car.light_mode + 1) % 3
			KEY_H:
				game.audio.horn()
			KEY_G:
				if garage_open:
					close_overlays()
				else:
					open_garage()
			KEY_R:
				game.respawn_on_road()
			KEY_T:
				game.sky.skip_ahead(3.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if menu_open or map_open or garage_open:
			close_overlays()
		else:
			open_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all()


func _process(dt: float) -> void:
	if car == null:
		return
	for c in controls:
		c.held = false
	for k in fingers:
		if fingers[k] != null:
			fingers[k].held = true
	if not menu_open and not map_open:
		_drive_input(dt)
	else:
		car.throttle_in = 0.0
		car.brake_in = 0.0
		car.steer_in = 0.0
		car.handbrake_in = false
	_update_hud(dt)
	var d := car.damage
	repair_btn.visible = d != null and (d.engine <= 0.0 or d.wheel_off.has(true)) and not (menu_open or map_open or garage_open)


func _drive_input(dt: float) -> void:
	var kb_gas := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var kb_brake := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var kb_steer := (1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0)
	var want_gas := gas.held or kb_gas
	_throttle = move_toward(_throttle, 1.0 if want_gas else 0.0, dt * (4.0 if want_gas else 8.0))
	car.throttle_in = _throttle
	car.brake_in = 1.0 if brake.held or kb_brake else 0.0
	car.handbrake_in = drift.held or Input.is_key_pressed(KEY_SPACE)
	var steer := 0.0
	if Settings.get_v("tilt"):
		# gravity across the screen (landscape): tilting the right edge down steers right
		var a := Input.get_accelerometer()
		_steer_tilt = lerpf(_steer_tilt, -a.x / 9.81, clampf(dt * 10.0, 0.0, 1.0))
		steer = clampf(_steer_tilt * 2.3, -1.0, 1.0)
		if absf(steer) < 0.05:
			steer = 0.0
	else:
		steer = (1.0 if steer_r.held else 0.0) - (1.0 if steer_l.held else 0.0)
	if absf(kb_steer) > 0.0:
		steer = kb_steer
	car.steer_in = steer


func _update_hud(dt: float) -> void:
	var metric: bool = Settings.get_v("metric")
	var spd := car.speed_kmh() if metric else car.speed_kmh() * 0.621371
	speed_lbl.text = str(roundi(spd))
	unit_lbl.text = "KM/H" if metric else "MPH"
	gear_lbl.text = "R" if car.reversing else ("N" if absf(car.speed) < 0.5 and car.throttle_in < 0.05 else str(car.gear))
	rpm_bar.size = Vector2(240.0 * clampf((car.rpm - 800.0) / 6200.0, 0.0, 1.0), 12)
	if not car.traction_control:
		tc_lbl.text = "TC\nOFF"
		tc_lbl.label_settings.font_size = 17
		tc_lbl.visible = true
	else:
		tc_lbl.text = "TC"
		tc_lbl.label_settings.font_size = 22
		tc_lbl.visible = car.tc_active > 0.0 and fmod(Time.get_ticks_msec() / 1000.0, 0.24) < 0.14
	clock_lbl.text = game.sky.clock_text()
	found_lbl.text = "Places found  %d / %d" % [game.found_count(), WorldData.places.size()]
	_area_timer -= dt
	if _area_timer <= 0.0:
		_area_timer = 0.5
		area_lbl.text = WorldData.area_name(car.global_position)
	# minimap: heading-up
	var p := car.global_position
	var f := -car.global_basis.z
	var th := atan2(f.x, -f.z)
	var uv := WorldData.to_uv(p)
	mini_mat.set_shader_parameter("center", uv)
	mini_mat.set_shader_parameter("span", DISC_SPAN / (WorldData.half * 2.0))
	mini_mat.set_shader_parameter("angle", th)
	var ctr := Vector2(150, 150)
	var rr := 128.0
	north_lbl.position = ctr + Vector2(-sin(th), -cos(th)) * rr - north_lbl.size * 0.5
	var scale := 282.0 / DISC_SPAN
	var pi := 0
	for pl in WorldData.places:
		if pi >= mini_pins.size():
			break
		var d := Vector2(pl.x - p.x, pl.z - p.z)
		if d.length() > MINI_SPAN * 0.5:
			continue
		var rd := d.rotated(-th) * scale
		if rd.length() > rr:
			rd = rd.normalized() * rr
		var pin := mini_pins[pi]
		pin.visible = true
		pin.position = ctr + rd - pin.size * 0.5
		var found := game.is_found(pl.name)
		(pin.get_theme_stylebox("normal") as StyleBoxFlat).bg_color = Color(1.0, 0.85, 0.35) if found else Color(1, 1, 1, 0.9)
		pin.text = "" if found else "?"
		pi += 1
	for i in range(pi, mini_pins.size()):
		mini_pins[i].visible = false
	if map_open:
		big_arrow.position = WorldData.to_uv(p) * big_map.size - Vector2(20, 20)
		big_arrow.rotation = th
	# fades
	_toast_time -= dt
	toast_panel.modulate.a = move_toward(toast_panel.modulate.a, 1.0 if _toast_time > 0.0 else 0.0, dt * 4.0)
	_disc_time -= dt
	disc_panel.modulate.a = move_toward(disc_panel.modulate.a, 1.0 if _disc_time > 0.0 else 0.0, dt * 3.0)
	_coin_pulse = move_toward(_coin_pulse, 0.0, dt * 4.0)
	coin_dot.scale = Vector2.ONE * (1.0 + _coin_pulse * 0.35)
	coin_dot.pivot_offset = coin_dot.size * 0.5
	_reward_time -= dt
	reward_lbl.pivot_offset = reward_lbl.size * 0.5
	reward_lbl.scale = reward_lbl.scale.move_toward(Vector2.ONE, dt * 2.0)
	reward_lbl.modulate.a = move_toward(reward_lbl.modulate.a, 1.0 if _reward_time > 0.0 else 0.0, dt * 2.5)
	_trick_time -= dt
	trick_lbl.modulate.a = move_toward(trick_lbl.modulate.a, 1.0 if _trick_time > 0.0 else 0.0, dt * 5.0)
