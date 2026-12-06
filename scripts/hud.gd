class_name Hud
extends CanvasLayer
## Touch HUD: steering buttons (or tilt), gas/brake/drift pedals, horn, camera, lights, time, menu,
## rotating minimap, speedometer, coin counter, island map with fast travel, garage, toasts and
## the discovery banner. Layout numbers are in a 1920x1080 reference (x from the anchor, y up).
## Look: dark glass panels with a thin light edge, soft drop shadow and a sheen on the top half;
## each pedal has its own accent color on the edge and label, and lights up while held.

const MINI_SPAN := 380.0   # world meters within pin range
const DISC_SPAN := 268.0   # world meters across the visible minimap disc
const DARK := Color(0.06, 0.08, 0.12, 0.5)
const GLASS := Color(0.06, 0.08, 0.12, 0.62)
const EDGE := Color(1, 1, 1, 0.16)
const GOLD := Color(1.0, 0.8, 0.3)
const ORANGE := Color(1.0, 0.6, 0.22)
const C_GAS := Color(0.32, 0.88, 0.5)
const C_BRAKE := Color(1.0, 0.38, 0.33)
const C_DRIFT := Color(1.0, 0.72, 0.24)
const C_TC := Color(0.38, 0.76, 1.0)
const SENS := [1.5, 2.3, 3.1, 4.0]            # tilt sensitivity: Low, Medium, High, Max
const SENS_NAMES := ["Low", "Medium", "High", "Max"]
const HORIZON := [0.0, 0.5, 1.0]             # how much the camera rolls with the phone
const HORIZON_NAMES := ["Off", "Half", "Full"]
## Settings tiles in the pause menu: key, title. Booleans get a switch, the rest a value pill.
const MENU_SETTINGS := [
	["toon", "Cel shading"], ["weather", "Changing weather"],
	["tc", "Traction control"], ["tilt", "Tilt steering"],
	["tilt_sens", "Tilt sensitivity"], ["horizon", "Horizon tilt"],
	["hq", "High graphics"], ["metric", "Units"],
	["dayspeed", "Day cycle"], ["sound", "Sound"],
	["haptics", "Vibration"], ["safe", "Safe mode"],
	["wheel", "Steering wheel"],
]
const BOOL_KEYS := ["toon", "weather", "tc", "tilt", "hq", "sound", "haptics", "safe", "wheel"]
const ART := "res://ui/icons/%s.png"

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
var menu_tiles := {}       # key -> [tile button, value label, switch]
var menu_open := false
var map_open := false
var garage_open := false
var jobs_open := false
var jobs_root: Control
var job_rows: Array[HudButton] = []
var job_cancel: HudButton
var job_lbl: Label
var job_panel: Panel
var job_pin: Label
var spray_btn: HudButton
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
var coin_icon: CoinIcon
var coin_plus: Label
var tc_btn: HudButton
var swap_btn: HudButton
var swap_root: Control
var swap_tiles: Array[HudButton] = []
var swap_open := false
var _swap_idle := 0.0
var _swap_cache := {}       # path -> loaded vehicle scene (kept so the switch never waits on disk)
const SWAP_MAX := 6
var rpm_bar: RpmBar
var wheel_ctl: WheelCtl
var drive_btn: HudButton
var diff_btn: HudButton
var park_btn: HudButton
var nos_btn: HudButton
var cruise_btn: HudButton
var winch_btn: HudButton
var hitch_btn: HudButton
var fill_btn: HudButton
var lights_btn: HudButton
var fuel_icon: TextureRect
var fuel_bar: ColorRect
var fuel_lbl: Label
var cruise_on := false
var cruise_speed := 0.0
var _cruise_i := 0.0
var _coin_target := 0
var _coin_shown := 0.0
var _plus_amt := 0
var _plus_time := 0.0
var _font_title: FontVariation
var _font_caps: FontVariation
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
	var base_col := Color.WHITE          # glass fill
	var accent := Color(0, 0, 0, 0)      # edge and label color; clear = neutral light edge
	var text_col := Color(1, 1, 1, 0.95)
	var circle := true
	var icon: Texture2D
	var text := ""
	var sub := ""                        # small second line (ON / OFF)
	var font: Font
	var font_size := 28
	var pad := 0.15
	var overlay := false
	var no_tint := false
	var flat := false                    # no shadow or sheen
	var held := false
	var pulse := 0.0
	var tap: Callable
	var art: Texture2D                   # a whole drawn button (ui/icons): replaces the glass look
	var art_on: Texture2D                # the lit version, shown while on or held
	var on := false
	var meter := -1.0                    # 0..1 draws a gauge strip under the art (NOS bottle)
	var _state_drawn := ""
	var icon_col := Color(1, 1, 1, 0.92):
		set(v):
			icon_col = v
			queue_redraw()
	var _sb := StyleBoxFlat.new()
	var _sheen := StyleBoxFlat.new()
	var _drawn := -1.0
	var _text_drawn := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * 0.5
		resized.connect(func() -> void: pivot_offset = size * 0.5)
		_sb.anti_aliasing = true
		_sheen.anti_aliasing = true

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
		var st := "%s%s%d" % [text, sub, int(on) + int(meter * 40.0) * 2]
		if k != _drawn or st != _state_drawn:
			_drawn = k
			_state_drawn = st
			queue_redraw()

	func _draw() -> void:
		if art != null:
			_draw_art()
			return
		var k := 0.0 if no_tint else (1.0 if held else pulse)
		var has_acc := accent.a > 0.0
		var acc := accent if has_acc else Color(1, 1, 1)
		var r := minf(size.x, size.y) * (0.5 if circle else 0.2)
		if base_col.a > 0.0:
			_sb.bg_color = base_col.lerp(Color(acc.r, acc.g, acc.b, maxf(base_col.a, 0.62)), k * 0.6)
			_sb.set_corner_radius_all(int(r))
			var edge := Color(acc.r, acc.g, acc.b, 0.85) if has_acc else Hud.EDGE
			_sb.border_color = edge.lerp(Color(acc.r, acc.g, acc.b, 1.0), k)
			_sb.set_border_width_all(3 if minf(size.x, size.y) > 90.0 else 2)
			_sb.shadow_color = Color(0, 0, 0, 0.0 if flat else 0.3)
			_sb.shadow_size = 0 if flat else 12
			_sb.shadow_offset = Vector2(0, 5)
			draw_style_box(_sb, Rect2(Vector2.ZERO, size))
			if not flat:
				# glass sheen across the top half
				var ri := int(maxf(r - 3.0, 0.0))
				_sheen.bg_color = Color(1, 1, 1, 0.07 + 0.06 * k)
				_sheen.corner_radius_top_left = ri
				_sheen.corner_radius_top_right = ri
				_sheen.corner_radius_bottom_left = 0
				_sheen.corner_radius_bottom_right = 0
				draw_style_box(_sheen, Rect2(Vector2(3, 3), Vector2(size.x - 6.0, size.y * 0.47 - 3.0)))
		var has_label := text != ""
		if icon != null:
			var s := minf(size.x, size.y) * (0.42 if has_label else 0.56)
			var ctr := size * 0.5 - Vector2(0, size.y * 0.12 if has_label else 0.0)
			draw_texture_rect(icon, Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s)), false, icon_col)
		if has_label and font != null:
			var tc := text_col
			if has_acc:
				tc = acc.lerp(Color.WHITE, 0.35 + 0.65 * k)
			var y := size.y * 0.5 + (size.y * 0.25 if icon != null else 0.0) + font_size * 0.35
			if sub != "":
				y -= font_size * 0.32
			draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, tc)
			if sub != "":
				var fs := int(font_size * 0.6)
				draw_string(font, Vector2(0, y + fs * 1.25), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(tc.r, tc.g, tc.b, 0.75))


	func _draw_art() -> void:
		var tex := art_on if (on or held) and art_on != null else art
		var ts := tex.get_size()
		var label_h := font_size * 1.1 if text != "" else 0.0
		var box := Vector2(size.x, size.y - label_h - (10.0 if meter >= 0.0 else 0.0))
		var sc := minf(box.x / ts.x, box.y / ts.y)
		var ds := ts * sc
		draw_texture_rect(tex, Rect2((Vector2(size.x, box.y) - ds) * 0.5, ds), false)
		if meter >= 0.0:
			var w := size.x * 0.7
			var r := Rect2((size.x - w) * 0.5, box.y + 2.0, w, 7.0)
			draw_rect(r, Color(0, 0, 0, 0.5))
			draw_rect(Rect2(r.position, Vector2(w * clampf(meter, 0.0, 1.0), r.size.y)), Color(0.35, 0.75, 1.0) if meter > 0.15 else Color(1.0, 0.4, 0.3))
		if text != "" and font != null:
			var tc := accent.lerp(Color.WHITE, 0.5) if accent.a > 0.0 else text_col
			var y := size.y - font_size * 0.22
			draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 6, Color(0, 0, 0, 0.75))
			draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, tc)


