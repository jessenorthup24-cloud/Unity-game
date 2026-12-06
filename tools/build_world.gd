extends SceneTree
## Turns the raw bake (.bake/, written by tools/worldgen) into Godot resources under res://world/:
##   world.scn            the whole island: terrain chunks, roads, tunnels, landmarks, lights, water, clouds
##   meshes/*.res         car, birds, deer, tumbleweeds
##   map.res, icons/*.res, audio/*.res, grids.bin, gamedata.json
## Run: godot --headless --path . --script res://tools/build_world.gd

const BAKE := "res://.bake/"
const OUT := "res://world/"

var meshes := {}
var shapes := {}
var pack_meshes := {}
var pack_info := {}
var pack_shapes := {}
var wroot: Node3D
var mat_world: Material
var mat_cloud: Material
var mat_halo: Material
var mat_beam: Material
var mat_ocean: Material
var mat_lake: Material


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	for d in ["", "meshes", "icons", "audio"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + d))
	mat_world = load("res://materials/world.tres")
	mat_cloud = load("res://materials/cloud.tres")
	mat_halo = load("res://materials/halo.tres")
	mat_beam = load("res://materials/beam_part.tres")
	mat_ocean = load("res://materials/ocean.tres")
	mat_lake = load("res://materials/lake.tres")
	read_meshes()
	read_shapes()
	pack_meshes = PackLib.load_meshes("res://packs/pack.bin")
	if FileAccess.file_exists("res://packs/pack.json"):
		pack_info = JSON.parse_string(FileAccess.get_file_as_string("res://packs/pack.json"))
	print("pack items: %d" % pack_meshes.size())
	print("read %d meshes, %d shapes (%d ms)" % [meshes.size(), shapes.size(), Time.get_ticks_msec() - t0])
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BAKE + "scene.json"))
	build_world(scene)
	var ps := PackedScene.new()
	var err := ps.pack(wroot)
	assert(err == OK)
	err = ResourceSaver.save(ps, OUT + "world.scn", ResourceSaver.FLAG_COMPRESS)
	print("world.scn saved: %s (%d ms)" % [error_string(err), Time.get_ticks_msec() - t0])
	save_loose_meshes(scene)
	save_pack_meshes()
	save_map()
	save_icons()
	save_audio()
	for f in ["grids.bin", "gamedata.json"]:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(BAKE + f), ProjectSettings.globalize_path(OUT + f))
	wroot.free()
	print("done (%d ms)" % (Time.get_ticks_msec() - t0))
	quit()


# ------------------------------------------------------------------------------ raw readers
func read_meshes() -> void:
	var f := FileAccess.open(BAKE + "meshes.bin", FileAccess.READ)
	f.get_32()
	while f.get_position() < f.get_length():
		var mname := f.get_buffer(f.get_32()).get_string_from_utf8()
		var flags := f.get_32()
		var n := f.get_32()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		arr[Mesh.ARRAY_COLOR] = f.get_buffer(n * 16).to_color_array()
		arr[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array()
		if flags & 1:
			arr[Mesh.ARRAY_TEX_UV2] = f.get_buffer(n * 8).to_vector2_array()
		if n == 0:
			continue
		var m := ArrayMesh.new()
		var compress := mname.begins_with("props_") or mname.begins_with("far_") or mname.begins_with("cloud_")
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress else 0)
		m.resource_name = mname
		meshes[mname] = m


func read_shapes() -> void:
	var f := FileAccess.open(BAKE + "cols.bin", FileAccess.READ)
	f.get_32()
	while f.get_position() < f.get_length():
		var sname := f.get_buffer(f.get_32()).get_string_from_utf8()
		var n := f.get_32()
		var faces := f.get_buffer(n * 12).to_vector3_array()
		if n < 3:
			continue
		var s := ConcavePolygonShape3D.new()
		s.set_faces(faces)
		s.resource_name = sname
		shapes[sname] = s


# ------------------------------------------------------------------------------ helpers
func add(parent: Node, n: Node, nname: String) -> Node:
	n.name = nname
	parent.add_child(n)
	n.owner = wroot
	return n


