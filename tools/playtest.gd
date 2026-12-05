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
	Settings.set_v("vehicle", "classic")
	Settings.save()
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
	# garage: open it with the top button, tap the sport bike card, ride off
	var g = Game.inst
	var gb: Control = g.hud.garage_btn
	var kk := Vector2(DisplayServer.window_get_size()).y / 1080.0
	var ctr := gb.get_global_rect().get_center() * kk
	touch(1, ctr, true)
	touch(1, ctr, false)
	await wait(0.4)
	await shot("09_garage")
	print("garage open: ", g.hud.garage_open)
	var card: Control = g.hud.garage_cards["sportbike"]
	var cc := card.get_global_rect().get_center() * kk
	touch(2, cc, true)
	touch(2, cc, false)
	await wait(1.5)
	print("now driving ", g.car.spec.id, " saved ", Settings.get_v("vehicle"))
	key(KEY_W, true)
	await wait(2.0)
	key(KEY_D, true)
	await wait(1.2)
	await shot("10_bike_turn")
	key(KEY_D, false)
	await wait(1.5)
	await shot("11_bike_chase")
	key(KEY_W, false)
	g.swap_vehicle(VehicleCatalog.get_spec("monster"))
	g.sky.set_time(21.0)
	await wait(1.5)
	key(KEY_W, true)
	await wait(2.0)
	await shot("12_monster_night")
	key(KEY_W, false)
	quit()
