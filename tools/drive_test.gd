extends SceneTree
## Dev tool: measures how each vehicle drives on a flat test pad, and what crashes do to it.
## godot --headless --fixed-fps 60 --path . --script res://tools/drive_test.gd -- [ids,...] [tests]
## tests: accel,brake,corner,step,crash,rock,side (default all)

var root3: Node3D
var car: Car
var pad_y := 100.0
var peak := 0.0


func _initialize() -> void:
	go()


func _make_pad() -> void:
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
	Car.fuel = 1.0   # a full tank whatever the saved settings say
	car = Car.new()
	root3.add_child(car)


func phys(n: int) -> void:
	for i in n:
		await physics_frame


func place(v: float, yaw := 0.0) -> void:
	car.throttle_in = 0.0
	car.brake_in = 0.0
	car.steer_in = 0.0
	car.handbrake_in = false
	var b := Basis(Vector3.UP, yaw)
	car.teleport(Vector3(0, pad_y + 0.25, 0), b)
	await phys(40)
	car.linear_velocity = -b.z * v
	car._steer_smooth = 0.0
	await phys(1)


func roll_deg() -> float:
	return rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))


func test_accel() -> String:
	await place(0.0)
	car.throttle_in = 1.0
	var t := 0.0
	var t100 := -1.0
	var t60 := -1.0
	while t < 40.0:
		await phys(1)
		t += 1.0 / 60.0
		if t60 < 0 and car.speed_kmh() >= 60.0:
			t60 = t
		if t100 < 0 and car.speed_kmh() >= 100.0:
			t100 = t
	return "0-60 %.1fs  0-100 %.1fs  top(40s) %.0f km/h" % [t60, t100, car.speed_kmh()]


## Floor it mid-corner: how far the tail steps out and whether the car spins.
func test_power(v: float, steer: float) -> String:
	await place(v)
	car.steer_in = steer
	car.throttle_in = 1.0
	var yaw0 := car.global_basis.get_euler().y
	var max_beta := 0.0
	var turned := 0.0
	var last := yaw0
	var tc_t := 0.0
	var t := 0.0
	while t < 4.0:
		await phys(1)
		t += 1.0 / 60.0
		var vel := car.linear_velocity
		if vel.length() > 2.0:
			max_beta = maxf(max_beta, absf(rad_to_deg(atan2(vel.dot(car.global_basis.x), absf(car.speed)))))
		var y := car.global_basis.get_euler().y
		turned += absf(angle_difference(last, y))
		last = y
		if car.tc_active > 0.0:
			tc_t += 1.0 / 60.0
	car.throttle_in = 0.0
	car.steer_in = 0.0
	return "power-on %.0f km/h steer %.1f: max slide %.0f deg, turned %.0f deg in 4 s%s, end %.0f km/h, TC busy %.1f s" % [v * 3.6, steer, max_beta, rad_to_deg(turned), " SPUN" if max_beta > 70.0 else "", car.speed_kmh(), tc_t]


## Floor it mid-corner like a driver who catches the slide: counter-steer as the tail comes
## round, lift if it gets past 45 degrees.
func test_catch(v: float, steer: float) -> String:
	await place(v)
	car.steer_in = steer
	car.throttle_in = 1.0
	var max_beta := 0.0
	var sum_beta := 0.0
	var n := 0
	var t := 0.0
	while t < 5.0:
		await phys(1)
		t += 1.0 / 60.0
		var vel := car.linear_velocity
		var beta := rad_to_deg(atan2(vel.dot(car.global_basis.x), maxf(absf(car.speed), 0.1))) if vel.length() > 2.0 else 0.0
		max_beta = maxf(max_beta, absf(beta))
		if t > 1.0:
			sum_beta += absf(beta)
			n += 1
		car.steer_in = clampf(beta / 14.0, -1.0, 1.0) if absf(beta) > 6.0 else steer
		car.throttle_in = 0.0 if absf(beta) > 45.0 else 1.0
	car.throttle_in = 0.0
	car.steer_in = 0.0
	return "catch %.0f km/h steer %.1f: max slide %.0f deg, avg slide %.0f deg%s, end %.0f km/h" % [v * 3.6, steer, max_beta, sum_beta / maxf(1, n), " SPUN" if max_beta > 80.0 else "", car.speed_kmh()]


