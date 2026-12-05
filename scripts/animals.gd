class_name Animals
## The animated animal pack (res://animals/*.glb, shipped inside private_assets.bin): loading,
## sizing to real-world proportions and the game's flat-shaded look.

## body length in metres (nose to tail) and how the species behaves
const SPECIES := {
	"Deer": {"len": 1.8, "wild": true, "run": 11.0},
	"Stag": {"len": 2.0, "wild": true, "run": 11.0},
	"Fox": {"len": 1.0, "wild": true, "run": 9.0},
	"Wolf": {"len": 1.5, "wild": true, "run": 10.0},
	"Cow": {"len": 2.4, "wild": false, "run": 5.0},
	"Bull": {"len": 2.6, "wild": false, "run": 6.0},
	"Horse": {"len": 2.3, "wild": false, "run": 10.0},
	"Horse_White": {"len": 2.3, "wild": false, "run": 10.0},
	"Donkey": {"len": 1.9, "wild": false, "run": 6.0},
	"Alpaca": {"len": 1.6, "wild": false, "run": 6.0},
	"Husky": {"len": 1.1, "wild": false, "run": 8.0},
	"ShibaInu": {"len": 0.85, "wild": false, "run": 7.0},
}

static var _scenes := {}
static var _mats := {}


static func available(species: String) -> bool:
	return ResourceLoader.exists("res://animals/%s.glb" % species)


class Animal:
	var node: Node3D
	var player: AnimationPlayer
	var species: String

	func play(n: String, blend := 0.25, speed := 1.0) -> void:
		if player == null or not player.has_animation(n):
			return
		if player.current_animation != n:
			player.play(n, blend, speed)
		else:
			player.speed_scale = speed

	func has(n: String) -> bool:
		return player != null and player.has_animation(n)


static func make(species: String) -> Animal:
	if not _scenes.has(species):
		_scenes[species] = load("res://animals/%s.glb" % species)
	var inst: Node3D = (_scenes[species] as PackedScene).instantiate()
	var root := Node3D.new()
	root.name = species
	root.add_child(inst)
	var player := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si in m.mesh.get_surface_count():
			var src := m.get_active_material(si)
			m.set_surface_override_material(si, _material(src))
	# scale so the body length matches the species
	var ab := bounds(root)
	var length := maxf(ab.size.x, ab.size.z)
	var target: float = SPECIES.get(species, {}).get("len", 1.5)
	inst.scale = Vector3.ONE * (target / maxf(length, 0.01))
	inst.position.y = -ab.position.y * inst.scale.y
	if player != null:
		for n in player.get_animation_list():
			var an := player.get_animation(n)
			if n.begins_with("Idle") or n == "Walk" or n == "Gallop" or n == "Eating":
				an.loop_mode = Animation.LOOP_LINEAR
	var a := Animal.new()
	a.node = root
	a.player = player
	a.species = species
	return a


static func bounds(n: Node) -> AABB:
	var ab := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := (n as Node3D).global_transform.affine_inverse() * m.global_transform if n.is_inside_tree() and m.is_inside_tree() else _rel(n, m)
		var b := t * m.mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	return ab


static func _rel(root: Node, m: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p: Node = m
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _material(src: Material) -> Material:
	if _mats.has(src):
		return _mats[src]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/vehicle.gdshader")
	var c := Color(0.8, 0.8, 0.8)
	if src is BaseMaterial3D:
		c = (src as BaseMaterial3D).albedo_color
	m.set_shader_parameter("tint", Vector4(c.r, c.g, c.b, 1.0))
	m.set_shader_parameter("albedo_tex", preload("res://materials/white.png") if ResourceLoader.exists("res://materials/white.png") else null)
	_mats[src] = m
	return m