## On-screen steering wheel (drag it round with a thumb; it springs back), or for planes a yoke:
## left and right roll, pull down to climb and push up to dive.
class WheelCtl:
	extends HudButton
	var tex_wheel: Texture2D
	var tex_wheel_on: Texture2D
	var tex_yoke: Texture2D
	var yoke := false
	var steer := 0.0
	var pitch := 0.0
	var _grab_ang := 0.0
	var _grab_steer := 0.0
	var _grab_p := Vector2.ZERO
	var _grab_pitch := 0.0
	const LOCK := 2.36   # radians of wheel turn for full lock (135 degrees)

	func grab(p: Vector2) -> void:
		var c := get_global_rect().get_center()
		_grab_ang = (p - c).angle()
		_grab_steer = steer
		_grab_p = p
		_grab_pitch = pitch

	func move(p: Vector2) -> void:
		var r := get_global_rect()
		if yoke:
			steer = clampf(_grab_steer + (p.x - _grab_p.x) / (r.size.x * 0.4), -1.0, 1.0)
			pitch = clampf(_grab_pitch + (p.y - _grab_p.y) / (r.size.y * 0.55), -1.0, 1.0)
		else:
			var a := (p - r.get_center()).angle()
			steer = clampf(_grab_steer + wrapf(a - _grab_ang, -PI, PI) / LOCK, -1.0, 1.0)
			_grab_ang = a
			_grab_steer = steer

	func _process(dt: float) -> void:
		super(dt)
		if not held:
			steer = move_toward(steer, 0.0, dt * 4.0)
			pitch = move_toward(pitch, 0.0, dt * 3.0)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		if yoke:
			var ts := tex_yoke.get_size()
			var sc := minf(size.x / ts.x, size.y / ts.y) * 0.92
			draw_set_transform(c + Vector2(0, pitch * size.y * 0.12), steer * 0.5, Vector2.ONE * sc)
			draw_texture(tex_yoke, -ts * 0.5)
		else:
			var tex := tex_wheel_on if held else tex_wheel
			var ts := tex.get_size()
			var sc := minf(size.x / ts.x, size.y / ts.y)
			draw_set_transform(c, steer * LOCK, Vector2.ONE * sc)
			draw_texture(tex, -ts * 0.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A gold coin, drawn: rim, face, inner ring and a glint.
class CoinIcon:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * 0.5
		resized.connect(func() -> void: pivot_offset = size * 0.5)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c + Vector2(0, r * 0.1), r, Color(0.2, 0.1, 0.0, 0.45), true, -1.0, true)
		draw_circle(c, r, Color(0.78, 0.48, 0.06), true, -1.0, true)
		draw_circle(c, r * 0.84, Color(1.0, 0.79, 0.22), true, -1.0, true)
		draw_arc(c, r * 0.58, 0.0, TAU, 40, Color(0.88, 0.58, 0.1), maxf(2.0, r * 0.1), true)
		draw_circle(c + Vector2(-r * 0.34, -r * 0.36), r * 0.15, Color(1.0, 0.98, 0.86, 0.9), true, -1.0, true)


## Segmented tachometer strip: white, then amber, then red near the limiter.
class RpmBar:
	extends Control
	var value := 0.0:
		set(v):
			if absf(v - value) > 0.01:
				value = v
				queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var n := 22
		var gap := 3.0
		var w := (size.x - gap * (n - 1)) / n
		for i in n:
			var t := (i + 0.5) / n
			var col := Color(1, 1, 1) if t < 0.62 else (Color(1.0, 0.72, 0.25) if t < 0.86 else Color(1.0, 0.33, 0.28))
			col.a = 0.95 if t <= value else 0.13
			draw_rect(Rect2(i * (w + gap), 0, w, size.y), col)


## On / off switch in the settings tiles.
class Switch:
	extends Control
	var on := false:
		set(v):
			on = v
			queue_redraw()
	var _sb := StyleBoxFlat.new()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sb.anti_aliasing = true

	func _draw() -> void:
		var h := size.y
		_sb.bg_color = Hud.ORANGE if on else Color(1, 1, 1, 0.16)
		_sb.set_corner_radius_all(int(h * 0.5))
		draw_style_box(_sb, Rect2(Vector2.ZERO, size))
		var kx := size.x - h * 0.5 if on else h * 0.5
		draw_circle(Vector2(kx, h * 0.5 + 1.5), h * 0.38, Color(0, 0, 0, 0.25), true, -1.0, true)
		draw_circle(Vector2(kx, h * 0.5), h * 0.38, Color.WHITE, true, -1.0, true)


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


