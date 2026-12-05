extends SceneTree
## Dev tool: what a phone player does while waiting: drag the camera around the car (touch
## drags on empty screen space) for a long time, parked and while driving, in every vehicle.
## xvfb-run godot --path . --script res://tools/orbit_test.gd -- <seconds per vehicle> [ids...]

var per := 20.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		per = float(args[0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go(args.slice(1))


func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)


func drag(i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	Input.parse_input_event(e)


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func go(ids: Array) -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	var g := Game.inst
	var ws := Vector2(DisplayServer.window_get_size())
	var center := ws * Vector2(0.5, 0.45)
	var list := VehicleCatalog.LIST if ids.is_empty() else VehicleCatalog.LIST.filter(func(v) -> bool: return ids.has(v.id))
	for spec in list:
		g.swap_vehicle(spec)
		for phase in 2:
			if phase == 1:
				key(KEY_W, true)
			var t0 := Time.get_ticks_msec()
			var p := center
			touch(3, p, true)
			var n := 0
			while Time.get_ticks_msec() - t0 < per * 1000.0:
				var rel := Vector2(randf_range(-60, 60), randf_range(-40, 40))
				if n % 90 < 45:
					rel.x = 70.0 if n % 180 < 90 else -70.0
				p = (p + rel).clamp(ws * 0.2, ws * 0.8)
				drag(3, p, rel)
				n += 1
				await process_frame
			touch(3, p, false)
			key(KEY_W, false)
			print("%s phase %d ok: frames=%d pos=%s yaw=%.0f pitch=%.0f fps=%d" % [spec.id, phase, n, g.car.global_position.round(),
				g.rig._yaw_off, g.rig._pitch_off, Engine.get_frames_per_second()])
	print("ORBIT TEST DONE")
	quit()
