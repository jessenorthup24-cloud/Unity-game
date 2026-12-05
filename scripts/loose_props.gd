class_name LooseProps
extends Node3D
## Loose objects of the island (rocks, logs, hay bales, barrels, fences, chairs...): baked as
## pack instances with collide == 3 and drawn with the rest of the MultiMeshes. Near the car each
## one becomes a real RigidBody3D with a mass that fits what it is, frozen in place (so it stays
## exactly where it was put, even on a slope) until something touches it. Then it is free: it
## gets shoved, rolls and tumbles under gravity, and a heavy one can stop or flip the car.
## Far away again, a settled object goes back into its MultiMesh where it now lies.

const CELL := 32.0
const NEAR := 46.0
const FAR := 64.0
const MAX_ACTIVE := 260
const LIGHT_LAYER := 16      # too light to hold up a wheel: the car body hits them, the wheels don't
const LIGHT_KG := 40.0

## kg for props (scaled by scale^3); rocks and logs use their volume instead
const MASS := {
	"barrel": 150.0, "bucket": 3.0, "beach_ball": 0.4, "camp_chair": 4.0, "deck_chair": 7.0,
	"hay_roll": 280.0, "hay_stack": 420.0, "lantern": 1.5, "lifebuoy": 2.5, "sled": 9.0,
	"slalom_flag": 3.0, "surfboard_a": 5.0, "surfboard_b": 7.0, "wagon_wheel": 28.0,
	"wheelbarrow": 24.0, "wood_pile": 320.0, "log_pile": 650.0, "signpost": 35.0, "scarecrow": 14.0,
	"snowman": 160.0, "fence_rail": 28.0, "picket_fence": 20.0, "picket_gate": 16.0, "canoe": 32.0,
	"sleeping_bag": 2.0, "umbrella_a": 9.0, "umbrella_b": 9.0, "log_bench": 70.0, "sandcastle": 30.0,
	"hitching_post": 45.0, "cart_blue": 120.0, "cart_red": 120.0, "cart_popcorn": 90.0,
}
const DENSITY := {"rock": 2600.0 * 0.42, "log": 650.0 * 0.62}

static var inst: LooseProps

var car: Car
var mat: Material
var ids: Array[String] = []
var meshes: Array[Mesh] = []
var kinds: PackedStringArray = []
# per object
var obj_id := PackedInt32Array()       # index into ids
var obj_xf: Array[Transform3D] = []   # current pose (with scale)
var obj_mm: Array[MultiMesh] = []
var obj_mi := PackedInt32Array()
var obj_mass := PackedFloat32Array()
var obj_home: Array[Transform3D] = []
var grid := {}                         # Vector2i -> PackedInt32Array
var active := {}                       # obj -> RigidBody3D
var _shape_cache := {}
var _timer := 0.0


static func wake(rb: RigidBody3D) -> void:
	if rb.freeze:
		rb.freeze = false
	rb.sleeping = false


func setup(world: Node, c: Car) -> int:
	inst = self
	car = c
	mat = load("res://materials/world.tres")
	var id_index := {}
	for n in world.find_children("Pack", "Node3D", true, false):
		if not n.has_meta("pack_items"):
			continue
		var items: Dictionary = n.get_meta("pack_items")
		for id in items.keys():
			var a: PackedFloat32Array = items[id]
			var mmi := n.get_node_or_null(NodePath(String(id))) as MultiMeshInstance3D
			if mmi == null:
				continue
			for i in a.size() / 6:
				var b := i * 6
				if int(a[b + 5]) != 3:
					continue
				if not id_index.has(id):
					id_index[id] = ids.size()
					ids.append(id)
					meshes.append(mmi.multimesh.mesh)
					kinds.append(_kind(id))
				var k: int = id_index[id]
				var s := a[b + 4]
				var xf := Transform3D(Basis(Vector3.UP, a[b + 3]).scaled(Vector3.ONE * s), Vector3(a[b], a[b + 1], a[b + 2]))
				var o := obj_id.size()
				obj_id.append(k)
				obj_xf.append(xf)
				obj_home.append(xf)
				obj_mm.append(mmi.multimesh)
				obj_mi.append(i)
				obj_mass.append(_mass(id, k, s))
				_grid_add(o, xf.origin)
	return obj_id.size()


func _kind(id: String) -> String:
	if id.contains("rock") or id.begins_with("pebble") or id == "sand_slab":
		return "rock"
	if id.begins_with("log_") and id != "log_pile" and id != "log_bench":
		return "log"
	return "prop"


