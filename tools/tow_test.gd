extends SceneTree
## Dev tool: a tractor cab and a trailer on a flat test pad: hitch, pull away, turn, brake,
## unhitch, and check the trailer parks on its legs.
## godot --headless --fixed-fps 60 --path . --script res://tools/tow_test.gd -- [cab] [trailer]

var pad_y := 100.0


func phys(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	go()


func go() -> void:
	await process_frame
	var root3 := Node3D.new()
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
	var args := OS.get_cmdline_user_args()
	var cab_id: String = args[0] if args.size() > 0 else "semi"
	var trl_id: String = args[1] if args.size() > 1 else "trailer_box"
	Car.fuel = 1.0
	var car := Car.new()
	car.spec = VehicleCatalog.LIST[0]
	root3.add_child(car)
	car.set_vehicle(VehicleCatalog.get_spec(cab_id))
	var tr := Trailers.new()
	tr.car = car
	root3.add_child(tr)
	var spec: Dictionary = {}
	for t in Trailers.LIST:
		if t.id == trl_id:
			spec = t
	if spec.is_empty():
		# a car for a tow truck, like the tow jobs make
		spec = {"id": trl_id, "name": trl_id, "kind": "tow", "mass": 1300.0, "legs": false, "lift_front": true, "hitch_y": 0.7}
	var t := Trailer.new()
	t.setup(spec)
	root3.add_child(t)
	var yaw := float(args[2]) if args.size() > 2 else 0.0
	t.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(0, pad_y + 0.2, 0))
	tr.trailers.append(t)
	await phys(120)
	print("trailer parked: frozen %s, y %.2f, up %.2f, v %.3f w %.3f" % [str(t.freeze), t.global_position.y - pad_y, t.global_basis.y.y, t.linear_velocity.length(), t.angular_velocity.length()])
	var h: Array = car.spec.hitch
	var kp := t.global_transform * t.kingpin
	var tb := Basis.looking_at(-t.global_basis.z, Vector3.UP)
	# park the cab 12 m ahead and reverse under the trailer, as a player would
	car.teleport(kp - tb * Vector3(h[0], h[1], h[2]) + Vector3(0, 0.6, 0) - t.global_basis.z * 12.0, tb)
	await phys(60)
	car.brake_in = 1.0
	var best := INF
	for k in 900:
		await physics_frame
		best = minf(best, float(tr.nearest()[1]))
		if float(tr.nearest()[1]) < 0.8:
			break
	car.brake_in = 0.0
	print("reversed: hitch %.2f m from the kingpin (closest %.2f), cab %.1f km/h" % [float(tr.nearest()[1]), best, car.speed_kmh()])
	await phys(30)
	print("hitch: ", tr.toggle(), "  dist was %.2f" % float(tr.nearest()[1]))
	car.throttle_in = 1.0
	for s in 8:
		await phys(60)
		var art := rad_to_deg((-car.global_basis.z).signed_angle_to(-t.global_basis.z, Vector3.UP))
		print("  art %.0f" % art)
		print("  t %d: cab %.0f km/h wheels %d, trailer v %.1f frozen %s, gap %.2f, trailer up %.2f" % [s + 1, car.speed_kmh(), car.wheels_down, t.linear_velocity.length() * 3.6, str(t.freeze), tr.hitch_point().distance_to(t.global_transform * t.kingpin), t.global_basis.y.y])
	car.steer_in = 1.0
	await phys(240)
	var ang := rad_to_deg((-car.global_basis.z).signed_angle_to(-t.global_basis.z, Vector3.UP))
	print("turning 4 s: %.0f km/h, articulation %.0f deg, hitched %s" % [car.speed_kmh(), ang, str(tr.hitched != null)])
	car.steer_in = 0.0
	car.throttle_in = 0.0
	car.brake_in = 1.0
	await phys(300)
	car.brake_in = 0.0
	print("braked: %.0f km/h" % car.speed_kmh())
	print(tr.toggle())
	car.throttle_in = 1.0
	await phys(120)
	car.throttle_in = 0.0
	await phys(180)
	print("after unhitch: trailer frozen %s, up %.2f, cab drove %.0f m away" % [str(t.freeze), t.global_basis.y.y, car.global_position.distance_to(t.global_position)])
	quit()
