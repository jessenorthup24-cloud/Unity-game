extends SceneTree
## Dev tool: renders screenshots of the baked world from fixed viewpoints (no gameplay).
## xvfb-run godot --path . --script res://tools/shot.gd -- <outdir> [names...]

var cam: Camera3D
var sky: DayNight
var out := "/tmp/shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	run(args.slice(1))


func run(which: Array) -> void:
	await process_frame
	var t0 := Time.get_ticks_msec()
	WorldData.load_all()
	var world: Node3D = load("res://world/world.scn").instantiate()
	root.add_child(world)
	PackLib.spawn_all(world)
	if OS.get_environment("SHOT_RAMPS") != "":
		var ramps := Ramps.new()
		root.add_child(ramps)
		print("ramps in shot: ", ramps.setup())
		for k in mini(6, ramps.spots.size()):
			var o := ramps.spots[k].origin
			var f := -ramps.spots[k].basis.z.normalized()
			print("ramp %d at %.0f,%.0f,%.0f dir %.2f,%.2f" % [k, o.x, o.y, o.z, f.x, f.z])
	if OS.get_environment("SHOT_COINS") != "":
		# the pickup coins, placed as in the game (no car, so nothing gets collected)
		var coins := Coins.new()
		root.add_child(coins)
		var rng := RandomNumberGenerator.new()
		rng.seed = Coins.SEED
		coins._place_on_roads(rng)
		coins._place_offroad(rng)
		coins._place_at_places()
		coins.back_at.resize(coins.pos.size())
		coins._build_meshes()
		print("coins in shot: ", coins.pos.size())
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var skyres := make_sky()
	env.sky = skyres
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 0.92
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.0
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	DayNight.shadow_quality(sun, int(OS.get_environment("SHOT_SHADOW")) if OS.get_environment("SHOT_SHADOW") != "" else 2)
	root.add_child(sun)
	sky = load("res://scripts/sky.gd").new()
	sky.sun = sun
	sky.env = env
	root.add_child(sky)
	sky.set_process(false)
	if OS.get_environment("SHOT_WEATHER") != "":
		var wx := Weather.new()
		root.add_child(wx)
		wx.set_state(OS.get_environment("SHOT_WEATHER"), true)
		wx.set_process(false)
		sky.weather = wx
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 1300.0
	cam.near = 0.3
	root.add_child(cam)
	cam.make_current()
	if OS.get_environment("SHOT_TOON") != "":
		Settings.set_v("toon", OS.get_environment("SHOT_TOON") == "1")
		Toon.apply()
	# lod: show near props everywhere for shots within 300 m
	if OS.get_environment("SHOT_DEBUG") == "only23":
		for k in world.get_children():
			if k.name != "Terrain": k.visible = false
	for c in world.get_node("Terrain").get_children():
		var ctr: Vector3 = c.get_meta("center")
		var n = c.get_node_or_null("Near")
		var f = c.get_node_or_null("Far")
		var d := Vector2(ctr.x - 0, ctr.z).length()
		if n: n.visible = true
		if f: f.visible = false
		# SHOT_DEBUG=noprops|noground|redground to track down odd geometry
		var dbg := OS.get_environment("SHOT_DEBUG")
		if dbg == "noprops" and n: n.visible = false
		var g = c.get_node_or_null("Ground")
		if g and dbg == "noground": g.visible = false
		if dbg == "only23" and c.name != "C_2_3": c.visible = false
		if g and (dbg == "redground" or dbg == "redcull"):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1, 0, 0)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED if dbg == "redground" else BaseMaterial3D.CULL_BACK
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			g.material_override = m
	var shots := [
		["over", Vector3(60, 260, 720), Vector3(0, 30, -60), 15.6],
		["village", Vector3(-40, 14, 70), Vector3(6, 6, 2), 15.6],
		["canyon", Vector3(-290, 20, 140), Vector3(-330, 14, 200), 16.5],
		["snow", Vector3(-330, 80, -380), Vector3(-380, 70, -440), 11.0],
		["lake", Vector3(470, 28, -175), Vector3(400, 14, -60), 17.8],
		["night", Vector3(-40, 14, 70), Vector3(6, 6, 2), 22.5],
		["shadow", Vector3(-20, 14, 40), Vector3(6, 6, 2), 13.0],
		["farm", Vector3(320, 16, 470), Vector3(280, 8, 390), 9.0],
	]
	# custom views: name=x,z,offset_x,offset_z,height (Godot coords; looks at the point x,z)
	for w in which:
		if not String(w).contains("="):
			continue
		var parts := String(w).split("=")
		if parts[1].begins_with("@"):
			# absolute view: name=@x,y,z,tx,ty,tz[,hour] (Godot coords)
			var a := parts[1].substr(1).split_floats(",")
			shots.append([parts[0], Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), a[6] if a.size() > 6 else 13.5, true])
			which.append(parts[0])
			continue
		var v := parts[1].split_floats(",")
		var gp := WorldData.ground_height(v[0], v[1])
		# optional 6th value: hour of the day
		shots.append([parts[0], Vector3(v[0] + v[2], gp + v[4], v[1] + v[3]), Vector3(v[0], gp + 1.0, v[1]), v[5] if v.size() > 5 else 13.5])
		which.append(parts[0])
	for s in shots:
		if which.size() > 0 and not which.has(s[0]):
			continue
		var p: Vector3 = s[1]
		var g := WorldData.ground_height(p.x, p.z)
		if p.y < g + 1.6 and s.size() < 5:
			p.y = g + 1.6
		cam.look_at_from_position(p, s[2])
		sky.set_time(s[3])
		if s[0] == "shadow":
			var b := MeshInstance3D.new()
			b.mesh = BoxMesh.new()
			b.mesh.size = Vector3(4, 4, 4)
			b.material_override = load("res://materials/world.tres")
			root.add_child(b)
			b.position = Vector3(-5, WorldData.ground_height(-5, 25) + 4.0, 25)
			print("sun basis z ", sun.global_transform.basis.z, " vis ", sun.visible, " energy ", sun.light_energy)
		for i in 4:
			await process_frame
			print("  frame %d at %d ms" % [i, Time.get_ticks_msec() - t0])
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(out + "/" + s[0] + ".png")
		print("shot ", s[0])
	quit()


func make_sky() -> Sky:
	var s := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sky.gdshader")
	s.sky_material = m
	s.radiance_size = Sky.RADIANCE_SIZE_32
	return s