func _mass(id: String, k: int, s: float) -> float:
	var kind := kinds[k]
	if DENSITY.has(kind):
		var sz := meshes[k].get_aabb().size * s
		return clampf(sz.x * sz.y * sz.z * float(DENSITY[kind]), 15.0, 60000.0)
	return float(MASS.get(id, 60.0)) * s * s * s


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _grid_add(o: int, p: Vector3) -> void:
	var c := _cell(p)
	if not grid.has(c):
		grid[c] = PackedInt32Array()
	var arr: PackedInt32Array = grid[c]
	arr.append(o)
	grid[c] = arr


func _grid_move(o: int, from: Vector3, to: Vector3) -> void:
	var a := _cell(from)
	var b := _cell(to)
	if a == b:
		return
	var arr: PackedInt32Array = grid.get(a, PackedInt32Array())
	var at := arr.find(o)
	if at >= 0:
		arr.remove_at(at)
		grid[a] = arr
	_grid_add(o, to)


func _physics_process(dt: float) -> void:
	if car == null:
		return
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = 0.12
	var cp := car.global_position
	var r := int(ceil(NEAR / CELL))
	var cc := _cell(cp)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var arr = grid.get(cc + Vector2i(dx, dz))
			if arr == null:
				continue
			for o in arr as PackedInt32Array:
				if active.has(o):
					continue
				if obj_xf[o].origin.distance_squared_to(cp) < NEAR * NEAR:
					_activate(o)
	# send settled things far away back to their MultiMesh
	var drop: Array[int] = []
	for o in active:
		var rb: RigidBody3D = active[o]
		var d := rb.global_position.distance_to(cp)
		if rb.global_position.y < -80.0:
			drop.append(o)
		elif d > FAR and (rb.freeze or rb.sleeping or rb.linear_velocity.length() < 0.05 or d > 220.0):
			drop.append(o)
	if active.size() - drop.size() > MAX_ACTIVE:
		var far: Array = []
		for o in active:
			if not drop.has(o) and (active[o] as RigidBody3D).freeze:
				far.append([(active[o] as RigidBody3D).global_position.distance_squared_to(cp), o])
		far.sort_custom(func(a, b) -> bool: return a[0] > b[0])
		for k in mini(far.size(), active.size() - drop.size() - MAX_ACTIVE):
			drop.append(far[k][1])
	for o in drop:
		_deactivate(o)


func _shape(k: int, s: float) -> Shape3D:
	var ss := snappedf(s, 0.05)
	var key := "%d@%.2f" % [k, ss]
	if _shape_cache.has(key):
		return _shape_cache[key]
	var m := meshes[k]
	var seen := {}
	var pts := PackedVector3Array()
	var aabb := m.get_aabb()
	# the bottom few cm sit in the ground: flatten them so a freed object doesn't pop up
	var floor_y := aabb.position.y + minf(0.06, aabb.size.y * 0.1)
	for si in m.get_surface_count():
		var v: PackedVector3Array = m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for p in v:
			var q := Vector3(p.x, maxf(p.y, floor_y), p.z) * ss
			var key2 := Vector3i(roundi(q.x * 40.0), roundi(q.y * 40.0), roundi(q.z * 40.0))
			if seen.has(key2):
				continue
			seen[key2] = true
			pts.append(q)
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	_shape_cache[key] = shape
	return shape


func _activate(o: int) -> void:
	var k := obj_id[o]
	var xf := obj_xf[o]
	var s := xf.basis.get_scale().x
	var rb := RigidBody3D.new()
	rb.mass = obj_mass[o]
	var light := rb.mass < LIGHT_KG
	rb.collision_layer = LIGHT_LAYER if light else Car.LOOSE_LAYER
	rb.collision_mask = 1 | 2 | Car.LOOSE_LAYER | LIGHT_LAYER
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.freeze = true
	rb.can_sleep = true
	rb.set_meta("loose", o)
	rb.set_meta("surface", "Rock" if kinds[k] == "rock" else "Wood")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8 if kinds[k] == "rock" else 0.6
	pm.bounce = 0.05
	rb.physics_material_override = pm
	rb.angular_damp = 0.4
	var mi := MeshInstance3D.new()
	mi.mesh = meshes[k]
	mi.material_override = mat
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if rb.mass > 200.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = _shape(k, s)
	rb.add_child(cs)
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	active[o] = rb
	# hide the instance (zero scale at the same spot keeps the MultiMesh bounds)
	obj_mm[o].set_instance_transform(obj_mi[o], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf.origin))


func _deactivate(o: int) -> void:
	var rb: RigidBody3D = active[o]
	active.erase(o)
	var s := obj_xf[o].basis.get_scale().x
	var xf := Transform3D(rb.global_basis.orthonormalized().scaled(Vector3.ONE * s), rb.global_position)
	if rb.global_position.y < -80.0:
		xf = obj_home[o]
	_grid_move(o, obj_xf[o].origin, xf.origin)
	obj_xf[o] = xf
	obj_mm[o].set_instance_transform(obj_mi[o], xf)
	rb.queue_free()


func count_active() -> int:
	return active.size()
