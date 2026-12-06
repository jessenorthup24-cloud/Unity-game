class_name Game
extends Node3D
## Boots the game: loads the baked island in the background behind a loading screen, then sets up
## the sky, car, camera, sound, wildlife and HUD. Also handles discoveries, respawns and fast travel.

const WORLD_PATH := "res://world/world.scn"

static var inst: Game

var world: Node3D
var car: Car
var rig: CameraRig
var sky: DayNight
var sun: DirectionalLight3D
var env: Environment
var hud: Hud
var audio: GameAudio
var ambient: Ambient
var train: Train
var runtime: WorldRuntime
var loose: LooseProps
var traffic: Traffic
var fx: CarFx
var coins: Coins
var ramps: Ramps
var weather: Weather
var fuel: Fuel
var winch: Winch
var trailers: Trailers
var jobs: Jobs
var ready_to_play := false
var found := {}

var _loading: CanvasLayer
var _load_bar: ColorRect
var _load_text: Label
var _load_shown := 0.0
var _warmup := -1.0
var _discover_timer := 0.0
var _boot_frames := 0
var _crash_report := ""
var _waiting_for_tap := false
var _play_time := 0.0
var _beat := 0.0
var _stuck_timer := 0.0
var _underwater_timer := 0.0


func _ready() -> void:
	inst = self
	var prev := CrashTrace.previous()
	if prev != "":
		# the last launch died: show what we know, and go easy on the phone if it died early
		var early := not prev.begins_with("playing") or CrashTrace.seconds_in(prev) < 90
		if early:
			# safe mode for this start; it switches itself off after a few stable minutes
			Settings.set_v("safe", true)
			Settings.set_v("safe_auto", true)
		var sys := ExitInfo.previous_exit()
		_crash_report = "Last launch closed during: %s\n%sScreenshot this for Claude.\n\n%s" % [
			prev, "Starting in safe mode. " if early else "",
			(sys + "\n\n" + CrashTrace.previous_log_tail(4)) if sys != "" else CrashTrace.previous_log_tail(14)]
		var f := FileAccess.open("user://last_crash.txt", FileAccess.WRITE)
		if f != null:
			f.store_string(_crash_report)
		print(_crash_report)
	# High graphics is the default. Older builds switched it off for good after any early exit
	# (closing the game to install an update counted), so put it back once.
	if not Settings.get_v("gfx_v2"):
		Settings.set_v("gfx_v2", true)
		Settings.set_v("hq", true)
		if prev == "":
			Settings.set_v("safe", false)
	CrashTrace.mark("boot")
	_build_loading()
	if _crash_report != "":
		_show_report()


# ------------------------------------------------------------------------------ loading
func _build_loading() -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 100
	add_child(_loading)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.12, 0.17)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE   # taps go to _input, and to the update panel above
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(bg)
	var title := Label.new()
	title.text = "BACKROADS"
	var ls := LabelSettings.new()
	ls.font_size = 110
	ls.font_color = Color(1.0, 0.85, 0.6)
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 1.0
	ls.font = fv
	title.label_settings = ls
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.offset_left = -700
	title.offset_right = 700
	title.offset_top = -170
	title.offset_bottom = -40
	bg.add_child(title)
	_load_text = Label.new()
	_load_text.text = "Shaping the island"
	var ls2 := LabelSettings.new()
	ls2.font_size = 34
	ls2.font_color = Color(1, 1, 1, 0.75)
	_load_text.label_settings = ls2
	_load_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_text.set_anchors_preset(Control.PRESET_CENTER)
	_load_text.offset_left = -700
	_load_text.offset_right = 700
	_load_text.offset_top = 10
	_load_text.offset_bottom = 60
	bg.add_child(_load_text)
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.12)
	track.set_anchors_preset(Control.PRESET_CENTER)
	track.offset_left = -300
	track.offset_right = 300
	track.offset_top = 90
	track.offset_bottom = 102
	bg.add_child(track)
	_load_bar = ColorRect.new()
	_load_bar.color = Color(1.0, 0.6, 0.25)
	_load_bar.size = Vector2(0, 12)
	track.add_child(_load_bar)