## Dark glass with a thin light edge and a soft shadow.
static func glass(col: Color, radius: int, edge := EDGE, shadow := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = edge
	sb.set_border_width_all(2 if edge.a > 0.0 else 0)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 16
		sb.shadow_offset = Vector2(0, 6)
	return sb


func panel(parent: Control, col: Color, radius: int, edge := EDGE, shadow := true) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", glass(col, radius, edge, shadow))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## 1240 -> "1,240"
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## A glass pill with a coin and a number. Returns [pill, number label, coin].
func coin_chip(parent: Control, ax: float, ay: float, px: float, py: float, w: float) -> Array:
	var pill := panel(parent, GLASS, 32, Color(1.0, 0.8, 0.3, 0.38))
	place(pill, ax, ay, px, py, w, 64)
	var ci := CoinIcon.new()
	pill.add_child(ci)
	ci.position = Vector2(12, 10)
	ci.size = Vector2(44, 44)
	var l := label(pill, "0", 38, HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.94, 0.78), true)
	l.position = Vector2(60, 4)
	l.size = Vector2(w - 84, 56)
	return [pill, l, ci]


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


## A button drawn from the ui/icons art: name.png, and name_on.png while on or held.
func art_button(parent: Control, ax: float, ay: float, px: float, py: float, w: float, h: float, art: String, tap: Callable, text := "") -> HudButton:
	var b := button(parent, false, Color(0, 0, 0, 0), ax, ay, px, py, w, h, "", text, tap)
	b.art = load(ART % art)
	if ResourceLoader.exists(ART % (art + "_on")):
		b.art_on = load(ART % (art + "_on"))
	b.font = _font_caps
	b.font_size = 22
	return b


