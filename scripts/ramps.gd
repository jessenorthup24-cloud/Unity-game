class_name Ramps
extends Node3D
## Jump ramps around the island: kickers on the shoulder of straight road stretches (so traffic
## never hits them and you choose to take them) and a few big ones out in the desert. Each is a
## striped wedge with a buried skirt so it sits flush on uneven ground, and a short line of coins
## floats over the landing as a reward for the jump.

const LEN := 10.0       # along the run-up, meters
const WIDE := 6.0
const RISE := 2.3       # lip height
const SKIRT := 2.5      # how far the sides and back go below the base, so slopes never show a gap

var coin_spots: Array[Vector3] = []
var spots: Array[Transform3D] = []
var _mat: ShaderMaterial


func setup() -> int:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/lowpoly.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	_on_roads(rng)
	_in_desert(rng)
	var small := _wedge_mesh(1.0)
	var big := _wedge_mesh(1.45)
	for xf in spots:
		var k: float = xf.basis.get_scale().x
		var b := Basis(xf.basis.get_rotation_quaternion())
		_spawn(Transform3D(b, xf.origin), big if k > 1.2 else small, 1.45 if k > 1.2 else 1.0)
	return spots.size()


func _near_place(p: Vector3, r: float) -> bool:
	for pl in WorldData.places:
		if Vector2(pl.x - p.x, pl.z - p.z).length() < r:
			return true
	return false


func _far_from_others(p: Vector3, r: float) -> bool:
	for s in spots:
		if s.origin.distance_to(p) < r:
			return false
	return true


## True when the footprint is fairly level (the wedge would otherwise float or dig in).
func _flat_enough(c: Vector3, f: Vector3, rt: Vector3, sc: float) -> bool:
	var lo := 1e9
	var hi := -1e9
	for a: float in [-0.5, 0.5]:
		for b: float in [-0.5, 0.5]:
			var q := c + f * (a * LEN * sc) + rt * (b * WIDE * sc)
			var h := WorldData.ground_height(q.x, q.z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo < 1.3 * sc


func _dry(p: Vector3) -> bool:
	return WorldData.lake_at(p.x, p.z, 8.0) == null and WorldData.ground_height(p.x, p.z) > WorldData.sea + 1.0


## Kickers just off the asphalt on straight, level stretches, alternating sides.
func _on_roads(rng: RandomNumberGenerator) -> void:
	var side := 1.0
	for r in WorldData.roads:
		if r.kind == "Rail":
			continue
		var p: PackedVector3Array = r.p
		var dir: PackedVector2Array = r.dir
		var span: PackedByteArray = r.span
		var hw: float = r.half_width
		var i := rng.randi_range(30, 90)
		while i < p.size() - 30:
			var ok := true
			# straight for about 24 m behind and 12 m ahead, on solid ground
			for k in range(-12, 7, 3):
				var j := i + k
				if span[j] != 0 or dir[j].dot(dir[i]) < 0.97:
					ok = false
					break
			var d := dir[i]
			var f := Vector3(d.x, 0.0, d.y).normalized()
			var rt := Vector3(-f.z, 0.0, f.x)
			var c := p[i] + rt * side * (hw + 2.2 + WIDE * 0.5)
			if ok and not _near_place(c, 70.0) and _far_from_others(c, 150.0) and _dry(c) and _flat_enough(c, f, rt, 1.0) \
					and WorldData.tube_at(c + Vector3.UP * 2.0) == null and WorldData.road_dist(c.x, c.z) > 4.0:
				# face the traffic on that side of the road (drive on the right)
				_add_spot(c, f * side, 1.0)
				side = -side
				i += rng.randi_range(130, 220)
			else:
				i += 6


## A few big ramps out in the open desert, pointing across the dunes.
func _in_desert(rng: RandomNumberGenerator) -> void:
	var made := 0
	var tries := 0
	while made < 9 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-WorldData.half * 0.85, WorldData.half * 0.85)
		var z := rng.randf_range(-WorldData.half * 0.85, WorldData.half * 0.85)
		var w := WorldData.weights(x, z)
		if w[0] < 0.7 or WorldData.road_dist(x, z) < 25.0:
			continue
		var c := Vector3(x, 0, z)
		var a := rng.randf() * TAU
		var f := Vector3(sin(a), 0, cos(a))
		var rt := Vector3(-f.z, 0.0, f.x)
		if _near_place(c, 90.0) or not _far_from_others(c, 140.0) or not _dry(c) or not _flat_enough(c, f, rt, 1.45):
			continue
		_add_spot(c, f, 1.45)
		made += 1