func _show_report() -> void:
	var l := Label.new()
	l.text = _crash_report + "\n\nTap to continue"
	var ls := LabelSettings.new()
	ls.font_size = 20 if _crash_report.count("\n") > 24 else 24
	ls.font_color = Color(1, 0.85, 0.6)
	l.label_settings = ls
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 60
	l.offset_right = -60
	l.offset_top = 40
	l.offset_bottom = -40
	l.name = "Report"
	var bg: Control = _loading.get_child(0)
	bg.add_child(l)
	for c in bg.get_children():
		if c != l:
			c.visible = false
	_waiting_for_tap = true


func _input(event: InputEvent) -> void:
	if _waiting_for_tap and (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.pressed:
		_waiting_for_tap = false
		var bg: Control = _loading.get_child(0)
		for c in bg.get_children():
			c.visible = c.name != "Report"


func _set_progress(p: float, text: String) -> void:
	_load_shown = maxf(_load_shown, p)
	_load_bar.size = Vector2(600.0 * _load_shown, 12)
	if text != "":
		_load_text.text = text


func _process(dt: float) -> void:
	if not ready_to_play:
		if _waiting_for_tap:
			return
		if _warmup >= 0.0:
			# let the renderer compile its pipelines behind the loading screen
			_warmup += dt
			_set_progress(0.9 + minf(_warmup / 1.5, 1.0) * 0.1, "Warming up the engine")
			if _warmup > 1.5:
				_finish()
			return
		_boot_frames += 1
		if _boot_frames == 3:
			_set_progress(0.1, "Building the island (a few seconds)")
		elif _boot_frames == 6:
			# loaded on the main thread on purpose: physics shapes must not be created from worker threads
			set_process(false)
			_setup.call_deferred()
		return
	_check_discoveries(dt)
	_check_stuck(dt)
	# heartbeat: if the game dies, the next launch reports when and where
	_play_time += dt
	_beat -= dt
	if _beat <= 0.0:
		_beat = 1.0
		if _play_time > 180.0 and Settings.get_v("safe_auto"):
			Settings.set_v("safe_auto", false)
			Settings.set_v("safe", false)
			apply_quality()
			hud.show_toast("Graphics back to full quality", 2.5)
		CrashTrace.mark("playing %ds near %s (%s, %d km/h, %d fps, %d MB, %d objects)" % [int(_play_time),
			WorldData.area_name(car.global_position), car.spec.get("id", "?"), int(car.speed_kmh()),
			Engine.get_frames_per_second(), int(OS.get_static_memory_usage() / 1048576),
			int(Performance.get_monitor(Performance.OBJECT_COUNT))])


func _setup() -> void:
	CrashTrace.mark("reading world data")
	WorldData.load_all()
	CrashTrace.mark("loading the island")
	var packed: PackedScene = ResourceLoader.load(WORLD_PATH)
	CrashTrace.mark("placing the island")
	world = packed.instantiate()
	add_child(world)
	_set_progress(0.86, "Starting the engine")
	await get_tree().process_frame
	CrashTrace.mark("setting up sky and car")

	# light, sky and fog
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_specular = 0.6
	add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sk := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sk.sky_material = sm
	sk.radiance_size = Sky.RADIANCE_SIZE_32
	sk.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sk
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 0.92
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	sky = DayNight.new()
	sky.sun = sun
	sky.env = env
	add_child(sky)

	for pl in WorldData.places:
		if Settings.discovered(pl.name):
			found[pl.name] = true

	# the car
	car = Car.new()
	add_child(car)
	var road = WorldData.road_named("Valley Road")
	place_car_on_road(road, mini(14, road.p.size() - 2))
	fx = CarFx.new()
	fx.car = car
	add_child(fx)
	audio = GameAudio.new()
	audio.car = car
	add_child(audio)
	rig = CameraRig.new()
	add_child(rig)
	rig.car = car
	rig.make_current()
	rig.snap()
	weather = Weather.new()
	weather.name = "Weather"
	weather.car = car
	weather.cam = rig
	add_child(weather)
	sky.weather = weather
	sky.car = car
	sky.apply(0.0)
	runtime = WorldRuntime.new()
	add_child(runtime)
	runtime.cam = rig
	runtime.setup(world)
	loose = LooseProps.new()
	loose.name = "Loose"
	add_child(loose)
	print("loose objects: %d" % loose.setup(world, car))
	car.wrecked.connect(_on_wrecked)
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(car)
	train = Train.new()
	add_child(train)
	if not train.setup():
		train.queue_free()
		train = null
	ambient = Ambient.new()
	ambient.car = car
	ambient.cam = rig
	add_child(ambient)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	hud.visible = false
	ramps = Ramps.new()
	ramps.name = "Ramps"
	add_child(ramps)
	print("ramps: %d" % ramps.setup())
	coins = Coins.new()
	coins.name = "Coins"
	add_child(coins)
	print("coins: %d" % coins.setup(self))
	fuel = Fuel.new()
	fuel.name = "Fuel"
	add_child(fuel)
	print("gas stations: %d" % fuel.setup(self))
	winch = Winch.new()
	winch.name = "Winch"
	winch.car = car
	add_child(winch)
	trailers = Trailers.new()
	trailers.name = "Trailers"
	add_child(trailers)
	print("trailers: %d" % trailers.setup(self))
	jobs = Jobs.new()
	jobs.name = "Jobs"
	add_child(jobs)
	print("jobs: %d forests" % jobs.setup(self))
	hud.set_coins(Wallet.coins(), false)
	apply_quality()
	CrashTrace.mark("first frames")
	_warmup = 0.0
	set_process(true)


func _finish() -> void:
	CrashTrace.mark("playing")
	ready_to_play = true
	hud.visible = true
	var tw := create_tween()
	var bg: Control = _loading.get_child(0)
	tw.tween_property(bg, "modulate:a", 0.0, 0.6)
	tw.tween_callback(_loading.queue_free)
	hud.show_toast("Welcome to the island. %d/%d places found." % [found.size(), WorldData.places.size()], 4.0)


# ------------------------------------------------------------------------------ quality
func apply_quality() -> void:
	var hq: bool = Settings.get_v("hq")
	var safe: bool = Settings.get_v("safe")
	var vp := get_viewport()
	var win := DisplayServer.window_get_size()
	var short_side := mini(win.x, win.y)
	var target := 1080 if hq else (720 if safe else 900)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(float(target) / maxf(1.0, short_side), 0.5, 1.0)
	vp.msaa_3d = Viewport.MSAA_DISABLED if safe else (Viewport.MSAA_4X if hq else Viewport.MSAA_2X)
	if sun != null:
		DayNight.shadow_quality(sun, 0 if safe else (2 if hq else 1))
	if runtime != null:
		runtime.apply_quality()


# ------------------------------------------------------------------------------ car placement
func place_car_on_road(r: Dictionary, idx: int) -> void:
	var p: PackedVector3Array = r.p
	var span: PackedByteArray = r.span
	idx = clampi(idx, 0, p.size() - 2)
	# avoid spawning inside a tunnel or on a bridge if possible
	var k := 0
	while k < p.size() and span[idx] != 0:
		idx = (idx + 1) % p.size()
		k += 1
	var d: Vector2 = r.dir[idx]
	var f := Vector3(d.x, 0, d.y).normalized()
	car.teleport(p[idx] + Vector3.UP * 1.2, Basis.looking_at(f, Vector3.UP))
	if rig != null:
		rig.snap()


## Swaps to another vehicle right where you are, facing the same way.
func swap_vehicle(spec: Dictionary) -> void:
	var p := car.global_position
	var f := -car.global_basis.z
	f.y = 0.0
	if f.length_squared() < 0.01:
		f = Vector3.FORWARD
	car.set_vehicle(spec)
	var g := WorldData.ground_height(p.x, p.z)
	if not car.in_tunnel and p.y < g + 0.3:
		p.y = g + 0.3
	car.teleport(p + Vector3.UP * 0.9, Basis.looking_at(f.normalized(), Vector3.UP))
	_note_recent(car.spec.id)
	Settings.set_v("vehicle", car.spec.id)
	Settings.save()
	rig.snap()


## Switches vehicle without stopping (the SWAP strip): keeps the spot, heading and speed and plays
## the transform. Not while wrecked or for a vehicle you do not own.
func morph_vehicle(spec: Dictionary) -> bool:
	if spec.id == car.spec.get("id", "") or not Wallet.owns(spec.id) or car.wreck_timer > 0.0 or car.morphing > 0.0:
		return false
	car.morph_to(spec)
	audio.morph()
	rig.kick(9.0)
	_note_recent(car.spec.id)
	Settings.set_v("vehicle", car.spec.id)
	Settings.save()
	return true


## The last few vehicles you drove, newest first (the SWAP strip lists these first).
func _note_recent(id: String) -> void:
	var ids := String(Settings.get_v("recent")).split(",", false)
	var i := ids.find(id)
	if i >= 0:
		ids.remove_at(i)
	ids.insert(0, id)
	if ids.size() > 8:
		ids.resize(8)
	Settings.set_v("recent", ",".join(ids))


## Rights a flipped vehicle where it lies (the reset button), unless it fell off the world.
func flip_upright() -> void:
	var p := car.global_position
	if p.y < -10.0 or not WorldData.in_world(p.x, p.z):
		respawn_on_road()
		return
	var f := -car.global_basis.z
	f.y = 0.0
	if f.length_squared() < 0.02:
		f = car.global_basis.y.cross(Vector3.UP).cross(Vector3.UP)
		f.y = 0.0
	if f.length_squared() < 0.02:
		f = Vector3.FORWARD
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * 6.0, 1)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	var g: float = hit.position.y if not hit.is_empty() else WorldData.ground_height(p.x, p.z)
	car.teleport(Vector3(p.x, g + 1.0, p.z), Basis.looking_at(f.normalized(), Vector3.UP))
	if rig != null:
		rig.snap()


