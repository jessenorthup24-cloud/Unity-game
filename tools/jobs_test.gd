extends SceneTree
## Dev tool: boots the game and runs one of each job (crop dusting, salt run, haul, tow) with
## the right vehicle, moving it along quickly, and checks each one pays.
## godot --headless --fixed-fps 60 --path . --script res://tools/jobs_test.gd

var g: Game


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	Settings.set_v("vehicle", "classic")
	Settings.set_v("safe", false)
	go()


func phys(n: int) -> void:
	for i in n:
		await physics_frame


func offer(t: String) -> int:
	for i in g.jobs.offers.size():
		if g.jobs.offers[i].type == t:
			return i
	return -1


## Flies the plane through the points at `agl` m over the ground, sprayer on.
func fly(points: Array, agl: float) -> void:
	var car := g.car
	g.jobs.spraying = true
	for k in range(points.size() - 1):
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		var steps := maxi(1, int(d / 0.6))     # 36 m/s
		for s in steps:
			var p := a.lerp(b, float(s) / steps)
			p.y = WorldData.ground_height(p.x, p.z) + agl
			var f := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			car.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), p)
			car.linear_velocity = f * 36.0
			await physics_frame
			if g.jobs.active.is_empty():
				return


func tow_job(car: Car, js: Jobs) -> void:
	var c0 := Wallet.coins()
	var i := offer("tow")
	if i >= 0:
		car.set_vehicle(VehicleCatalog.get_spec("towtruck"))
		await phys(10)
		print(js.accept(i))
		var t: Trailer = js.active.car
		# roll it onto the road itself so the test truck has room to line up
		var rp: PackedVector3Array = js.active.road.p
		var ri: int = js.active.index
		t.global_position = rp[ri] + Vector3.UP * 0.5
		await phys(120)
		var tb := Basis.looking_at(-t.global_basis.z, Vector3.UP)
		var h: Array = car.spec.hitch
		# park with the lift right at its nose (tools/tow_test.gd covers backing up to it)
		car.teleport(t.global_transform * t.kingpin - tb * Vector3(h[0], h[1], h[2]) + Vector3(0, 0.4, 0), tb)
		await phys(60)
		print("  reversed to %.2f m: %s / %s" % [float(g.trailers.nearest()[1]), g.trailers.toggle(), js.status()])
		car.throttle_in = 1.0
		await phys(240)
		car.throttle_in = 0.0
		print("  towing at %.0f km/h, still hitched %s, car up %.2f" % [car.speed_kmh(), str(g.trailers.hitched == t), t.global_basis.y.y])
		var dest: Vector3 = js.active.dest
		var off := dest + Vector3.UP * 1.5 - car.global_position
		t.global_position += off
		car.global_position += off
		car.linear_velocity = Vector3.ZERO
		t.linear_velocity = Vector3.ZERO
		await phys(240)
		print("tow: %s, coins %+d" % [js.status() if not js.active.is_empty() else "done", Wallet.coins() - c0])


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	g = Game.inst
	g.hud.set_process(false)
	Car.add_fuel(1.0)
	var car := g.car
	var js: Jobs = g.jobs
	print("offers: ", js.offers.map(func(o) -> String: return "%s (%d)" % [o.title, o.pay]))
	print("forests %d, icy runs %d" % [js._forests.size(), js._icy.size()])
	# --- crop dusting
	var c0 := Wallet.coins()
	var i := offer("dust")
	if i >= 0:
		car.set_vehicle(VehicleCatalog.get_spec("bushplane"))
		print(js.accept(i))
		var c: Vector3 = js.active.center
		var path := []
		var x := -Jobs.DUST_R
		var dir := 1.0
		while x <= Jobs.DUST_R:
			path.append(c + Vector3(x, 0, -Jobs.DUST_R * dir))
			path.append(c + Vector3(x, 0, Jobs.DUST_R * dir))
			x += Jobs.DUST_CELL * 2.0
			dir = -dir
		await fly(path, 30.0)
		print("dust: %s, coins %+d" % [js.status() if not js.active.is_empty() else "done", Wallet.coins() - c0])
		if not js.active.is_empty():
			js.cancel()
	# too high doesn't count
	i = offer("dust")
	if i >= 0:
		js.accept(i)
		var c: Vector3 = js.active.center
		await fly([c + Vector3(-100, 0, 0), c + Vector3(100, 0, 0)], 90.0)
		print("dust at 90 m: done cells %d (should be 0)" % int(js.active.done))
		js.cancel()
	# --- salt run
	c0 = Wallet.coins()
	i = offer("salt")
	if i >= 0:
		print(js.accept(i))
		await fly(js.active.marks.duplicate(), 25.0)
		print("salt: %s, coins %+d" % [js.status() if not js.active.is_empty() else "done", Wallet.coins() - c0])
		if not js.active.is_empty():
			js.cancel()
	g.jobs.spraying = false
	# --- haul
	c0 = Wallet.coins()
	i = offer("haul")
	if i >= 0:
		car.set_vehicle(VehicleCatalog.get_spec("semi"))
		await phys(10)
		print(js.accept(i))
		var t: Trailer = js.active.trailer
		t.wake()
		var tb := Basis.looking_at(-t.global_basis.z, Vector3.UP)
		var h: Array = car.spec.hitch
		car.teleport(t.global_transform * t.kingpin - tb * Vector3(h[0], h[1], h[2]) + Vector3(0, 0.4, 0), tb)
		await phys(60)
		print("  ", g.trailers.toggle(), " / ", js.status())
		# carry the whole rig to the destination
		var dest: Vector3 = js.active.dest
		var off := dest + Vector3.UP * 1.5 - t.global_position
		t.global_position += off
		car.global_position += off
		car.linear_velocity = Vector3.ZERO
		t.linear_velocity = Vector3.ZERO
		await phys(240)
		print("haul: %s, coins %+d" % [js.status() if not js.active.is_empty() else "done", Wallet.coins() - c0])
		if not js.active.is_empty():
			js.cancel()
	await tow_job(car, js)
	quit()
