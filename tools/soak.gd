extends SceneTree
## Dev tool: boots the game, drives in circles for a while and prints memory / object monitors
## every few seconds so leaks or runaway growth show up.
## xvfb-run godot --path . --script res://tools/soak.gd -- <seconds>

var seconds := 90.0
var vehicle := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		seconds = float(args[0])
	if args.size() > 1:
		vehicle = args[1]
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go()


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func report(tag: String) -> void:
	var g = Game.inst
	print("%s t=%5.1f fps=%3d static=%5.1fMB vid=%6.1fMB tex=%6.1fMB buf=%6.1fMB obj=%d res=%d nodes=%d orphans=%d draws=%d prims=%d pos=%s" % [
		tag, Time.get_ticks_msec() / 1000.0, Engine.get_frames_per_second(),
		OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		g.car.global_position.round() if g != null and g.car != null else Vector3.ZERO])
	if g != null and g.car != null:
		print("      %s up=%.2f wheels=%d speed=%.0f km/h lean=%.2f surf=%d" % [g.car.spec.id, g.car.global_basis.y.y, g.car.wheels_down, g.car.speed_kmh(), g.car.lean, g.car.main_surface])


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	if vehicle != "":
		Game.inst.swap_vehicle(VehicleCatalog.get_spec(vehicle))
	report("ready")
	key(KEY_W, true)
	var start := Time.get_ticks_msec()
	var last := 0
	var steer := 0
	while Time.get_ticks_msec() - start < seconds * 1000.0:
		await process_frame
		var el := (Time.get_ticks_msec() - start) / 1000
		if el != last and el % 5 == 0:
			last = el
			report("soak")
			# weave left and right, with a drift now and then
			key(KEY_A, false)
			key(KEY_D, false)
			key(KEY_SPACE, false)
			steer = (steer + 1) % 4
			if steer == 1:
				key(KEY_A, true)
			elif steer == 3:
				key(KEY_D, true)
				key(KEY_SPACE, true)
	report("done")
	quit()
