extends SceneTree
## Dev tool: boots the real game and drives the car from set spots, to check that you can get
## out of caves, up kerbs and across junctions. Each run teleports the car, holds the throttle
## (and an optional steer) and reports how far it got toward a target point.
## godot --headless --fixed-fps 60 --path . --script res://tools/route_test.gd -- name=x,z,tx,tz,secs[,y[,steer]] ...
## (Godot coords; y is where to look down from for the ground, default 400)

var results := []


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	Settings.set_v("vehicle", "classic")
	Settings.set_v("safe", false)
	go()


func wait_phys(sec: float) -> void:
	var n := int(sec * 60.0)
	for i in n:
		await physics_frame


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	var g = Game.inst
	g.hud.set_process(false)   # the HUD would overwrite the inputs every frame
	var space: PhysicsDirectSpaceState3D = g.car.get_world_3d().direct_space_state
	var fails := 0
	for a in OS.get_cmdline_user_args():
		if not String(a).contains("="):
			continue
		var parts := String(a).split("=")
		var v := parts[1].split_floats(",")
		if parts[0].begins_with("prof"):
			_profile(space, g, v)
			continue
		var from_y: float = v[5] if v.size() > 5 else 400.0
		var steer: float = v[6] if v.size() > 6 else 0.0
		var q := PhysicsRayQueryParameters3D.create(Vector3(v[0], from_y, v[1]), Vector3(v[0], -50, v[1]))
		q.exclude = [g.car.get_rid()]
		var hit := space.intersect_ray(q)
		var y: float = hit.position.y if not hit.is_empty() else WorldData.ground_height(v[0], v[1])
		var target := Vector3(v[2], 0, v[3])
		var start := Vector3(v[0], y + 0.9, v[1])
		var f := Vector3(target.x - start.x, 0, target.z - start.z).normalized()
		g.car.teleport(start, Basis.looking_at(f, Vector3.UP))
		if g.car.damage != null:
			g.car.repair()
		await wait_phys(1.0)
		g.car.throttle_in = 1.0
		g.car.steer_in = steer
		var d0 := Vector2(start.x - target.x, start.z - target.z).length()
		var best := d0
		var t := 0.0
		var secs: float = v[4]
		while t < secs:
			await wait_phys(0.25)
			t += 0.25
			var p: Vector3 = g.car.global_position
			best = minf(best, Vector2(p.x - target.x, p.z - target.z).length())
			if best < 2.0:
				break
		g.car.throttle_in = 0.0
		g.car.steer_in = 0.0
		var p2: Vector3 = g.car.global_position
		var ok := best < 3.0
		if not ok:
			fails += 1
		var line := "%s %s: start %.1f m from target, closest %.1f m, end (%.1f, %.1f, %.1f) speed %.0f km/h wheels %d coins %d" % [
			"PASS" if ok else "FAIL", parts[0], d0, best, p2.x, p2.y, p2.z, g.car.speed_kmh(), g.car.wheels_down, Wallet.coins()]
		print(line)
		results.append(line)
	print("route_test: %d of %d failed" % [fails, results.size()])
	quit(1 if fails > 0 else 0)


## prof=x,z,tx,tz[,from_y]: ground under a line (3 lanes, 1 m apart), printing every step over 8 cm
func _profile(space: PhysicsDirectSpaceState3D, g, v: PackedFloat64Array) -> void:
	var a := Vector2(v[0], v[1])
	var b := Vector2(v[2], v[3])
	var from_y: float = v[4] if v.size() > 4 else 400.0
	var d := (b - a).normalized()
	var side := Vector2(-d.y, d.x)
	var n := int(a.distance_to(b) / 0.1)
	for lane in [-1.0, 0.0, 1.0]:
		var prev := NAN
		var worst := 0.0
		var out := ""
		for i in n + 1:
			var p: Vector2 = a + d * (i * 0.1) + side * lane
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, from_y, p.y), Vector3(p.x, -50, p.y))
			q.exclude = [g.car.get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var y: float = hit.position.y
			if not is_nan(prev) and absf(y - prev) > 0.08:
				out += " [%.1f m: %.2f%+.2f %s]" % [i * 0.1, prev, y - prev, String(hit.collider.get_path()).replace("/root/Main/", "")]
				worst = maxf(worst, absf(y - prev))
			prev = y
		print("profile lane %+.0f: worst step %.2f m%s" % [lane, worst, out])
