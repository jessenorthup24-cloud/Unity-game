extends SceneTree
## Dev tool: boots the game, swaps through every vehicle, drives each a little and saves
## a 3/4 view and a chase view.  xvfb-run godot --path . --script res://tools/garage_shot.gd -- <outdir> [ids...]

var out := "/tmp/garage"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go(args.slice(1))


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame


func save(name: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")


func go(ids: Array) -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	var g := Game.inst
	g.hud.visible = false
	var upd := root.get_node_or_null("Updater")
	if upd != null:
		upd.visible = false
	var night := ids.has("night")
	if night:
		g.sky.set_time(22.0)
		g.sky.set_process(false)
	for spec in VehicleCatalog.LIST:
		if ids.size() > 0 and not ids.has(spec.id):
			continue
		g.car.set_vehicle(spec)
		g.place_car_on_road(WorldData.roads[0], 14)
		g.rig.snap()
		await wait(1.6)
		var c := g.car
		print("lamp %s" % c.head_light.position)
		print("%s: pos=%s wheels=%d up=%.2f com=%s mounts=%s r=%s" % [spec.id, c.global_position, c.wheels_down, c.global_basis.y.y, c.center_of_mass, c.mounts, c.radius])
		g.rig.set_process(false)
		var cp := c.global_transform * Vector3(c.size.x * 1.6 + 2.0, 1.4, c.front_z * 1.2 - 2.5)
		g.rig.global_position = cp
		g.rig.look_at(c.global_position + Vector3.UP * c.size.y * 0.45)
		g.rig.fov = 50.0
		await save(spec.id + "_a")
		# steer hard left at a stop and look from above: only one set of front wheels may show
		key(KEY_A, true)
		await wait(0.7)
		g.rig.global_position = c.global_position + Vector3.UP * (c.size.z * 1.5 + 2.0) + c.global_basis.z * 0.01
		g.rig.look_at(c.global_position, -c.global_basis.z)
		await save(spec.id + "_steer")
		key(KEY_A, false)
		g.rig.set_process(true)
		key(KEY_W, true)
		key(KEY_A, true)
		await wait(2.5)
		key(KEY_A, false)
		await save(spec.id + "_b")
		print("   after drive: speed=%.1f km/h wheels=%d up=%.2f lean=%.2f" % [c.speed_kmh(), c.wheels_down, c.global_basis.y.y, c.lean])
		key(KEY_W, false)
		key(KEY_S, true)
		await wait(1.0)
		key(KEY_S, false)
	quit()
