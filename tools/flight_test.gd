extends SceneTree
## Dev tool: flies each plane over a flat test pad and reports take-off, cruise, turns, stalls,
## loops, landings and the world-edge turn-back.
## godot --headless --fixed-fps 60 --path . --script res://tools/flight_test.gd -- [ids,...]

var root3: Node3D
var car: Car
var pad_y := 100.0


func _initialize() -> void:
	go()


func phys(n: int) -> void:
	for i in n:
		await physics_frame


func reset_in() -> void:
	car.repair()
	car.throttle_in = 0.0
	car.brake_in = 0.0
	car.steer_in = 0.0
	car.handbrake_in = false


func on_ground(yaw := 0.0) -> void:
	reset_in()
	car.teleport(Vector3(0, pad_y + 0.3, 0), Basis(Vector3.UP, yaw))
	await phys(90)


func in_air(v: float, alt: float, yaw := 0.0, pos := Vector3.ZERO) -> void:
	reset_in()
	var b := Basis(Vector3.UP, yaw)
	car.teleport(Vector3(pos.x, pad_y + alt, pos.z), b)
	car.linear_velocity = -b.z * v
	await phys(1)


func alt() -> float:
	return car.global_position.y - pad_y


func pitch_deg() -> float:
	return rad_to_deg(asin(clampf(-car.global_basis.z.y, -1.0, 1.0)))


func test_takeoff() -> String:
	await on_ground()
	var stall: float = car.spec.stall
	var t := 0.0
	var lift_t := -1.0
	var lift_d := 0.0
	var start := car.global_position
	var max_hit := 0.0
	car.throttle_in = 1.0
	while t < 40.0:
		await phys(1)
		t += 1.0 / 60.0
		car.handbrake_in = car.speed > stall * 0.85 and t < 30.0 and alt() < 25.0
		if lift_t < 0.0 and car.wheels_down == 0 and car.air_time > 0.5:
			lift_t = t
			lift_d = (car.global_position - start).length()
		if lift_t > 0.0 and t > lift_t + 12.0:
			break
	return "take-off: off the ground at %.1f s after %.0f m, 12 s later %.0f m up at %.0f km/h, pitch %.0f deg" % [lift_t, lift_d, alt(), car.speed_kmh(), pitch_deg()]


func test_cruise() -> String:
	var v: float = car.top_speed * 0.8
	await in_air(v, 120.0)
	var a0 := alt()
	car.throttle_in = 0.75
	await phys(600)
	return "cruise %.0f km/h, 3/4 throttle, hands off, 10 s: alt %+.0f m, now %.0f km/h, pitch %.0f deg" % [v * 3.6, alt() - a0, car.speed_kmh(), pitch_deg()]


func test_turn() -> String:
	var v: float = car.top_speed * 0.8
	await in_air(v, 120.0)
	var a0 := alt()
	car.throttle_in = 1.0
	car.steer_in = 1.0
	var yaw0 := car.global_basis.get_euler().y
	var turned := 0.0
	var last := yaw0
	for i in 600:
		await phys(1)
		var y := car.global_basis.get_euler().y
		turned += angle_difference(last, y)
		last = y
	var bank := rad_to_deg(-asin(car.global_basis.x.y))
	return "full right turn 10 s: turned %.0f deg (- = right), bank %.0f, alt %+.0f m, %.0f km/h" % [rad_to_deg(turned), bank, alt() - a0, car.speed_kmh()]


func test_stall() -> String:
	var stall: float = car.spec.stall
	await in_air(stall * 0.9, 200.0)
	car.handbrake_in = true
	await phys(60)
	car.handbrake_in = false
	var min_p := 90.0
	var a0 := alt()
	for i in 600:
		await phys(1)
		min_p = minf(min_p, pitch_deg())
	return "stall, hands off: nose down to %.0f deg, 10 s later alt %+.0f m at %.0f km/h, pitch %.0f" % [min_p, alt() - a0, car.speed_kmh(), pitch_deg()]


func test_loop() -> String:
	await in_air(car.top_speed * 0.9, 150.0)
	car.throttle_in = 1.0
	car.handbrake_in = true
	var turned := 0.0
	var last := pitch_deg()
	var last_fwd := -car.global_basis.z
	var min_alt := 1e9
	var max_alt := -1e9
	for i in 900:
		await phys(1)
		var f := -car.global_basis.z
		turned += rad_to_deg(last_fwd.angle_to(f))
		last_fwd = f
		min_alt = minf(min_alt, alt())
		max_alt = maxf(max_alt, alt())
		if turned >= 360.0:
			break
	car.handbrake_in = false
	return "loop (hold UP): turned %.0f deg, alt %.0f..%.0f m, %.0f km/h at the end" % [turned, min_alt, max_alt, car.speed_kmh()]