## Standing start, wheel straight: wheelspin and wiggle.
func test_launch() -> String:
	await place(0.0)
	car.throttle_in = 1.0
	var max_beta := 0.0
	var max_rate := 0.0
	var slip := 0.0
	var t := 0.0
	var t60 := -1.0
	while t < 6.0:
		await phys(1)
		t += 1.0 / 60.0
		var vel := car.linear_velocity
		if vel.length() > 2.0:
			max_beta = maxf(max_beta, absf(rad_to_deg(atan2(vel.dot(car.global_basis.x), absf(car.speed)))))
		max_rate = maxf(max_rate, absf(car.angular_velocity.y))
		if t < 2.0:
			slip = maxf(slip, car.slip)
		if t60 < 0.0 and car.speed_kmh() >= 60.0:
			t60 = t
	car.throttle_in = 0.0
	return "launch: 0-60 %.1fs, wheelspin %.2f, max slide %.1f deg, max yaw rate %.2f" % [t60, slip, max_beta, max_rate]


## Full throttle with the wheel let go: a sound car holds its line.
func test_straight() -> String:
	await place(0.0)
	var yaw0 := car.global_basis.get_euler().y
	var p0 := car.global_position
	var fwd0 := -car.global_basis.z
	car.throttle_in = 1.0
	var t := 0.0
	var max_rate := 0.0
	while t < 12.0:
		await phys(1)
		t += 1.0 / 60.0
		max_rate = maxf(max_rate, absf(car.angular_velocity.y))
	car.throttle_in = 0.0
	var d := car.global_position - p0
	var side := d - fwd0 * d.dot(fwd0)
	return "straight 12s at %.0f km/h: heading off %.2f deg, drifted sideways %.2f m over %.0f m, max yaw rate %.3f" % [car.speed_kmh(), rad_to_deg(angle_difference(yaw0, car.global_basis.get_euler().y)), side.length(), d.dot(fwd0), max_rate]


func test_brake() -> String:
	await place(27.78)
	var p0 := car.global_position
	car.brake_in = 1.0
	var pitch := 0.0
	var t := 0.0
	while car.speed > 0.3 and t < 10.0:
		await phys(1)
		t += 1.0 / 60.0
		pitch = minf(pitch, rad_to_deg(asin(clampf(-car.global_basis.z.y, -1.0, 1.0))))
	car.brake_in = 0.0
	return "100-0 %.1f m in %.1fs (dive %.1f deg)" % [car.global_position.distance_to(p0), t, pitch]


func test_corner(v: float, steer: float) -> String:
	await place(v)
	car.steer_in = steer
	var lat := 0.0
	var roll := 0.0
	var flipped := false
	var t := 0.0
	while t < 6.0:
		await phys(1)
		t += 1.0 / 60.0
		# hold speed
		car.throttle_in = clampf((v - car.speed) * 0.5, 0.0, 1.0)
		car.brake_in = clampf((car.speed - v - 1.0) * 0.3, 0.0, 1.0)
		if t > 3.0:
			var yaw := car.angular_velocity.y
			lat = maxf(lat, absf(car.linear_velocity.length() * yaw))
			roll = maxf(roll, absf(roll_deg()))
		if car.global_basis.y.y < 0.3:
			flipped = true
	return "corner %.0f km/h steer %.1f: lat %.2f g, roll %.1f deg, slip %.1f deg%s" % [v * 3.6, steer, lat / 9.81, roll, car.drift_angle, "  FLIPPED" if flipped else ""]


func test_step(v: float) -> String:
	await place(v)
	car.steer_in = 1.0
	var flipped := false
	var maxroll := 0.0
	var t := 0.0
	var lifted := 0
	while t < 2.5:
		await phys(1)
		t += 1.0 / 60.0
		maxroll = maxf(maxroll, absf(roll_deg()))
		if car.wheels_down < 4:
			lifted += 1
		if car.global_basis.y.y < 0.3:
			flipped = true
	car.steer_in = 0.0
	return "step steer at %.0f km/h: max roll %.1f deg, wheels lifted %d frames, spun %.0f deg%s" % [v * 3.6, maxroll, lifted, absf(car.drift_angle), "  FLIPPED" if flipped else ""]


