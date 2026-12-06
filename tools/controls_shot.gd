extends SceneTree
## Dev tool: boots the game and checks the driving extras (steering wheel and yoke, 2WD/4WD,
## diff lock, parking brake, nitrous, cruise control, fuel and the gas stations, jerry cans, the
## winch and hitching a trailer), saving a screenshot of each.
## xvfb-run godot --path . --resolution 1560x720 --script res://tools/controls_shot.gd -- <outdir>

var out := "/tmp/controls"
var g: Game


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://startup_trace.txt"))
	Settings.set_v("vehicle", "classic")
	Settings.set_v("safe", false)
	Settings.set_v("wheel", false)
	go()


func wait(sec: float) -> void:
	var t := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame


func phys(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func save(name: String) -> void:
	# the HUD writes the inputs every frame, so it only runs for the screenshots
	var keep := [g.car.throttle_in, g.car.brake_in, g.car.steer_in]
	g.hud.set_process(true)
	await process_frame
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	g.hud.set_process(false)
	g.car.throttle_in = keep[0]
	g.car.brake_in = keep[1]
	g.car.steer_in = keep[2]


## The longest straight, flat stretch of road: [start, direction, length].
func runway() -> Array:
	var best := [Vector3.ZERO, Vector3.FORWARD, 0.0]
	for r in WorldData.roads:
		var p: PackedVector3Array = r.p
		var i := 0
		while i < p.size() - 1:
			var j := i + 1
			var d0 := Vector3(p[i + 1].x - p[i].x, 0, p[i + 1].z - p[i].z).normalized()
			while j < p.size() - 1:
				var d := Vector3(p[j + 1].x - p[j].x, 0, p[j + 1].z - p[j].z).normalized()
				if d.dot(d0) < 0.999 or absf(p[j + 1].y - p[i].y) > 4.0 or (r.span as PackedByteArray)[j] != 0:
					break
				j += 1
			var len := Vector2(p[j].x - p[i].x, p[j].z - p[i].z).length()
			if len > best[2]:
				best = [p[i], d0, len]
			i = j
	return best


func use(id: String) -> void:
	g.car.set_vehicle(VehicleCatalog.get_spec(id))
	await phys(0.3)


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	g = Game.inst
	var upd := root.get_node_or_null("Updater")
	if upd != null:
		upd.visible = false
	var car := g.car
	g.hud.set_process(false)
	Car.add_fuel(1.0)
	Wallet.add(500)
	g.place_car_on_road(WorldData.roads[0], 30)
	g.rig.snap()
	await use("pickup")
	# --- HUD with the new buttons
	car.throttle_in = 1.0
	await wait(2.0)
	await save("drive_buttons")
	# --- steering wheel
	Settings.set_v("wheel", true)
	g.hud._refresh_menu()
	g.hud.fingers[99] = g.hud.wheel_ctl
	g.hud.wheel_ctl.steer = 0.6
	await save("wheel")
	g.hud.fingers.erase(99)
	g.hud.open_menu()
	await wait(0.4)
	await save("menu")
	g.hud.close_overlays()
	# --- 2WD / 4WD and diff lock, from a standstill on the road
	for mode in [[false, false], [true, false], [true, true]]:
		car.set_four_wd(mode[0])
		car.diff_lock = mode[1]
		g.place_car_on_road(WorldData.roads[0], 30)
		await phys(0.5)
		car.throttle_in = 1.0
		await phys(3.0)
		print("pickup 4wd=%s lock=%s: %.0f km/h after 3 s" % [str(mode[0]), str(mode[1]), car.speed_kmh()])
		car.throttle_in = 0.0
	# --- nitrous
	g.place_car_on_road(WorldData.roads[0], 30)
	await phys(0.5)
	car.nos_on = true
	car.throttle_in = 1.0
	await phys(3.0)
	print("nitrous: %.0f km/h after 3 s, bottle %.2f" % [car.speed_kmh(), car.nos_left])
	await save("nitrous")
	car.nos_on = false
	car.throttle_in = 0.0
	# --- cruise control (HUD drives the throttle)
	print("cruise start at %.0f km/h" % car.speed_kmh())
	g.hud.set_process(true)
	g.hud.cruise_on = true
	g.hud.cruise_speed = 20.0
	await phys(10.0)
	print("cruise at 72 km/h: now %.0f km/h, still on %s" % [car.speed_kmh(), str(g.hud.cruise_on)])
	g.hud.cruise_on = false
	g.hud.set_process(false)
	# --- parking brake on a slope: find a steep bit of road
	var best := []
	for r in WorldData.roads:
		var p: PackedVector3Array = r.p
		for i in range(2, p.size() - 2, 3):
			var d := Vector2(p[i + 1].x - p[i - 1].x, p[i + 1].z - p[i - 1].z).length()
			if d > 1.0 and (r.span as PackedByteArray)[i] == 0:
				var sl := absf(p[i + 1].y - p[i - 1].y) / d
				if best.is_empty() or sl > best[2]:
					best = [r, i, sl]
	g.place_car_on_road(best[0], best[1])
	car.park_brake = true
	await phys(1.5)
	var p0 := car.global_position
	await phys(3.0)
	print("parking brake on a %.0f%% slope: slid %.2f m in 3 s" % [best[2] * 100.0, car.global_position.distance_to(p0)])
	car.park_brake = false
	await phys(3.0)
	print("  released: moved %.2f m" % car.global_position.distance_to(p0))
	# --- fuel: drive dry, then a gas station
	Car.add_fuel(-1.0)
	g.place_car_on_road(WorldData.roads[0], 30)
	await phys(0.5)
	car.throttle_in = 1.0
	await phys(2.0)
	print("empty tank: %.0f km/h after 2 s of GAS, power %.1f" % [car.speed_kmh(), car.engine_power()])
	car.throttle_in = 0.0
	await save("empty")
	print("gas stations found: %d, jerry cans: %d" % [g.fuel.stations.size(), g.fuel.can_pos.size()])
	if g.fuel.stations.size() > 0:
		var st: Vector3 = g.fuel.stations[0]
		var nr := WorldData.nearest_road(st)
		car.teleport(st + Vector3(0, 2.0, 0) + (Vector3(nr[0].p[nr[1]].x, st.y, nr[0].p[nr[1]].z) - st).normalized() * 9.0, Basis.IDENTITY)
		await phys(2.0)
		print("at station %d: %s, cost %d" % [g.fuel.at_station, str(g.hud.fill_btn.visible), g.fuel.fill_cost()])
		await save("station")
		print("  ", g.fuel.fill(), " -> fuel %.2f" % Car.fuel)
	# jerry can
	Car.add_fuel(-0.5)
	var cp: Vector3 = g.fuel.can_pos[0]
	car.teleport(cp + Vector3(0, 0.6, 0), Basis.IDENTITY)
	await phys(1.0)
	print("jerry can: fuel %.2f (was 0.50)" % Car.fuel)
	Car.add_fuel(1.0)
	# --- winch: drop the truck in a ditch near trees and reel it out
	await use("jeep")
	g.place_car_on_road(WorldData.roads[2], 40)
	await phys(1.0)
	print("winch: ", g.winch.toggle())
	var w0 := car.global_position
	var l0: float = g.winch.length
	await phys(1.0)
	await save("winch")
	await phys(4.0)
	print("  cable %.1f -> %.1f m, moved %.1f m, strain %.2f" % [l0, g.winch.length, car.global_position.distance_to(w0), g.winch.strain])
	g.winch.toggle()
	# --- trailers: back the semi up to one and hitch it
	await use("semi")
	print("trailers: %d" % g.trailers.trailers.size())
	if g.trailers.trailers.size() > 0:
		var t: Trailer = g.trailers.trailers[0]
		# a straight stretch of road: trailer parked on it, the cab in front, then reverse onto it
		var rw := runway()
		var f: Vector3 = rw[1]
		var start: Vector3 = rw[0] + f * 20.0
		t.wake()
		t.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), start + Vector3.UP * 0.3)
		await phys(2.0)
		car.teleport(start + f * 16.0 + Vector3.UP * 0.8, Basis.looking_at(f, Vector3.UP))
		await phys(1.5)
		car.brake_in = 1.0     # BRAKE at a standstill reverses
		for k in 600:
			await physics_frame
			if float(g.trailers.nearest()[1]) < 1.2:
				break
		car.brake_in = 0.0
		await phys(0.5)
		print("  hitch: ", g.trailers.toggle(), " (%.1f m)" % float(g.trailers.nearest()[1]) if g.trailers.hitched == null else "")
		car.throttle_in = 1.0
		for k in 5:
			await phys(1.0)
			print("    %.0f km/h wheels %d surface %d trailer v %.1f frozen %s up %.2f" % [car.speed_kmh(), car.wheels_down, car.main_surface, t.linear_velocity.length() * 3.6, str(t.freeze), t.global_basis.y.y])
		car.steer_in = 0.5
		await phys(3.0)
		car.steer_in = 0.0
		var tt: Trailer = g.trailers.hitched
		print("  towing: %.0f km/h, trailer %s, gap %.2f m" % [car.speed_kmh(), "on" if tt != null else "off", (g.trailers.hitch_point().distance_to(tt.global_transform * tt.kingpin)) if tt != null else -1.0])
		car.throttle_in = 0.0
		await save("trailer")
		car.brake_in = 1.0
		await phys(4.0)
		car.brake_in = 0.0
		print("  ", g.trailers.toggle())
		await phys(3.0)
		print("  parked trailer frozen: %s, upright %.2f" % [str(t.freeze), t.global_basis.y.y])
	# --- plane with the yoke
	await use("bushplane")
	g.place_car_on_road(WorldData.roads[0], 30)
	await phys(0.5)
	g.hud.fingers[99] = g.hud.wheel_ctl
	g.hud.wheel_ctl.steer = -0.4
	g.hud.wheel_ctl.pitch = 0.5
	await save("yoke")
	g.hud.fingers.erase(99)
	# --- jobs board, and a crop-dusting job under way
	g.hud.open_jobs()
	await wait(0.3)
	await save("jobs_board")
	g.hud.close_overlays()
	for k in g.jobs.offers.size():
		if g.jobs.offers[k].type == "dust":
			g.jobs.accept(k)
	var c: Vector3 = g.jobs.active.get("center", car.global_position)
	car.teleport(c + Vector3(-60, WorldData.ground_height(c.x - 60, c.z) - c.y + 30.0, 0), Basis.looking_at(Vector3.RIGHT, Vector3.UP))
	car.linear_velocity = Vector3.RIGHT * 35.0
	g.jobs.spraying = true
	await phys(1.5)
	await save("dusting")
	Settings.set_v("wheel", false)
	quit()
