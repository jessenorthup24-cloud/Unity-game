extends SceneTree
## Dev tool: renders each animal of res://animals mid-walk, prints its animations and size.
func _initialize() -> void:
	call_deferred("go")

func go() -> void:
	var out := "/tmp/animals"
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.85)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	RenderingServer.global_shader_parameter_set("br_amb_sky", Color(0.55, 0.6, 0.7))
	RenderingServer.global_shader_parameter_set("br_amb_eq", Color(0.45, 0.48, 0.55))
	RenderingServer.global_shader_parameter_set("br_amb_ground", Color(0.3, 0.3, 0.3))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	root.add_child(cam)
	cam.make_current()
	for f in DirAccess.get_files_at("res://animals"):
		if not f.ends_with(".glb"):
			continue
		var a := Animals.make(f.get_basename())
		root.add_child(a.node)
		a.play("Walk")
		for i in 8: await process_frame
		var ab := Animals.bounds(a.node)
		print("ANIMAL %s size %s anims %s" % [f, ab.size, a.player.get_animation_list()])
		var c := ab.get_center()
		cam.look_at_from_position(c + Vector3(1.2, 0.5, 1.0).normalized() * ab.size.length() * 1.6, c)
		await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, f.get_basename()])
		a.node.queue_free()
		await process_frame
	quit()