# ------------------------------------------------------------------------------ building
func setup(g: Game) -> void:
	game = g
	car = g.car
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font_bold = FontVariation.new()
	_font_bold.base_font = load("res://fonts/Outfit-Bold.ttf")
	_font_title = FontVariation.new()
	_font_title.base_font = _font_bold.base_font
	_font_title.spacing_glyph = 8
	_font_caps = FontVariation.new()
	_font_caps.base_font = _font_bold.base_font
	_font_caps.spacing_glyph = 3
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
	_build_jobs(root)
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
	steer_l = art_button(r, 0, 0, 170, 190, 230, 230, "left", Callable())
	steer_r = art_button(r, 0, 0, 440, 190, 230, 230, "right", Callable())
	steer_l.pad = 0.3
	steer_r.pad = 0.3
	# or a steering wheel (a yoke in planes): Settings > Steering wheel
	wheel_ctl = WheelCtl.new()
	wheel_ctl.base_col = Color(0, 0, 0, 0)
	wheel_ctl.tex_wheel = load(ART % "wheel")
	wheel_ctl.tex_wheel_on = load(ART % "wheel_on")
	wheel_ctl.tex_yoke = load(ART % "yoke")
	wheel_ctl.pad = 0.12
	r.add_child(wheel_ctl)
	place(wheel_ctl, 0, 0, 280, 215, 380, 340)
	controls.append(wheel_ctl)
	# pedals (bottom-right): drawn pedals and a hand-brake lever, each with its label
	gas = art_button(r, 1, 0, -150, 230, 210, 340, "pedal_gas", Callable(), "GAS")
	gas.accent = C_GAS
	brake = art_button(r, 1, 0, -390, 170, 190, 240, "pedal_brake", Callable(), "BRAKE")
	brake.accent = C_BRAKE
	drift = art_button(r, 1, 0, -390, 400, 190, 170, "handbrake", Callable(), "DRIFT")
	drift.accent = C_DRIFT
	gas.pad = 0.2
	brake.pad = 0.2
	drift.pad = 0.1
	# top-right buttons
	var bx := -70.0
	var by := -70.0
	var bs := 104.0
	var gap := 120.0
	art_button(r, 1, 1, bx, by, bs, bs, "pause", open_menu)
	button(r, true, DARK, 1, 1, bx - gap, by, bs, bs, "time", "", func() -> void:
		game.sky.skip_ahead(3.0)
		show_toast(game.sky.clock_text(), 1.6))
	lights_btn = art_button(r, 1, 1, bx - gap * 2, by, bs, bs, "lights", func() -> void:
		car.light_mode = (car.light_mode + 1) % 3
		show_toast("Headlights: " + ["Auto", "On", "Off"][car.light_mode], 1.4))
	garage_btn = button(r, true, DARK, 1, 1, bx - gap * 4, by, bs, bs, "", "", open_garage)
	var jb := button(r, true, DARK, 1, 1, bx - gap * 5, by, bs, bs, "", "JOBS", open_jobs)
	jb.font = _font_caps
	jb.font_size = 24
	jb.accent = GOLD
	garage_btn.icon = _car_icon()
	art_button(r, 1, 1, bx - gap * 3, by, bs, bs, "camera", func() -> void:
		game.rig.next_mode()
		show_toast("Camera: " + CameraRig.MODE_NAMES[game.rig.mode] + (". Drag to place it, it stays put" if game.rig.mode == CameraRig.FREE else ""), 1.8 if game.rig.mode == CameraRig.FREE else 1.2))
	art_button(r, 1, 0, -150, 480, 124, 96, "horn", func() -> void:
		game.audio.horn()
		game.ambient.startle(car.global_position, 70.0))
	# traction control, one tap on and off
	tc_btn = art_button(r, 1, 0, -150, 622, 124, 96, "tcs", _toggle_tc)
	_refresh_tc_btn()
	# drivetrain and extras: 2WD/4WD, diff lock, nitrous, cruise (right), parking brake, winch,
	# hitch (left, over the steering)
	drive_btn = art_button(r, 1, 0, -430, 622, 124, 96, "4wd", func() -> void:
		car.set_four_wd(not car.four_wd)
		show_toast("4WD: all four wheels drive" if car.four_wd else "2WD", 1.4))
	diff_btn = art_button(r, 1, 0, -430, 764, 124, 96, "difflock", func() -> void:
		car.diff_lock = not car.diff_lock
		show_toast("Differential locked: both wheels turn together" if car.diff_lock else "Differential open", 1.6))
	nos_btn = art_button(r, 1, 0, -290, 630, 96, 120, "nos", func() -> void:
		if car.nos_left <= 0.02:
			show_toast("Nitrous bottle empty, it refills while off", 1.6)
			return
		car.nos_on = not car.nos_on
		show_toast("Nitrous armed: hold GAS" if car.nos_on else "Nitrous off", 1.2))
	nos_btn.meter = 1.0
	cruise_btn = art_button(r, 1, 0, -290, 764, 124, 96, "cruise", _toggle_cruise)
	park_btn = art_button(r, 0, 0, 110, 440, 124, 96, "park", func() -> void:
		car.park_brake = not car.park_brake
		show_toast("Parking brake on" if car.park_brake else "Parking brake off", 1.2))
	winch_btn = art_button(r, 0, 0, 250, 440, 124, 96, "winch", func() -> void:
		var msg: String = game.winch.toggle() if game.winch != null else ""
		if msg != "":
			show_toast(msg, 1.8))
	hitch_btn = art_button(r, 0, 0, 390, 440, 124, 96, "hitch", func() -> void:
		if game.trailers != null:
			show_toast(game.trailers.toggle(), 2.0))
	hitch_btn.visible = false
	# planes: the crop-duster / salt sprayer (where the winch button sits in cars)
	spray_btn = button(r, true, DARK, 0, 0, 250, 440, 110, 110, "", "SPRAY", func() -> void:
		if game.jobs != null:
			game.jobs.spraying = not game.jobs.spraying
			show_toast("Sprayer on: fly low (under 45 m)" if game.jobs.spraying else "Sprayer off", 1.4))
	spray_btn.font = _font_caps
	spray_btn.font_size = 22
	spray_btn.accent = Color(0.55, 0.95, 0.6)
	spray_btn.visible = false
	# the job you're on, under the toasts
	job_panel = panel(r, GLASS, 26, Color(1.0, 0.8, 0.3, 0.45))
	place(job_panel, 0.5, 1, 0, -150, 1000, 52)
	job_lbl = label(job_panel, "", 25, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.92, 0.75), true, false)
	stretch(job_lbl)
	job_panel.visible = false
	fill_btn = button(r, false, Color(0.2, 0.62, 0.35, 0.9), 0.5, 0.5, 0, 200, 380, 110, "", "FILL UP", func() -> void:
		if game.fuel != null:
			show_toast(game.fuel.fill(), 2.2))
	fill_btn.font = _font_caps
	fill_btn.font_size = 34
	fill_btn.visible = false
	# switch vehicle on the move: opens a strip of your vehicles, the game keeps running
	swap_btn = button(r, true, DARK, 1, 0, -150, 764, 104, 104, "", "SWAP", toggle_swap)
	swap_btn.font = _font_caps
	swap_btn.font_size = 22
	swap_root = Control.new()
	swap_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(swap_root)
	place(swap_root, 0.5, 0, 0, 330, 1700, 230)
	var sl := label(swap_root, "SWITCH VEHICLE", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.7), true)
	sl.label_settings.font = _font_caps
	place(sl, 0.5, 1, 0, -2, 600, 30)
	swap_root.visible = false
	# coins (top-right, under the buttons), then the clock and places found
	var chip := coin_chip(r, 1, 1, -18 - 135, -172, 270)
	coin_lbl = chip[1]
	coin_icon = chip[2]
	coin_plus = label(r, "", 34, HORIZONTAL_ALIGNMENT_RIGHT, GOLD, true)
	coin_plus.label_settings.outline_size = 8
	coin_plus.label_settings.outline_color = Color(0.12, 0.07, 0.0, 0.85)
	place(coin_plus, 1, 1, -310 - 80, -172, 160, 50)
	coin_plus.modulate.a = 0.0
	clock_lbl = label(r, "", 27, HORIZONTAL_ALIGNMENT_RIGHT, Color(1, 1, 1, 0.92))
	place(clock_lbl, 1, 1, -18 - 230, -232, 460, 38)
	found_lbl = label(r, "", 24, HORIZONTAL_ALIGNMENT_RIGHT, Color(1.0, 0.86, 0.58, 0.95))
	place(found_lbl, 1, 1, -18 - 230, -266, 460, 34)
	# trick rewards (upper middle)
	reward_lbl = label(r, "", 56, HORIZONTAL_ALIGNMENT_CENTER, GOLD, true)
	reward_lbl.label_settings.outline_size = 12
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
	var bg := panel(mini_root, Color(0.05, 0.07, 0.1, 0.6), 150, Color(1, 1, 1, 0.22))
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
	ring.modulate = Color(1, 1, 1, 0.5)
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
	north_lbl = label(mini_root, "N", 28, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	north_lbl.size = Vector2(40, 40)
	job_pin = label(mini_root, "!", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(0.1, 0.06, 0.0), true, false)
	var jsb := StyleBoxFlat.new()
	jsb.bg_color = Color(1.0, 0.6, 0.15)
	jsb.set_corner_radius_all(15)
	job_pin.add_theme_stylebox_override("normal", jsb)
	job_pin.size = Vector2(30, 30)
	job_pin.visible = false
	button(r, true, DARK, 0, 1, 345, -300, 84, 84, "map", "", open_map)
	area_lbl = label(r, "", 28, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.92), true)
	place(area_lbl, 0, 1, 255, -355, 480, 40)
	# speedometer (bottom-center)
	var sp := panel(r, GLASS, 30)
	place(sp, 0.5, 0, 0, 96, 360, 150)
	speed_lbl = label(sp, "0", 86, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	place(speed_lbl, 0.5, 0.5, -22, 14, 220, 100)
	unit_lbl = label(sp, "MPH", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), true, false)
	unit_lbl.label_settings.font = _font_caps
	place(unit_lbl, 0.5, 0.5, 118, -20, 80, 30)
	var gear_box := panel(sp, Color(1, 1, 1, 0.06), 12, Color(1.0, 0.6, 0.22, 0.75), false)
	place(gear_box, 0.5, 0.5, 118, 26, 48, 48)
	gear_lbl = label(gear_box, "1", 30, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.78, 0.45), true, false)
	stretch(gear_lbl)
	tc_lbl = label(sp, "TC", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.2), true)
	place(tc_lbl, 0.5, 0.5, -134, 26, 64, 50)
	tc_lbl.visible = false
	rpm_bar = RpmBar.new()
	sp.add_child(rpm_bar)
	place(rpm_bar, 0.5, 0.5, 0, -52, 300, 10)
	# fuel gauge, left of the speedometer
	var fp := panel(r, GLASS, 24)
	place(fp, 0.5, 0, -262, 96, 132, 150)
	fuel_icon = TextureRect.new()
	fuel_icon.texture = load(ART % "fuel")
	fuel_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fuel_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fuel_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fp.add_child(fuel_icon)
	place(fuel_icon, 0.5, 1, 0, -50, 100, 74)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.14)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fp.add_child(track)
	place(track, 0.5, 0, 0, 44, 100, 12)
	fuel_bar = ColorRect.new()
	fuel_bar.color = Color(0.4, 0.9, 0.5)
	fuel_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fuel_bar)
	fuel_bar.size = Vector2(100, 12)
	fuel_lbl = label(fp, "100%", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85), true, false)
	place(fuel_lbl, 0.5, 0, 0, 20, 120, 28)
	# reset (shows when stuck)
	reset_btn = button(r, false, Color(0.95, 0.5, 0.15, 0.88), 0.5, 0.5, 0, -60, 330, 110, "reset", "FLIP BACK", func() -> void: game.flip_upright())
	reset_btn.visible = false
	# repair (shows when the vehicle can't really drive any more)
	repair_btn = button(r, false, Color(0.25, 0.62, 0.95, 0.88), 0.5, 0.5, 0, 70, 330, 110, "reset", "REPAIR", func() -> void: game.repair_vehicle())
	repair_btn.visible = false