func mesh_node(parent: Node, mname, nname: String, mat: Material, shadows: bool) -> MeshInstance3D:
	if mname == null or not meshes.has(mname):
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = meshes[mname]
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add(parent, mi, nname)
	return mi


func body(parent: Node, nname: String, surface: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_meta("surface", surface)
	add(parent, b, nname)
	return b


func trimesh(b: StaticBody3D, sname) -> void:
	if sname == null or not shapes.has(sname):
		return
	var cs := CollisionShape3D.new()
	cs.shape = shapes[sname]
	add(b, cs, "Col")


func v3(a: Array, i := 0) -> Vector3:
	return Vector3(a[i], a[i + 1], a[i + 2])


func quat(a: Array, i := 0) -> Quaternion:
	return Quaternion(a[i], a[i + 1], a[i + 2], a[i + 3])


func add_boxes(parent: Node, boxes: Array) -> void:
	if boxes.is_empty():
		return
	var b := body(parent, "Boxes", "Concrete")
	var k := 0
	for bx in boxes:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(abs(bx[3]), abs(bx[4]), abs(bx[5])).max(Vector3(0.05, 0.05, 0.05))
		cs.shape = shape
		cs.transform = Transform3D(Basis(quat(bx, 6)), v3(bx, 0))
		add(b, cs, "Box%d" % k)
		k += 1


func add_lights(parent: Node, lights: Array) -> void:
	var k := 0
	for L in lights:
		var l := OmniLight3D.new()
		l.position = v3(L.pos)
		l.light_color = Color(L.color[0], L.color[1], L.color[2])
		l.omni_range = L.range
		l.omni_attenuation = 1.4
		l.light_energy = L.energy
		l.light_specular = 0.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 170.0
		l.distance_fade_length = 40.0
		l.visible = false
		l.set_meta("night", L.night)
		l.set_meta("kind", L.kind)
		l.set_meta("phase", L.phase)
		l.set_meta("energy", L.energy)
		add(parent, l, "Lamp%d" % k)
		l.add_to_group("lamps", true)
		k += 1


## Pack items. MultiMesh data does not survive a headless save, so the node keeps the instance
## list as metadata and PackLib.spawn() builds the MultiMeshes when the world loads. Exact
## colliders (collide == 2) are baked here as static bodies; loose objects (collide == 3) become
## rigid bodies at runtime (LooseProps).
func add_pack(parent: Node, inst: Dictionary, nname: String) -> Node3D:
	var root := Node3D.new()
	add(parent, root, nname)
	var items := {}
	var small: Array[String] = []
	var bodies: StaticBody3D = null
	var rocks: StaticBody3D = null
	for id in inst.keys():
		if not pack_meshes.has(id):
			continue
		var a: Array = inst[id]
		items[id] = PackedFloat32Array(a)
		var kind: String = pack_info.get(id, {}).get("kind", "prop")
		var m: ArrayMesh = pack_meshes[id]
		if kind == "grass" or kind == "bush" or (kind == "prop" and m.get_aabb().size.y < 1.5):
			small.append(id)
		for i in a.size() / 6:
			var b := i * 6
			if int(a[b + 5]) != 2:
				continue
			var holder: StaticBody3D
			if kind == "rock":
				if rocks == null:
					rocks = body(root, "Rocks", "Rock")
				holder = rocks
			else:
				if bodies == null:
					bodies = body(root, "Bodies", "Concrete")
				holder = bodies
			if not pack_shapes.has(id):
				# rocks and bushes are solid lumps: a convex hull has a real inside, so a fast car can't
				# slip through it the way it could through a one-sided triangle shell
				if kind == "rock" or kind == "bush":
					pack_shapes[id] = m.create_convex_shape(true, false)
				else:
					var tm := m.create_trimesh_shape()
					tm.backface_collision = true
					pack_shapes[id] = tm
			var cs := CollisionShape3D.new()
			cs.shape = pack_shapes[id]
			cs.transform = Transform3D(Basis(Vector3.UP, a[b + 3]).scaled(Vector3.ONE * a[b + 4]), Vector3(a[b], a[b + 1], a[b + 2]))
			add(holder, cs, "%s_%d" % [id, i])
	root.set_meta("pack_items", items)
	root.set_meta("pack_small", small)
	return root


func save_pack_meshes() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "pack"))
	for id in pack_meshes.keys():
		ResourceSaver.save(pack_meshes[id], OUT + "pack/%s.res" % id, ResourceSaver.FLAG_COMPRESS)


