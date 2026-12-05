extends SceneTree
## Dev tool: boots the game, crashes a vehicle into a wall and a post, rolls it, and saves views
## of the damage (day and night).
## xvfb-run godot --path . --script res://tools/damage_shot.gd -- <outdir> [ids...]

var out := "/tmp/damage"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	go(args.slice(1))


func wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame


func save(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")


func wall(at: Vector3, basis: Basis, sz: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	sb.add_child(mi)
	Game.inst.add_child(sb)
	sb.global_transform = Transform3D(basis, at)
	return sb


func look(c: Car, local_cam: Vector3, name: String) -> void:
	var g := Game.inst
	g.rig.set_process(false)
	g.rig.global_position = c.global_transform * local_cam
	g.rig.look_at(c.global_position + Vector3.UP * c.size.y * 0.4)
	g.rig.fov = 45.0
	await save(name)
	g.rig.set_process(true)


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
	g.sky.set_time(15.0)
	g.sky.set_process(false)
	if ids.is_empty():
		ids = ["classic", "pickup", "sports"]
	for id in ids:
		var spec := VehicleCatalog.get_spec(id)
		g.car.set_vehicle(spec)
		g.place_car_on_road(WorldData.roads[0], 14)
		g.rig.snap()
		await wait(1.0)
		var c := g.car
		var b := c.global_basis
		var fwd := -b.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		# head-on into a wall at ~55 km/h
		var w := wall(c.global_position + fwd * 16.0 + Vector3.UP * 1.0, Basis.looking_at(fwd, Vector3.UP), Vector3(6, 3, 0.8))
		c.linear_velocity = fwd * 15.0
		await wait(2.0)
		w.queue_free()
		var d := c.damage
		print("%s after wall: engine %.2f bumpers %s wheels %s" % [id, d.engine, d.bumper_off, d.wheel_off])
		await look(c, Vector3(c.size.x * 1.3 + 1.0, 1.6, c.front_z - 3.0), id + "_1_front")
		# a post along the right side at ~50 km/h
		g.place_car_on_road(WorldData.roads[0], 14)
		await wait(0.6)
		b = c.global_basis
		fwd = -b.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP)
		var post := wall(c.global_position + fwd * 14.0 + right * (c.size.x * 0.42) + Vector3.UP * 1.0, Basis.looking_at(fwd, Vector3.UP), Vector3(0.5, 2.5, 0.5))
		c.linear_velocity = fwd * 14.0
		await wait(2.0)
		post.queue_free()
		print("%s after post: engine %.2f bumpers %s wheels %s hp %s" % [id, d.engine, d.bumper_off, d.wheel_off, d.wheel_hp])
		await look(c, Vector3(c.size.x * 1.4 + 2.0, 1.4, 0.5), id + "_2_side")
		await look(c, Vector3(-c.size.x * 0.6, 1.8, c.front_z - 4.0), id + "_3_nose")
		# roll it: launch sideways off a ramp-like kick
		c.linear_velocity = right * 9.0 + Vector3.UP * 3.0
		c.angular_velocity = fwd * 6.0
		await wait(3.0)
		print("%s after roll: up %.2f scrape %.2f" % [id, c.global_basis.y.y, c.scraping])
		await look(c, Vector3(c.size.x * 1.4 + 2.5, 2.2, c.front_z - 2.0), id + "_4_rolled")
		g.flip_upright()
		await wait(1.0)
		await look(c, Vector3(-c.size.x * 1.4 - 2.0, 1.4, 1.0), id + "_5_left")
		g.sky.set_time(22.5)
		await wait(0.5)
		await look(c, Vector3(0.3, 1.5, c.front_z - 7.0), id + "_6_night")
		g.sky.set_time(15.0)
		g.repair_vehicle()
		await wait(0.5)
	quit()