func test_landing() -> String:
	var stall: float = car.spec.stall
	await in_air(stall * 1.4, 30.0)
	var hit := [0.0]
	var cb := func(s: float) -> void: hit[0] = maxf(hit[0], s)
	car.impact.connect(cb)
	var touch_v := -1.0
	var sink := 0.0
	for i in 2400:
		await phys(1)
		# a simple pilot: throttle holds 1.3x stall, the stick holds the glide path, flare low down
		var vs := car.linear_velocity.y
		var v := -car.linear_velocity.dot(car.global_basis.z)
		var target := -2.5 if alt() > 5.0 else -0.7
		if touch_v < 0.0:
			car.throttle_in = clampf((stall * 1.3 - v) * 0.3 + 0.3, 0.0, 1.0)
			car.handbrake_in = vs < target - 0.3
			car.brake_in = 1.0 if vs > target + 0.5 else 0.0
		if OS.has_environment("TRACE") and touch_v > 0.0 and i % 10 == 0:
			print("    v %.0f alt %.2f pitch %.0f roll %.0f down %d comp %s hit %.1f" % [car.speed_kmh(), alt(), pitch_deg(), rad_to_deg(-asin(car.global_basis.x.y)), car.wheels_down, str(car.compression), hit[0]])
		if car.wheels_down > 0:
			if touch_v < 0.0:
				touch_v = car.speed_kmh()
				sink = vs
			car.throttle_in = 0.0
			car.handbrake_in = false
			car.brake_in = 1.0 if car.wheels_down >= 3 else 0.0
			if car.speed_kmh() < 2.0:
				break
	car.impact.disconnect(cb)
	var dmg := car.damage.engine if car.damage != null else 1.0
	return "landing: touched down at %.0f km/h (sink %.1f m/s), hardest hit %.1f, engine %.2f, stopped %s, upright %.2f" % [touch_v, sink, hit[0], dmg, str(car.speed_kmh() < 2.0), car.global_basis.y.y]


func test_inverted() -> String:
	await in_air(car.top_speed * 0.8, 150.0)
	car.global_basis = Basis(Vector3.FORWARD, PI)
	car.linear_velocity = Vector3.FORWARD * car.top_speed * 0.8
	car.throttle_in = 0.7
	await phys(300)
	return "inverted, hands off 5 s: up %.2f, alt %.0f m, pitch %.0f" % [car.global_basis.y.y, alt(), pitch_deg()]


func test_edge() -> String:
	await in_air(car.top_speed * 0.95, 150.0, -PI * 0.5, Vector3(300, 0, 100))   # heading +x
	car.throttle_in = 1.0
	var max_x := 0.0
	var turned := false
	for i in 1800:
		await phys(1)
		max_x = maxf(max_x, absf(car.global_position.x))
		turned = turned or car.edge_turn
	return "edge: furthest x %.0f (world half %.0f, respawn past %.0f), autopilot %s, now heading x %.2f, alt %.0f" % [max_x, WorldData.half, WorldData.half + 60.0, str(turned), -car.global_basis.z.x, alt()]


func test_taxi() -> String:
	await on_ground()
	car.throttle_in = 0.35
	await phys(240)
	car.steer_in = 1.0
	var dy := 0.0
	var last := car.global_basis.get_euler().y
	for i in 300:
		await phys(1)
		var y := car.global_basis.get_euler().y
		dy += rad_to_deg(angle_difference(last, y))
		last = y
	car.throttle_in = 0.0
	car.steer_in = 0.0
	car.brake_in = 1.0
	await phys(180)
	car.brake_in = 1.0
	await phys(120)
	var p0 := car.global_position
	await phys(120)
	var back := (car.global_position - p0).dot(car.global_basis.z)
	return "taxi: %.0f km/h, turned %.0f deg in 5 s on full lock, BRAKE at rest backs %.2f m in 2 s, up %.2f" % [car.speed_kmh(), dy, back, car.global_basis.y.y]


func go() -> void:
	await process_frame
	root3 = Node3D.new()
	root.add_child(root3)
	var sb := StaticBody3D.new()
	sb.set_meta("surface", "Asphalt")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6000, 2, 6000)
	cs.shape = bs
	sb.add_child(cs)
	sb.position = Vector3(0, pad_y - 1.0, 0)
	root3.add_child(sb)
	Car._ceiling = pad_y + 420.0
	Car.fuel = 1.0   # a full tank whatever the saved settings say
	car = Car.new()
	car.spec = VehicleCatalog.LIST[0]
	root3.add_child(car)
	var args := OS.get_cmdline_user_args()
	var ids: Array = []
	if args.size() > 0:
		ids = Array(args[0].split(","))
	else:
		for v in VehicleCatalog.LIST:
			if v.kind == "plane":
				ids.append(v.id)
	for id in ids:
		car.set_vehicle(VehicleCatalog.get_spec(id))
		await phys(2)
		print("== ", id, " mass ", car.mass, " mounts ", car.mounts, " com ", car.center_of_mass)
		for t in ["takeoff", "cruise", "turn", "stall", "loop", "inverted", "landing", "edge", "taxi"]:
			print("  ", await call("test_" + t))
	quit()