func _toggle_tc() -> void:
	_toggle("tc")
	show_toast("Traction control on" if Settings.get_v("tc") else "Traction control off: powerslides are yours", 1.8)


func _refresh_tc_btn() -> void:
	if tc_btn == null:
		return
	var on: bool = Settings.get_v("tc")
	tc_btn.art = load(ART % ("tcs" if on else "tcsoff"))
	tc_btn.art_on = load(ART % ("tcs_on" if on else "tcsoff_on"))
	tc_btn.on = on
	tc_btn.queue_redraw()


func _toggle_cruise() -> void:
	if cruise_on:
		cruise_on = false
		show_toast("Cruise control off", 1.2)
		return
	if car.speed < 3.0:
		show_toast("Get moving first, then set cruise control", 1.6)
		return
	cruise_on = true
	cruise_speed = car.speed
	_cruise_i = 0.0
	var metric: bool = Settings.get_v("metric")
	show_toast("Cruise control: %d %s. BRAKE cancels" % [roundi(car.speed_kmh() * (1.0 if metric else 0.621371)), "km/h" if metric else "mph"], 1.8)


func _build_toasts() -> void:
	toast_panel = PanelContainer.new()
	var sb := glass(GLASS, 35)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	toast_panel.add_theme_stylebox_override("panel", sb)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(toast_panel)
	place(toast_panel, 0.5, 1, 0, -70, 760, 70)
	toast_lbl = label(toast_panel, "", 30, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	toast_panel.modulate.a = 0.0
	disc_panel = panel(safe, Color(0.07, 0.09, 0.13, 0.86), 32, Color(1.0, 0.72, 0.35, 0.4))
	place(disc_panel, 0.5, 1, 0, -235, 880, 220)
	disc_panel.modulate.a = 0.0
	var dk := label(disc_panel, "NEW PLACE DISCOVERED", 22, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.35), true, false)
	dk.label_settings.font = _font_title
	place(dk, 0.5, 1, 0, -32, 860, 40)
	disc_title = label(disc_panel, "", 60, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
	place(disc_title, 0.5, 1, 0, -90, 860, 74)
	disc_body = label(disc_panel, "", 28, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.85))
	place(disc_body, 0.5, 1, 0, -148, 840, 40)
	disc_count = label(disc_panel, "", 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.86, 0.55))
	place(disc_count, 0.5, 1, 0, -190, 840, 34)


func _menu_row(parent: Control, y: float, key: String, tap: Callable) -> void:
	var b := button(parent, false, Color(1, 1, 1, 0.06), 0.5, 1, 0, y, 540, 68, "", key, tap, true)
	b.font_size = 27
	b.flat = true
	menu_rows[key] = b


func _menu_tile(parent: Control, x: float, y: float, key: String, title: String) -> void:
	var b := button(parent, false, Color(1, 1, 1, 0.06), 0.5, 1, x, y, 420, 82, "", "", func() -> void: _toggle(key), true)
	b.flat = true
	b.pad = 0.03
	var t := label(b, title, 26, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.92), true, false)
	t.position = Vector2(26, 0)
	t.size = Vector2(250, 82)
	var val: Label = null
	var sw: Switch = null
	if BOOL_KEYS.has(key):
		sw = Switch.new()
		b.add_child(sw)
		sw.position = Vector2(420 - 26 - 70, 23)
		sw.size = Vector2(70, 36)
	else:
		var pill := panel(b, Color(1, 1, 1, 0.08), 18, Color(0, 0, 0, 0), false)
		pill.position = Vector2(420 - 22 - 170, 21)
		pill.size = Vector2(170, 40)
		val = label(pill, "", 23, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.38), true, false)
		stretch(val)
	menu_tiles[key] = [b, val, sw]


func _build_menu(root: Control) -> void:
	menu_root = ColorRect.new()
	(menu_root as ColorRect).color = Color(0.02, 0.03, 0.05, 0.62)
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu_root)
	stretch(menu_root)
	var p := panel(menu_root, Color(0.07, 0.09, 0.13, 0.93), 40)
	place(p, 0.5, 0.5, 0, 0, 1620, 900)
	var title := label(p, "BACKROADS", 58, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.38), true, false)
	title.label_settings.font = _font_title
	place(title, 0.5, 1, 0, -72, 1200, 80)
	var paused := label(p, "PAUSED", 20, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.45), true, false)
	paused.label_settings.font = _font_title
	place(paused, 0.5, 1, 0, -120, 400, 30)
	var lx := -480.0
	var gx := 135.0
	var h1 := label(p, "DRIVE", 20, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.45), true, false)
	h1.label_settings.font = _font_title
	place(h1, 0.5, 1, lx, -178, 540, 30)
	var h2 := label(p, "SETTINGS", 20, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.45), true, false)
	h2.label_settings.font = _font_title
	place(h2, 0.5, 1, gx + 217, -178, 854, 30)
	var left := Control.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(left)
	place(left, 0.5, 1, lx, -500, 540, 1000)
	var y := -230.0
	var step := 74.0
	_menu_row(left, y, "Resume driving", close_overlays)
	var resume: HudButton = menu_rows["Resume driving"]
	resume.base_col = Color(1.0, 0.58, 0.2, 0.95)
	resume.flat = false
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
	for i in MENU_SETTINGS.size():
		var col := i % 2
		var row := i / 2
		_menu_tile(p, gx + col * 434.0, -233.0 - row * 88.0, MENU_SETTINGS[i][0], MENU_SETTINGS[i][1])
	var hint := label(p, "Find every place on the island. Hold DRIFT to slide; turn traction control off for powerslides.", 24, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.5), false, false)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(hint, 0.5, 0, 0, 66, 1400, 40)
	var ver := label(p, "", 20, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.3), false, false)
	ver.name = "Version"
	place(ver, 0.5, 0, 0, 30, 600, 30)
	menu_root.visible = false
	_refresh_menu()


