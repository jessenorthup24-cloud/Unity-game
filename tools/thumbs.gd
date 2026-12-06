extends SceneTree
## Build tool: renders a transparent 3/4-view thumbnail of every vehicle for the garage.
## xvfb-run godot --path . --script res://tools/thumbs.gd [-- id,id,...]   (writes vehicles/icons/<id>.png;
## with ids, only those)

const W := 384
const H := 240


func _initialize() -> void:
	go()


func go() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://vehicles/icons"))
	root.transparent_bg = true
	root.size = Vector2i(W, H)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = false
	root.add_child(sun)
	var sky: DayNight = load("res://scripts/sky.gd").new()
	sky.sun = sun
	sky.env = env
	root.add_child(sky)
	sky.set_process(false)
	sky.set_time(13.0)
	env.fog_enabled = false
	# a key light from the camera side so the thumbnails pop
	sun.rotation_degrees = Vector3(-40, 35, 0)
	var cam := Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	cam.make_current()
	var car := Car.new()
	car.freeze = true
	root.add_child(car)
	var only: Array = []
	if OS.get_cmdline_user_args().size() > 0:
		only = Array(OS.get_cmdline_user_args()[0].split(","))
	for spec in VehicleCatalog.LIST:
		if not only.is_empty() and not only.has(spec.id):
			continue
		car.set_vehicle(spec)
		for i in 3:
			await process_frame
		var h := car.size.y
		if ResourceLoader.exists("res://vehicles/rider_%s.glb" % spec.id):
			h = maxf(h, 1.95)
		var r := Vector3(car.size.x, h, car.size.z).length() * 0.5
		var target := Vector3(0, h * 0.5, (car.front_z + car.rear_z) * 0.5)
		var dir := Vector3(-0.95, 0.42, -1.0).normalized()
		cam.global_position = target + dir * r / sin(deg_to_rad(cam.fov * 0.5)) * 0.92
		cam.look_at(target)
		sun.global_basis = Basis.looking_at(-(dir + Vector3(0.6, 0.6, 0.2)).normalized())
		for i in 3:
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(ProjectSettings.globalize_path("res://vehicles/icons/%s.png" % spec.id))
		print("thumb ", spec.id)
	quit()