func repair_vehicle() -> void:
	car.repair()
	hud.show_toast("Repaired", 1.5)


func _on_wrecked(what: String) -> void:
	match what:
		"engine":
			hud.show_toast("The engine has died. Tap REPAIR to fix it.", 3.5)
			Settings.buzz(120, 1.0)
		"smoke":
			hud.show_toast("The engine is smoking", 2.0)
		"wheel":
			hud.show_toast("You lost a wheel!", 2.0)
			Settings.buzz(80, 0.9)


func respawn_on_road() -> void:
	var nr := WorldData.nearest_road(car.global_position)
	if not nr.is_empty():
		place_car_on_road(nr[0], nr[1])
	var towed := Car.load_fuel() < 0.1
	if towed:
		Car.add_fuel(0.1 - Car.fuel)   # the tow truck leaves a splash in the tank
	if hud != null:
		hud.show_toast("Towed back to the road with a splash of fuel" if towed else "Back on the road", 1.8 if towed else 1.5)


func travel_to(pl: Dictionary) -> void:
	var nr := WorldData.nearest_road(Vector3(pl.x, 0, pl.z))
	if not nr.is_empty():
		place_car_on_road(nr[0], nr[1])
	hud.show_toast(pl.name, 2.0)


func found_count() -> int:
	return found.size()