func structure(parent: Node, o: Dictionary, nname: String) -> void:
	var n := Node3D.new()
	add(parent, n, nname)
	n.set_meta("label", o.name)
	mesh_node(n, o.mesh, "Mesh", mat_world, o.get("shadows", false))
	if o.has("col"):
		trimesh(body(n, "Body", o.surface), o.col)
	add_boxes(n, o.boxes)
	add_lights(n, o.lights)
	if o.has("pack"):
		add_pack(n, o.pack, "Pack")
	var k := 0
	for p in o.parts:
		var pn := Node3D.new()
		add(n, pn, "Part%d" % k)
		k += 1
		pn.set_meta("anim", p.anim)
		pn.set_meta("speed", p.speed)
		pn.set_meta("axis", v3(p.axis))
		if p.anim == "Chairlift":
			var path := PackedVector3Array()
			for i in range(0, p.path.size(), 3):
				path.append(v3(p.path, i))
			pn.set_meta("path", path)
			pn.add_to_group("chairlifts", true)
			var mi := mesh_node(pn, p.mesh, "Chair", mat_world, true)
			mi.visible = false
		else:
			pn.position = v3(p.pivot)
			pn.quaternion = quat(p.rot)
			pn.add_to_group("parts", true)
			mesh_node(pn, p.mesh, "Mesh", mat_beam if p.glow else mat_world, not p.glow)
	k = 0
	for e in o.emitters:
		var m := Marker3D.new()
		m.position = v3(e.pos)
		m.set_meta("kind", e.kind)
		m.set_meta("scale", e.scale)
		add(n, m, "Emitter%d" % k)
		m.add_to_group("emitters", true)
		k += 1


# ------------------------------------------------------------------------------ the island
func build_world(s: Dictionary) -> void:
	wroot = Node3D.new()
	wroot.name = "World"

	var terrain := add(wroot, Node3D.new(), "Terrain")
	for c in s.chunks:
		var id: String = c.ground.trim_prefix("ground_")
		var cn: Node3D = add(terrain, Node3D.new(), "C_" + id)
		cn.set_meta("center", v3(c.center))
		mesh_node(cn, c.ground, "Ground", mat_world, true)
		var gb := body(cn, "Ground", "")
		gb.set_meta("terrain", true)
		trimesh(gb, c.gcol)
		var near := mesh_node(cn, c.get("props"), "Near", mat_world, true)
		var far := mesh_node(cn, c.get("far"), "Far", mat_world, false)
		if far:
			far.visible = false
		if c.has("inst"):
			add_pack(cn, c.inst, "Pack")
		if c.has("pcol"):
			trimesh(body(cn, "Trunks", "Wood"), c.pcol)

	var roads := add(wroot, Node3D.new(), "Roads")
	var k := 0
	for r in s.roads:
		var rn: Node3D = add(roads, Node3D.new(), "R%d" % k)
		k += 1
		rn.set_meta("label", r.name)
		mesh_node(rn, r.mesh, "Mesh", mat_world, false)
		if r.has("col"):
			trimesh(body(rn, "Body", r.surface), r.col)
		add_boxes(rn, r.boxes)
		add_lights(rn, r.lights)
		if r.has("pack"):
			add_pack(rn, r.pack, "Pack")

	var tubes := add(wroot, Node3D.new(), "Tunnels")
	k = 0
	for t in s.tubes:
		structure(tubes, t, "T%d" % k)
		k += 1
	var places := add(wroot, Node3D.new(), "Places")
	k = 0
	for p in s.structures:
		structure(places, p, "P%d" % k)
		k += 1

	var halo := mesh_node(wroot, s.halos, "Halos", mat_halo, false)
	if halo:
		halo.extra_cull_margin = 16.0

	var clouds := add(wroot, Node3D.new(), "Clouds")
	k = 0
	for c in s.clouds:
		var mi := mesh_node(clouds, c.mesh, "Cloud%d" % k, mat_cloud, false)
		mi.position = v3(c.pos)
		mi.quaternion = quat(c.rot)
		k += 1

	var water := add(wroot, Node3D.new(), "Water")
	var plane := PlaneMesh.new()
	plane.size = Vector2(520, 520)
	plane.subdivide_width = 39
	plane.subdivide_depth = 39
	var tiles := 6
	for ty in tiles:
		for tx in tiles:
			var mi := MeshInstance3D.new()
			mi.mesh = plane
			mi.material_override = mat_ocean
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3((tx - tiles * 0.5 + 0.5) * 520.0, 0.0, (ty - tiles * 0.5 + 0.5) * 520.0)
			mi.extra_cull_margin = 2.0
			add(water, mi, "Ocean%d_%d" % [tx, ty])
	for L in s.lakes:
		if L.has("mesh"):
			mesh_node(water, L.mesh, "Lake_" + L.name.replace(" ", "_"), mat_lake, false)


