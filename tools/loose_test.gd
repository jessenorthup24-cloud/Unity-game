extends SceneTree
## Dev tool: drives into loose objects of the real island (rocks of a few sizes, fences, hay) and
## reports how far they moved and what happened to the car; saves before/after views.
## xvfb-run godot --path . --script res://tools/loose_test.gd -- <outdir>

var out := "/tmp/loose"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go()


func wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame


func save(name: String) -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")


func find(lp: LooseProps, want: String, lo: float, hi: float, skip: int) -> int:
	var n := 0
	for o in lp.obj_id.size():
		var id: String = lp.ids[lp.obj_id[o]]
		if not id.contains(want):
			continue
		var m := lp.obj_mass[o]
		if m < lo or m > hi:
			continue
		var p := lp.obj_xf[o].origin
		# reachable: fairly flat run-up, no water
		var ok := true
		for k in 6:
			var q := p + Vector3(-k * 5.0, 0, 0)
			if absf(WorldData.ground_height(q.x, q.z) - p.y) > 2.0 + k * 0.6 or WorldData.water_level_at(q.x, q.z) > WorldData.ground_height(q.x, q.z) - 0.3:
				ok = false
		if not ok:
			continue
		if n == skip:
			return o
		n += 1
	return -1


func ram(g: Game, o: int, v: float, name: String) -> void:
	var lp := g.loose
	var start := lp.obj_xf[o].origin
	var id: String = lp.ids[lp.obj_id[o]]
	var from := start + Vector3(-30.0, 0, 0)
	from.y = WorldData.ground_height(from.x, from.z) + 1.0
	g.car.repair()
	g.car.teleport(from, Basis.looking_at(Vector3(1, 0, 0), Vector3.UP))
	g.rig.snap()
	await wait(1.2)
	var rb: RigidBody3D = lp.active.get(o)
	print("%s: %s %.0f kg active=%s frozen=%s" % [name, id, lp.obj_mass[o], rb != null, rb.freeze if rb != null else false])
	g.rig.set_process(false)
	g.rig.global_position = start + Vector3(-5, 2.5, 6)
	g.rig.look_at(start + Vector3(-3, 0.5, 0))
	await save(name + "_a")
	g.rig.set_process(true)
	var aim := (start - g.car.global_position)
	aim.y = 0.0
	g.car.linear_velocity = aim.normalized() * v
	var flipped := false
	var closest := 99.0
	var t := 0.0
	while t < 3.5:
		var dt := 1.0 / 60.0
		await physics_frame
		t += dt
		g.car.throttle_in = 0.6 if t < 1.0 else 0.0
		if g.car.global_basis.y.y < 0.3:
			flipped = true
		closest = minf(closest, g.car.global_position.distance_to(start))
	var moved := 0.0
	rb = lp.active.get(o)
	if rb != null:
		moved = rb.global_position.distance_to(start)
	print("   rock moved %.1f m (car passed within %.1f m)  car %.0f km/h up %.2f%s engine %.2f wheels %s" % [moved, closest, g.car.speed_kmh(), g.car.global_basis.y.y, " FLIPPED" if flipped else "", g.car.damage.engine, g.car.damage.wheel_off])
	g.rig.set_process(false)
	g.rig.global_position = start + Vector3(-5, 2.5, 6)
	g.rig.look_at(start + Vector3(-1, 0.5, 0))
	await save(name + "_b")
	g.rig.set_process(true)


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	var g := Game.inst
	g.hud.visible = false
	g.sky.set_time(14.0)
	g.sky.set_process(false)
	var lp := g.loose
	g.car.set_vehicle(VehicleCatalog.get_spec("classic"))
	for c in [["rock_brown", 150.0, 900.0, 0, 16.0], ["rock_gray", 900.0, 4000.0, 0, 18.0], ["rock_gray", 4000.0, 25000.0, 1, 20.0], ["snow_rock", 300.0, 3000.0, 3, 18.0], ["fence", 1.0, 100.0, 2, 14.0], ["hay", 100.0, 1000.0, 0, 14.0]]:
		var o := find(lp, c[0], c[1], c[2], c[3])
		if o < 0:
			print("no %s in %.0f..%.0f kg" % [c[0], c[1], c[2]])
			continue
		await ram(g, o, c[4], "%s_%d" % [c[0], int(c[1])])
	print("active bodies %d" % lp.count_active())
	quit()