func is_found(place_name: String) -> bool:
	return found.has(place_name)


# ------------------------------------------------------------------------------ checks
func _check_discoveries(dt: float) -> void:
	_discover_timer -= dt
	if _discover_timer > 0.0:
		return
	_discover_timer = 0.4
	var cp := car.global_position
	var tube = WorldData.tube_at(cp)
	for pl in WorldData.places:
		if found.has(pl.name):
			continue
		var hit := false
		var dist := Vector2(cp.x - pl.x, cp.z - pl.z).length()
		match pl.kind:
			"Tunnel": hit = tube != null and tube.name == "Frostpeak Tunnel"
			"CrystalCave": hit = tube != null and tube.style == "Crystal"
			"IceCave": hit = tube != null and tube.style == "Ice"
			"Mine": hit = (tube != null and tube.style == "Mine") or dist < 22.0
			_: hit = dist < pl.radius * 0.8 and absf(cp.y - pl.ground) < 60.0
		if not hit:
			continue
		found[pl.name] = true
		Settings.set_discovered(pl.name)
		hud.show_discovery(pl, found.size(), WorldData.places.size())
		audio.chime()
		Settings.buzz(60, 0.7)


func _check_stuck(dt: float) -> void:
	var p := car.global_position
	var flipped := car.global_basis.y.y < 0.3
	var slow := car.speed_kmh() < 3.0
	_stuck_timer = _stuck_timer + dt if flipped and slow else 0.0
	hud.set_reset_hint(_stuck_timer > 1.2 or p.y < -10.0)
	if p.y < -35.0 or not WorldData.in_world(p.x, p.z, -60.0):
		respawn_on_road()
	var wl := WorldData.water_level_at(p.x, p.z)
	var lake = WorldData.lake_at(p.x, p.z, 4.0)
	var ice: bool = lake != null and lake.frozen
	var under := not ice and p.y < wl - 1.4
	_underwater_timer = _underwater_timer + dt if under else 0.0
	if _underwater_timer > 2.5:
		_underwater_timer = 0.0
		respawn_on_road()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		CrashTrace.mark("ok")
		_beat = 3.0
		if sky != null:
			Settings.set_time(sky.time_of_day)
		Settings.save()
