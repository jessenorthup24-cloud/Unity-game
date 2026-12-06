class_name PackLib
## Meshes of the licensed low-poly pack, baked to the world's vertex format by
## tools/blender/export_pack.py (packs/pack.bin, shipped inside private_assets.bin).

static func load_meshes(path: String) -> Dictionary:
	var meshes := {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return meshes
	f.get_32()
	while f.get_position() < f.get_length():
		var mname := f.get_buffer(f.get_32()).get_string_from_utf8()
		f.get_32()
		var n := f.get_32()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v3(f.get_buffer(n * 12))
		arr[Mesh.ARRAY_NORMAL] = _v3(f.get_buffer(n * 12))
		arr[Mesh.ARRAY_COLOR] = _col(f.get_buffer(n * 16))
		arr[Mesh.ARRAY_TEX_UV] = _v2(f.get_buffer(n * 8))
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.resource_name = mname
		meshes[mname] = m
	return meshes


static func _v3(b: PackedByteArray) -> PackedVector3Array:
	return b.to_vector3_array()


static func _v2(b: PackedByteArray) -> PackedVector2Array:
	return b.to_vector2_array()


static func _col(b: PackedByteArray) -> PackedColorArray:
	return b.to_color_array()


## Builds the MultiMeshes of every pack node under `root` (instance lists baked as metadata).
static func spawn_all(root: Node) -> int:
	var mat: Material = load("res://materials/world.tres")
	var cache := {}
	var count := 0
	for n in root.find_children("Pack", "Node3D", true, false):
		if not n.has_meta("pack_items"):
			continue
		var items: Dictionary = n.get_meta("pack_items")
		var small: Array = n.get_meta("pack_small", [])
		for id in items.keys():
			if not cache.has(id):
				var path := "res://world/pack/%s.res" % id
				cache[id] = load(path) if ResourceLoader.exists(path) else null
			if cache[id] == null:
				continue
			var a: PackedFloat32Array = items[id]
			var cnt := a.size() / 6
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = cache[id]
			mm.instance_count = cnt
			for i in cnt:
				var b := i * 6
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a[b + 3]).scaled(Vector3.ONE * a[b + 4]), Vector3(a[b], a[b + 1], a[b + 2])))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = id
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small.has(id) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			n.add_child(mmi)
			count += cnt
	return count


## World positions of every placed copy of a pack item (from the baked instance lists, so it
## works before or without a renderer).
static func positions(root: Node, id: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in root.find_children("Pack", "Node3D", true, false):
		if not n.has_meta("pack_items"):
			continue
		var items: Dictionary = n.get_meta("pack_items")
		if not items.has(id):
			continue
		var a: PackedFloat32Array = items[id]
		var xf := (n as Node3D).global_transform
		for i in range(0, a.size(), 6):
			out.append(xf * Vector3(a[i], a[i + 1], a[i + 2]))
	return out