func _wall(pos: Vector3, sz: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	sb.position = pos
	root3.add_child(sb)
	return sb


func _dmg_report() -> String:
	var d := car.damage
	var lamps := ""
	for L in d.lamps:
		lamps += ("%s%s:%s " % ["R" if L.rear else "F", "L" if L.side < 0 else ("R" if L.side > 0 else "C"), "ok" if L.ok else "X"])
	var dent := 0.0
	for part in d.parts:
		for sf in part.surfs:
			var v: PackedVector3Array = sf.verts
			var b: PackedVector3Array = sf.base
			for i in v.size():
				dent = maxf(dent, (v[i] - b[i]).length())
	return "engine %.2f bumpers %s wheels %s hp %s dent %.2f m lamps %s" % [d.engine, str(d.bumper_off), str(d.wheel_off), str(d.wheel_hp.map(func(x): return snappedf(x, 0.01))), dent, lamps]


func test_crash(v: float) -> String:
	car.repair()
	await place(0.0)
	var w := _wall(Vector3(0, pad_y + 1.5, -14.0), Vector3(8, 3, 1))
	car.linear_velocity = -car.global_basis.z * v
	peak = 0.0
	car.impact.connect(_on_impact)
	await phys(120)
	car.impact.disconnect(_on_impact)
	w.queue_free()
	await phys(10)
	return "crash %.0f km/h: peak hit %.1f  %s  debris %d" % [v * 3.6, peak, _dmg_report(), CarDamage.debris.size()]


func _on_impact(s: float) -> void:
	peak = maxf(peak, s)


func test_side(v: float) -> String:
	car.repair()
	await place(0.0)
	# a post that clips the front-left corner
	var w := _wall(Vector3(-car.size.x * 0.45, pad_y + 1.0, -12.0), Vector3(0.5, 2, 0.5))
	car.linear_velocity = -car.global_basis.z * v
	await phys(120)
	w.queue_free()
	await phys(10)
	return "post at %.0f km/h: %s" % [v * 3.6, _dmg_report()]


func test_rock(v: float, kg: float) -> String:
	car.repair()
	await place(0.0)
	var rb := RigidBody3D.new()
	rb.mass = kg
	rb.collision_layer = Car.LOOSE_LAYER
	rb.collision_mask = 1 | 2 | Car.LOOSE_LAYER
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = pow(kg / 1100.0 * 3.0 / (4.0 * PI), 1.0 / 3.0)
	cs.shape = sp
	rb.add_child(cs)
	rb.set_meta("loose", -1)
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.freeze = true
	root3.add_child(rb)
	var start := Vector3(0.5, pad_y + sp.radius * 0.8, -15.0)
	rb.global_position = start
	await phys(2)
	car.linear_velocity = -car.global_basis.z * v
	var flipped := false
	var maxroll := 0.0
	for i in 240:
		await phys(1)
		maxroll = maxf(maxroll, absf(roll_deg()))
		if car.global_basis.y.y < 0.3:
			flipped = true
	var moved := rb.global_position.distance_to(start)
	rb.queue_free()
	return "rock %.0f kg (r %.2f) at %.0f km/h: rock moved %.1f m, car %.0f km/h, max roll %.0f%s | %s" % [kg, sp.radius, v * 3.6, moved, car.speed_kmh(), maxroll, " FLIPPED" if flipped else "", _dmg_report()]


func go() -> void:
	await process_frame
	WorldData.load_all()
	_make_pad()
	await phys(5)
	var args := OS.get_cmdline_user_args()
	var ids := ["classic", "hatch", "sports", "pickup", "rv", "jeep", "monster", "sportbike"]
	if args.size() > 0 and args[0] != "all":
		ids = Array(args[0].split(","))
	var tests := ["accel", "brake", "corner", "step", "crash", "side", "rock"]
	if args.size() > 1:
		tests = Array(args[1].split(","))
	if args.size() > 2 and args[2] == "tcoff":
		car.traction_control = false
	for id in ids:
		car.set_vehicle(VehicleCatalog.get_spec(id))
		await phys(5)
		print("== %s (%.0f kg, %s, com %.2f)" % [id, car.mass, car.spec.get("drive", "awd"), car.center_of_mass.y])
		for t in tests:
			match t:
				"accel": print("  ", await test_accel())
				"straight": print("  ", await test_straight())
				"launch": print("  ", await test_launch())
				"catch":
					print("  ", await test_catch(11.0, 0.8))
					print("  ", await test_catch(20.0, 0.5))
				"power":
					print("  ", await test_power(11.0, 0.8))
					print("  ", await test_power(20.0, 0.5))
				"brake": print("  ", await test_brake())
				"corner":
					print("  ", await test_corner(11.0, 1.0))
					print("  ", await test_corner(22.0, 0.6))
				"step":
					print("  ", await test_step(27.0))
					print("  ", await test_step(16.0))
				"crash":
					print("  ", await test_crash(8.0))
					print("  ", await test_crash(14.0))
					print("  ", await test_crash(24.0))
				"side": print("  ", await test_side(14.0))
				"rock":
					print("  ", await test_rock(18.0, 600.0))
					print("  ", await test_rock(22.0, 6000.0))
	quit()