func _toggle(key: String) -> void:
	match key:
		"dayspeed":
			Settings.set_v(key, (int(Settings.get_v(key)) + 1) % 3)
		"tilt_sens":
			Settings.set_v(key, (int(Settings.get_v(key)) + 1) % SENS.size())
		"horizon":
			Settings.set_v(key, (int(Settings.get_v(key)) + 1) % HORIZON.size())
		_:
			Settings.set_v(key, not Settings.get_v(key))
	# tilt steering and the steering wheel are either-or
	if key == "wheel" and Settings.get_v("wheel"):
		Settings.set_v("tilt", false)
	elif key == "tilt" and Settings.get_v("tilt"):
		Settings.set_v("wheel", false)
	if key == "safe":
		Settings.set_v("safe_auto", false)
	if key == "hq" or key == "safe":
		game.apply_quality()
	if key == "tc":
		car.traction_control = Settings.get_v("tc")
		_refresh_tc_btn()
	if key == "toon":
		Toon.apply()
	if key == "haptics" and Settings.get_v("haptics"):
		Settings.buzz(50, 0.8)
	_refresh_menu()


func _refresh_menu() -> void:
	var vals := {
		"metric": "km/h" if Settings.get_v("metric") else "mph",
		"dayspeed": ["Frozen", "18 min", "6 min"][int(Settings.get_v("dayspeed"))],
		"tilt_sens": SENS_NAMES[clampi(int(Settings.get_v("tilt_sens")), 0, SENS.size() - 1)],
		"horizon": HORIZON_NAMES[clampi(int(Settings.get_v("horizon")), 0, HORIZON.size() - 1)],
	}
	var tilt: bool = Settings.get_v("tilt")
	for k in menu_tiles:
		var t: Array = menu_tiles[k]
		if t[2] != null:
			(t[2] as Switch).on = bool(Settings.get_v(k))
		else:
			(t[1] as Label).text = vals[k]
		# tilt options only matter with tilt steering on
		(t[0] as HudButton).modulate.a = 0.45 if (k == "tilt_sens" or k == "horizon") and not tilt else 1.0
	menu_rows["garage"].text = "Garage: " + str(car.spec.get("name", "Wagon"))
	var wheel: bool = Settings.get_v("wheel")
	steer_l.visible = not tilt and not wheel
	steer_r.visible = not tilt and not wheel
	wheel_ctl.visible = wheel
	_refresh_tc_btn()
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
	var card := panel(map_root, GLASS, 28)
	place(card, 0.5, 0.5, 640, 250, 440, 340)
	var head := label(card, "ISLAND MAP", 24, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.72, 0.38), true, false)
	head.label_settings.font = _font_title
	place(head, 0, 1, 222, -44, 380, 36)
	var side := label(card, "Gold pins: places you have found. Tap one to drive there instantly.\n\nGray pins: still undiscovered. Go find them!", 27, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 1, 1, 0.85), false, false)
	side.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	side.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(side, 0, 1, 222, -198, 380, 240)
	button(map_root, true, Color(1, 1, 1, 0.15), 1, 1, -90, -90, 110, 110, "close", "", close_overlays, true)
	map_root.visible = false


func _build_jobs(root: Control) -> void:
	jobs_root = ColorRect.new()
	(jobs_root as ColorRect).color = Color(0.03, 0.05, 0.08, 0.9)
	jobs_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(jobs_root)
	stretch(jobs_root)
	var title := label(jobs_root, "JOBS", 56, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.38), true, false)
	title.label_settings.font = _font_title
	place(title, 0.5, 1, 0, -70, 1000, 80)
	var sub := label(jobs_root, "Pick a job. A tall light and a ! on the map show where to go.", 25, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), false, false)
	place(sub, 0.5, 1, 0, -125, 1400, 40)
	for i in 4:
		var b := button(jobs_root, false, Color(1, 1, 1, 0.07), 0.5, 1, 0, -235 - i * 150, 1300, 132, "", "", func() -> void: _take_job(i), true)
		b.flat = true
		b.font_size = 30
		job_rows.append(b)
	job_cancel = button(jobs_root, false, Color(0.9, 0.3, 0.25, 0.85), 0.5, 0, -230, 80, 420, 84, "", "Cancel current job", func() -> void:
		if game.jobs != null:
			game.jobs.cancel()
		close_overlays(), true)
	job_cancel.font_size = 26
	var close := button(jobs_root, false, Color(1.0, 0.58, 0.2, 0.95), 0.5, 0, 230, 80, 420, 84, "", "Back to driving", close_overlays, true)
	close.font_size = 26
	jobs_root.visible = false


func open_jobs() -> void:
	close_swap()
	if menu_open or map_open or garage_open:
		close_overlays()
	jobs_open = true
	jobs_root.visible = true
	get_tree().paused = true
	_release_all()
	var js = game.jobs
	var offers: Array = js.offers if js != null else []
	for i in job_rows.size():
		var b := job_rows[i]
		b.visible = i < offers.size()
		if i < offers.size():
			var o: Dictionary = offers[i]
			b.text = "%s   ·   %d coins" % [o.title, o.pay]
			var need: String = js.need_text(o)
			b.sub = String(o.desc) + ("   (needs " + need + ")" if need != "" else "")
	job_cancel.visible = js != null and not js.active.is_empty()


func _take_job(i: int) -> void:
	if game.jobs == null:
		return
	var msg: String = game.jobs.accept(i)
	close_overlays()
	show_toast(msg, 3.5)


func _build_garage(root: Control) -> void:
	garage_root = ColorRect.new()
	(garage_root as ColorRect).color = Color(0.03, 0.05, 0.08, 0.9)
	garage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(garage_root)
	stretch(garage_root)
	var title := label(garage_root, "GARAGE", 56, HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.72, 0.38), true, false)
	title.label_settings.font = _font_title
	place(title, 0.5, 1, 0, -70, 1000, 80)
	var sub := label(garage_root, "Tap a vehicle you own to drive it. Tap a locked one twice to buy it with coins.", 25, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.6), false, false)
	place(sub, 0.5, 1, 0, -125, 1400, 40)
	garage_coins = coin_chip(garage_root, 0, 1, 60 + 135, -70, 270)[1]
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
		var b := button(page, false, Color(1, 1, 1, 0.07), 0.5, 1, x, yy, cw, ch, "", "", func() -> void: _pick_vehicle(spec), true)
		b.pad = 0.0
		b.flat = true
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
	close_swap()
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
	garage_coins.text = fmt(Wallet.coins())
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
			lbl.text = "%s coins" % fmt(VehicleCatalog.price(id))
		lbl.label_settings.font_color = Color(0.6, 1.0, 0.6) if own else (Color(1.0, 0.84, 0.3) if Wallet.coins() >= VehicleCatalog.price(id) else Color(1.0, 0.55, 0.45))
		var b: HudButton = garage_cards[id]
		b.base_col = Color(1.0, 0.62, 0.2, 0.22) if sel else (Color(1, 1, 1, 0.07) if own else Color(0, 0, 0, 0.35))
		b.accent = ORANGE if sel else Color(0, 0, 0, 0)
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
	if pulse and n > _coin_target:
		_plus_amt = (_plus_amt if _plus_time > 0.0 else 0) + (n - _coin_target)
		coin_plus.text = "+" + fmt(_plus_amt)
		coin_plus.modulate.a = 1.0
		_plus_time = 1.3
		_coin_pulse = 1.0
	_coin_target = n
	if not pulse:
		_coin_shown = n
		coin_lbl.text = fmt(n)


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


