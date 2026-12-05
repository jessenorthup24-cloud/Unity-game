extends SceneTree
## Dev tool: renders every item of packs/pack.bin with the world material, one tile each.
## xvfb-run godot --path . --script res://tools/pack_sheet.gd -- <outdir> [night]
var out := "/tmp/packsheet"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("go", args.has("night"))

func go(night: bool) -> void:
	var meshes := PackLib.load_meshes("res://packs/pack.bin")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.85) if not night else Color(0.04, 0.05, 0.1)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 0.2 if night else 1.0
	root.add_child(sun)
	RenderingServer.global_shader_parameter_set("br_night_glow", 1.0 if night else 0.0)
	var amb := Color(0.08, 0.1, 0.16) if night else Color(0.55, 0.6, 0.7)
	RenderingServer.global_shader_parameter_set("br_amb_sky", amb)
	RenderingServer.global_shader_parameter_set("br_amb_eq", amb * 0.8)
	RenderingServer.global_shader_parameter_set("br_amb_ground", amb * 0.5)
	var only := OS.get_environment("SHEET_ONLY").split(",", false)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.make_current()
	var mat: Material = load("res://materials/world.tres")
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	root.add_child(mi)
	for k in meshes.keys():
		if only.size() > 0 and not only.has(k):
			continue
		var m: ArrayMesh = meshes[k]
		mi.mesh = m
		var ab := m.get_aabb()
		var c := ab.get_center()
		var r := ab.size.length() * 0.5
		var d := Vector3(0.8, 0.55, 1.0).normalized()
		cam.look_at_from_position(c + d * (r / tan(deg_to_rad(20.0)) * 1.05), c)
		for i in 3: await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit()
