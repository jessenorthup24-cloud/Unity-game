extends SceneTree
## Dev tool: boots the real game, drives the car with simulated keys and saves screenshots.
## xvfb-run godot --path . --script res://tools/playtest.gd -- <outdir>

var out := "/tmp/play"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go()


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)


func shot(name: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	var g = Game.inst
	print("shot %s  t=%d pos=%s speed=%.1f km/h wheels=%d surf=%d area=%s" % [name, Time.get_ticks_msec(), g.car.global_position, g.car.speed_kmh(), g.car.wheels_down, g.car.main_surface, WorldData.area_name(g.car.global_position)])


func wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	print("ready at ", Time.get_ticks_msec())
	await wait(1.0)
	await shot("01_spawn")
	key(KEY_W, true)
	await wait(4.0)
	await shot("02_driving")
	key(KEY_D, true)
	await wait(1.5)
	key(KEY_D, false)
	await wait(2.0)
	await shot("03_turn")
	key(KEY_W, false)
	key(KEY_SPACE, true)
	key(KEY_A, true)
	await wait(1.0)
	await shot("04_drift")
	key(KEY_SPACE, false)
	key(KEY_A, false)
	# touch: tap the menu button (top-right) and screenshot
	# window pixels: the menu button sits 70 reference px from the top-right corner
	var ws := Vector2(DisplayServer.window_get_size())
	var k := ws.y / 1080.0
	touch(0, Vector2(ws.x - 70 * k, 70 * k), true)
	touch(0, Vector2(ws.x - 70 * k, 70 * k), false)
	await wait(0.5)
	await shot("05_menu")
	print("menu open: ", Game.inst.hud.menu_open)
	Game.inst.hud.close_overlays()
	Game.inst.hud.open_map()
	await wait(0.3)
	await shot("06_map")
	Game.inst.hud.close_overlays()
	Game.inst.sky.set_time(21.5)
	key(KEY_S, true)
	await wait(3.0)
	key(KEY_S, false)
	await wait(1.0)
	print("lights_on ", Game.inst.car.lights_on, " head ", Game.inst.car.head_light.visible, " beams ", Game.inst.car.beams.visible, " night ", Game.inst.sky.night)
	await shot("07_night")
	Game.inst.travel_to(WorldData.places[3])
	Game.inst.sky.set_time(12.0)
	await wait(2.0)
	await shot("08_travel")
	quit()