## The SWAP strip: your other vehicles, newest first. Tapping one switches to it on the move.
func toggle_swap() -> void:
	if swap_open:
		close_swap()
		return
	var cur := String(car.spec.get("id", ""))
	var list: Array[Dictionary] = []
	var seen := {}
	for id in String(Settings.get_v("recent")).split(",", false):
		var sp := VehicleCatalog.get_spec(id)
		if sp.id == id and (sp.kind == "classic" or ResourceLoader.exists("res://vehicles/%s.glb" % id)) and id != cur and Wallet.owns(id) and not seen.has(id):
			list.append(sp)
			seen[id] = true
	for sp in VehicleCatalog.available():
		if list.size() >= SWAP_MAX:
			break
		if sp.id != cur and Wallet.owns(sp.id) and not seen.has(sp.id):
			list.append(sp)
			seen[sp.id] = true
	if list.size() > SWAP_MAX:
		list.resize(SWAP_MAX)
	if list.is_empty():
		show_toast("Buy another vehicle in the garage to switch on the move.", 2.6)
		return
	for t in swap_tiles:
		controls.erase(t)
		t.queue_free()
	swap_tiles.clear()
	var tw := 250.0
	var th := 170.0
	var gap := 18.0
	for i in list.size():
		var sp: Dictionary = list[i]
		var x := (i - (list.size() - 1) * 0.5) * (tw + gap)
		var b := button(swap_root, false, GLASS, 0.5, 0.5, x, -14, tw, th, "", "", func() -> void: _swap_to(sp))
		b.pad = 0.0
		var ip := "res://vehicles/icons/%s.png" % sp.id
		var tex := TextureRect.new()
		tex.texture = load(ip) if ResourceLoader.exists(ip) else _car_icon()
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tex)
		tex.position = Vector2(14, 6)
		tex.size = Vector2(tw - 28, th - 50)
		var nm := label(b, sp.name, 24, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE, true)
		nm.position = Vector2(4, th - 46)
		nm.size = Vector2(tw - 8, 38)
		nm.clip_text = true
		swap_tiles.append(b)
		# start loading it now so the switch itself never waits on the disk
		var mp := "res://vehicles/%s.glb" % sp.id
		if sp.kind != "classic" and not _swap_cache.has(mp) and ResourceLoader.exists(mp):
			ResourceLoader.load_threaded_request(mp)
			_swap_cache[mp] = null
	swap_open = true
	swap_root.visible = true
	swap_btn.accent = GOLD
	_swap_idle = 6.0


func close_swap() -> void:
	swap_open = false
	if swap_root != null:
		swap_root.visible = false
	if swap_btn != null:
		swap_btn.accent = Color(0, 0, 0, 0)


func _swap_to(sp: Dictionary) -> void:
	var mp := "res://vehicles/%s.glb" % sp.id
	if _swap_cache.has(mp) and _swap_cache[mp] == null:
		_swap_cache[mp] = ResourceLoader.load_threaded_get(mp)
	close_swap()
	if game.morph_vehicle(sp):
		show_toast(sp.name, 1.6)


func open_menu() -> void:
	close_swap()
	menu_open = true
	menu_root.visible = true
	_refresh_menu()
	get_tree().paused = true
	_release_all()


func open_map() -> void:
	close_swap()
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
	jobs_open = false
	menu_root.visible = false
	map_root.visible = false
	garage_root.visible = false
	jobs_root.visible = false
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
	var overlay := menu_open or map_open or garage_open or jobs_open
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
	if c is WheelCtl:
		(c as WheelCtl).grab(p)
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
	if c is WheelCtl:
		(c as WheelCtl).move(p)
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
				if menu_open or map_open or garage_open or jobs_open:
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
		if menu_open or map_open or garage_open or jobs_open:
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
	# horizon tilt: the camera rolls with the phone so the road stays level with the real world
	var roll := 0.0
	if Settings.get_v("tilt") and not (menu_open or map_open or garage_open or jobs_open):
		roll = asin(_steer_tilt) * float(HORIZON[clampi(int(Settings.get_v("horizon")), 0, HORIZON.size() - 1)])
	if game.rig != null:
		game.rig.horizon_roll = lerpf(game.rig.horizon_roll, roll, clampf(dt * 8.0, 0.0, 1.0))
	var d := car.damage
	repair_btn.visible = d != null and (d.engine <= 0.0 or d.wheel_off.has(true)) and not (menu_open or map_open or garage_open or jobs_open)


func _drive_input(dt: float) -> void:
	var kb_gas := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var kb_brake := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var kb_steer := (1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0)
	var want_gas := gas.held or kb_gas
	var want_brake := brake.held or kb_brake
	if car.park_brake and want_gas:
		car.park_brake = false
		show_toast("Parking brake off", 1.0)
	if cruise_on and (want_brake or car.speed < 1.0):
		cruise_on = false
		show_toast("Cruise control off", 1.0)
	if cruise_on and not want_gas:
		# hold the set speed: a little integral so hills don't pull it down
		var err := cruise_speed - car.speed
		_cruise_i = clampf(_cruise_i + err * dt * 0.08, -0.3, 0.6)
		_throttle = move_toward(_throttle, clampf(0.2 + err * 0.35 + _cruise_i, 0.0, 1.0), dt * 3.0)
	else:
		_throttle = move_toward(_throttle, 1.0 if want_gas else 0.0, dt * (4.0 if want_gas else 8.0))
	car.throttle_in = _throttle
	car.brake_in = 1.0 if want_brake else 0.0
	car.handbrake_in = drift.held or Input.is_key_pressed(KEY_SPACE)
	# planes: DRIFT pulls the nose up, and in the air BRAKE pushes it down
	var up_txt := "UP" if car.is_plane else "DRIFT"
	var down_txt := "DOWN" if car.is_plane and car.wheels_down == 0 else "BRAKE"
	if drift.text != up_txt:
		drift.text = up_txt
		drift.queue_redraw()
	if brake.text != down_txt:
		brake.text = down_txt
		brake.queue_redraw()
	var steer := 0.0
	car.pitch_in = 0.0
	if Settings.get_v("wheel"):
		steer = wheel_ctl.steer
		if car.is_plane:
			car.pitch_in = wheel_ctl.pitch
	elif Settings.get_v("tilt"):
		# gravity across the screen (landscape, already turned to match the screen): the right
		# edge down reads positive x, and that steers right
		var a := Input.get_accelerometer()
		_steer_tilt = lerpf(_steer_tilt, clampf(a.x / 9.81, -1.0, 1.0), clampf(dt * 10.0, 0.0, 1.0))
		var sens: float = SENS[clampi(int(Settings.get_v("tilt_sens")), 0, SENS.size() - 1)]
		steer = clampf(_steer_tilt * sens, -1.0, 1.0)
		if absf(steer) < 0.05:
			steer = 0.0
	else:
		steer = (1.0 if steer_r.held else 0.0) - (1.0 if steer_l.held else 0.0)
	if absf(kb_steer) > 0.0:
		steer = kb_steer
	car.steer_in = steer