# ------------------------------------------------------------------------------ loose assets
func save_loose_meshes(s: Dictionary) -> void:
	var names := []
	for v in s.car.values():
		names.append(v)
	for key in s.critters:
		var v = s.critters[key]
		if v is Array:
			names.append_array(v)
		else:
			names.append(v)
	for n in names:
		ResourceSaver.save(meshes[n], OUT + "meshes/" + n + ".res", ResourceSaver.FLAG_COMPRESS)


func save_map() -> void:
	var f := FileAccess.open(BAKE + "map.rgb", FileAccess.READ)
	var size := f.get_32()
	var img := Image.create_from_data(size, size, false, Image.FORMAT_RGB8, f.get_buffer(size * size * 3))
	img.generate_mipmaps()
	ResourceSaver.save(ImageTexture.create_from_image(img), OUT + "map.res", ResourceSaver.FLAG_COMPRESS)


func save_icons() -> void:
	var dir := DirAccess.open(BAKE + "icons")
	for fn in dir.get_files():
		var f := FileAccess.open(BAKE + "icons/" + fn, FileAccess.READ)
		var size := f.get_32()
		var a := f.get_buffer(size * size)
		var la := PackedByteArray()
		la.resize(size * size * 2)
		for i in size * size:
			la[i * 2] = 255
			la[i * 2 + 1] = a[i]
		var img := Image.create_from_data(size, size, false, Image.FORMAT_LA8, la)
		img.generate_mipmaps()
		ResourceSaver.save(ImageTexture.create_from_image(img), OUT + "icons/" + fn.get_basename() + ".res", ResourceSaver.FLAG_COMPRESS)


func save_audio() -> void:
	var dir := DirAccess.open(BAKE + "audio")
	for fn in dir.get_files():
		var f := FileAccess.open(BAKE + "audio/" + fn, FileAccess.READ)
		var rate := f.get_32()
		var loop := f.get_32()
		var n := f.get_32()
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = rate
		w.stereo = false
		var pcm := f.get_buffer(n * 2)
		if loop == 1:
			# Godot 4.5 reads the sample AT loop_end before wrapping. With loop_end at the last
			# frame + 1 that is one sample past the buffer: harmless on desktop, but on Android the
			# big loops sit against a guard page and the audio thread crashes (SIGSEGV in AudioTrack)
			# the first time a loop wraps. Append a copy of the first sample so that read is real
			# and the wrap stays seamless.
			pcm.append(pcm[0])
			pcm.append(pcm[1])
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = n
		w.data = pcm
		ResourceSaver.save(w, OUT + "audio/" + fn.get_basename() + ".res", ResourceSaver.FLAG_COMPRESS)
