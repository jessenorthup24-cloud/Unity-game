extends SceneTree
## Dev tool: boots the game and saves the HUD while driving, with the menu open and in the
## car shop.  xvfb-run godot --path . --resolution 1560x720 --script res://tools/hud_shot.gd -- <outdir>

var out := "/tmp/hud"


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
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")


func go() -> void:
	await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while Game.inst == null or not Game.inst.ready_to_play:
		await process_frame
	var g := Game.inst
	var upd := root.get_node_or_null("Updater")
	if upd != null:
		upd.visible = false
	g.place_car_on_road(WorldData.roads[0], 30)
	g.rig.snap()
	Wallet.add(1240)
	g.car.throttle_in = 1.0
	await wait(2.5)
	g.hud.show_reward("+25  DRIFT", true)
	await wait(0.3)
	await save("drive")
	# the SWAP strip and the mid-drive switch (only the wagon exists without the asset pack, so
	# pretend we are in something else and switch back to the wagon)
	var fake: Dictionary = g.car.spec.duplicate()
	fake.id = "fake"
	g.car.spec = fake
	g.hud.toggle_swap()
	await wait(0.3)
	await save("swap")
	g.car.linear_velocity = -g.car.global_basis.z * 22.0
	await physics_frame
	var v0 := g.car.linear_velocity.length()
	g.hud._swap_to(VehicleCatalog.get_spec("classic"))
	for k in 4:
		await wait([0.06, 0.12, 0.14, 0.5][k])
		await save("morph%d" % k)
	print("morph speed before=%.1f after=%.1f id=%s" % [v0, g.car.linear_velocity.length(), g.car.spec.id])
	g.car.throttle_in = 0.0
	g.hud.open_menu()
	await wait(0.6)
	await save("menu")
	g.hud.close_overlays()
	g.hud.open_garage()
	await wait(0.6)
	await save("garage")
	g.hud.close_overlays()
	g.hud.open_map()
	await wait(0.6)
	await save("map")
	g.hud.close_overlays()
	# tilt steering: right edge of the phone down by about 20 degrees should steer right and,
	# with full horizon tilt, roll the camera so the horizon's right end rises on screen
	Settings.set_v("tilt", true)
	Settings.set_v("horizon", 2)
	Input.set_accelerometer(Vector3(3.35, 9.2, 0.0))
	await wait(1.0)
	print("tilt steer_in=%.2f roll=%.2f" % [g.car.steer_in, g.rig.horizon_roll])
	await save("tilt")
	Input.set_accelerometer(Vector3(0, 9.81, 0))
	Settings.set_v("tilt", false)
	Settings.set_v("horizon", 1)
	quit()