func _add_spot(c: Vector3, f: Vector3, sc: float) -> void:
	# base height: the lowest corner of the run-up end, so the start is flush with the ground
	var rt := Vector3(-f.z, 0.0, f.x)
	var y := 1e9
	for b: float in [-0.5, 0.5]:
		var q := c - f * (LEN * sc * 0.5) + rt * (b * WIDE * sc)
		y = minf(y, WorldData.ground_height(q.x, q.z))
	var o := Vector3(c.x, y - 0.05, c.z)
	var xf := Transform3D(Basis.looking_at(f, Vector3.UP).scaled(Vector3.ONE * sc), o)
	spots.append(xf)
	# coins over the landing
	var lip := o + f * (LEN * sc * 0.5)
	for k in 3:
		var dist: float = (6.0 + k * 5.0) * sc
		var g := lip + f * dist
		var gh := WorldData.ground_height(g.x, g.z)
		coin_spots.append(Vector3(g.x, maxf(gh + 1.2, lip.y + RISE * sc + float([1.6, 2.2, 1.4][k]) * sc), g.z))


func _spawn(xf: Transform3D, mesh: ArrayMesh, sc: float) -> void:
	var body := StaticBody3D.new()
	body.transform = xf
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var L := LEN * sc * 0.5
	var W := WIDE * sc * 0.5
	var H := RISE * sc
	shape.points = PackedVector3Array([
		Vector3(-W, 0, L), Vector3(W, 0, L), Vector3(-W, H, -L), Vector3(W, H, -L),
		Vector3(-W, -SKIRT, -L), Vector3(W, -SKIRT, -L), Vector3(-W, -SKIRT, L), Vector3(W, -SKIRT, L)])
	cs.shape = shape
	body.add_child(cs)


## The wedge: striped deck (yellow and charcoal), steel side plates, a dark back face and a
## skirt below the base. Built in local space, scaled by sc; -Z is the jump direction.
func _wedge_mesh(sc: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := LEN * sc * 0.5
	var W := WIDE * sc * 0.5
	var H := RISE * sc
	var stripes := 8
	var yellow := Color(1.0, 0.78, 0.16, 1.0)
	var dark := Color(0.16, 0.17, 0.19, 1.0)
	var steel := Color(0.55, 0.58, 0.62, 1.0)
	var back := Color(0.3, 0.32, 0.36, 1.0)
	# deck, in bands from the start (z = +L, y = 0) up to the lip (z = -L, y = H)
	for s in stripes:
		var t0 := s / float(stripes)
		var t1 := (s + 1) / float(stripes)
		var a := Vector3(-W, H * t0, lerpf(L, -L, t0))
		var b := Vector3(W, H * t0, lerpf(L, -L, t0))
		var c := Vector3(W, H * t1, lerpf(L, -L, t1))
		var d := Vector3(-W, H * t1, lerpf(L, -L, t1))
		_quad(st, a, b, c, d, yellow if s % 2 == 0 else dark)
	# a raised lip strip at the top edge
	_quad(st, Vector3(-W, H, -L), Vector3(W, H, -L), Vector3(W, H + 0.12, -L + 0.35), Vector3(-W, H + 0.12, -L + 0.35), yellow)
	# side plates (triangle plus skirt)
	for sx: float in [-1.0, 1.0]:
		var x: float = W * sx
		var p0 := Vector3(x, -SKIRT, L)
		var p1 := Vector3(x, 0, L)
		var p2 := Vector3(x, H, -L)
		var p3 := Vector3(x, -SKIRT, -L)
		if sx > 0.0:
			_quad(st, p0, p3, p2, p1, steel)
		else:
			_quad(st, p0, p1, p2, p3, steel)
	# back face under the lip
	_quad(st, Vector3(W, -SKIRT, -L), Vector3(-W, -SKIRT, -L), Vector3(-W, H, -L), Vector3(W, H, -L), back)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	# counter-clockwise when seen from the front (Godot culls clockwise back faces)
	for v: Vector3 in [a, c, b, a, d, c]:
		st.set_color(col)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(v)