## The drivetrain and extras buttons, the fuel gauge and the FILL UP button follow the vehicle.
func _update_extras() -> void:
	var drv := car.has_drivetrain()
	drive_btn.visible = drv
	diff_btn.visible = drv
	if drv:
		var want := "4wd" if car.four_wd else "2wd"
		if not drive_btn.art.resource_path.ends_with(want + ".png"):
			drive_btn.art = load(ART % want)
			drive_btn.art_on = load(ART % (want + "_on"))
		drive_btn.on = car.four_wd
		diff_btn.on = car.diff_lock
	park_btn.on = car.park_brake
	nos_btn.on = car.nos_on
	nos_btn.meter = car.nos_left
	cruise_btn.on = cruise_on
	lights_btn.on = car.lights_on
	var w = game.winch
	winch_btn.visible = w != null and w.available()
	winch_btn.on = w != null and w.attached
	var js = game.jobs
	spray_btn.visible = car.is_plane
	spray_btn.on = js != null and js.spraying
	spray_btn.accent = Color(0.55, 0.95, 0.6) if not spray_btn.on else Color(1.0, 1.0, 1.0)
	var line: String = js.status() if js != null else ""
	job_panel.visible = line != "" and not (menu_open or map_open or garage_open or jobs_open)
	if line != "":
		job_lbl.text = line
	var tr = game.trailers
	hitch_btn.visible = tr != null and tr.button_visible()
	hitch_btn.on = tr != null and tr.hitched != null
	wheel_ctl.yoke = car.is_plane
	var f := Car.load_fuel()
	fuel_bar.size.x = 100.0 * f
	fuel_bar.color = Color(0.4, 0.9, 0.5) if f > 0.2 else (Color(1.0, 0.75, 0.25) if f > 0.08 else Color(1.0, 0.32, 0.28))
	fuel_lbl.text = "%d%%" % roundi(f * 100.0)
	var low := f < 0.15 and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6
	var ft: Texture2D = load(ART % ("fuel_on" if low else "fuel"))
	if fuel_icon.texture != ft:
		fuel_icon.texture = ft
	var fu = game.fuel
	var show_fill: bool = fu != null and fu.at_station >= 0 and f < 0.99 and not (menu_open or map_open or garage_open or jobs_open)
	fill_btn.visible = show_fill
	if show_fill:
		fill_btn.text = "FILL UP  %d" % fu.fill_cost()
		fill_btn.sub = "coins"


func _update_hud(dt: float) -> void:
	if swap_open:
		_swap_idle -= dt
		if _swap_idle <= 0.0:
			close_swap()
	_update_extras()
	var metric: bool = Settings.get_v("metric")
	var spd := car.speed_kmh() if metric else car.speed_kmh() * 0.621371
	speed_lbl.text = str(roundi(spd))
	unit_lbl.text = "KM/H" if metric else "MPH"
	gear_lbl.text = "R" if car.reversing else ("N" if absf(car.speed) < 0.5 and car.throttle_in < 0.05 else str(car.gear))
	rpm_bar.value = clampf((car.rpm - 800.0) / 6200.0, 0.0, 1.0)
	if not car.traction_control:
		tc_lbl.text = "TC\nOFF"
		tc_lbl.label_settings.font_size = 17
		tc_lbl.visible = true
	else:
		tc_lbl.text = "TC"
		tc_lbl.label_settings.font_size = 22
		tc_lbl.visible = car.tc_active > 0.0 and fmod(Time.get_ticks_msec() / 1000.0, 0.24) < 0.14
	var wx := ""
	if game.weather != null:
		wx = "   ·   " + game.weather.label()
	clock_lbl.text = game.sky.clock_text() + wx
	found_lbl.text = "%d / %d places found" % [game.found_count(), WorldData.places.size()]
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
	var jt = game.jobs.target() if game.jobs != null else null
	job_pin.visible = jt != null
	if jt != null:
		var jd := Vector2((jt as Vector3).x - p.x, (jt as Vector3).z - p.z).rotated(-th) * scale
		if jd.length() > rr:
			jd = jd.normalized() * rr
		job_pin.position = ctr + jd - job_pin.size * 0.5
	if map_open:
		big_arrow.position = WorldData.to_uv(p) * big_map.size - Vector2(20, 20)
		big_arrow.rotation = th
	# fades
	_toast_time -= dt
	toast_panel.modulate.a = move_toward(toast_panel.modulate.a, 1.0 if _toast_time > 0.0 else 0.0, dt * 4.0)
	_disc_time -= dt
	disc_panel.modulate.a = move_toward(disc_panel.modulate.a, 1.0 if _disc_time > 0.0 else 0.0, dt * 3.0)
	_coin_pulse = move_toward(_coin_pulse, 0.0, dt * 3.0)
	coin_icon.scale = Vector2.ONE * (1.0 + sin(_coin_pulse * PI) * 0.3)
	if absf(_coin_shown - _coin_target) > 0.01:
		# count up to the new total
		_coin_shown = move_toward(_coin_shown, _coin_target, maxf(30.0, absf(_coin_target - _coin_shown) * 6.0) * dt)
		coin_lbl.text = fmt(roundi(_coin_shown))
	_plus_time -= dt
	coin_plus.modulate.a = clampf(_plus_time / 0.4, 0.0, 1.0)
	var rise := (1.3 - clampf(_plus_time, 0.0, 1.3)) * 26.0
	coin_plus.offset_top = 147.0 - rise
	coin_plus.offset_bottom = 197.0 - rise
	_reward_time -= dt
	reward_lbl.pivot_offset = reward_lbl.size * 0.5
	reward_lbl.scale = reward_lbl.scale.move_toward(Vector2.ONE, dt * 2.0)
	reward_lbl.modulate.a = move_toward(reward_lbl.modulate.a, 1.0 if _reward_time > 0.0 else 0.0, dt * 2.5)
	_trick_time -= dt
	trick_lbl.modulate.a = move_toward(trick_lbl.modulate.a, 1.0 if _trick_time > 0.0 else 0.0, dt * 5.0)
