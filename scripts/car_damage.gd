class_name CarDamage
extends Node
## Crash damage for the player's vehicle. The body mesh is copied once so it can be dented
## (vertices pushed in around each hit, with a little crumple noise), scraped (bare metal shows
## through: vertex colors drive the vehicle shader, or are the paint itself on the classic wagon)
## and torn apart: bumpers and wheels come off as loose debris. Lamps break one at a time, and a
## battered engine smokes, stumbles and finally dies. Repairing rebuilds the vehicle.

const DEBRIS_MAX := 14
const DEBRIS_LIFE := 150.0
const METAL := Color(0.5, 0.51, 0.53)
const CELL := 0.4

var car: Car
var parts: Array = []        # {mi, mesh, surfs: [...], dirty}
var albedo_mode := false
var bounds := AABB()
var max_dent := 0.36
var lamps: Array = []        # {pos, side, rear, ok}
var engine := 1.0
var wheel_hp := [1.0, 1.0, 1.0, 1.0]
var wheel_off := [false, false, false, false]
var toe := [0.0, 0.0, 0.0, 0.0]
var camber := [0.0, 0.0, 0.0, 0.0]
var _bend_dir := [0.0, 0.0, 0.0, 0.0]
var bumper_hp := [1.0, 1.0]
var bumper_off := [false, false]
var _bumper_tris: Array = [{}, {}]   # bumper -> "part:surf" -> PackedInt32Array of triangle ids
var _pending: Array = []             # [p, dir, depth, radius, scrape]
var _timer := 0.0
var _clean_timer := 1.0
var _warned_engine := false
static var debris: Array = []        # [RigidBody3D, spawn time]


func setup(c: Car, meshes: Array[MeshInstance3D], albedo: bool) -> void:
	car = c
	albedo_mode = albedo
	var first := true
	for mi in meshes:
		var src: Mesh = mi.mesh
		var am := ArrayMesh.new()
		var part := {"mi": mi, "mesh": am, "surfs": [], "dirty": false}
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n := v.size()
			var idx := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] == null:
				idx.resize(n)
				for i in n:
					idx[i] = i
			else:
				idx = arr[Mesh.ARRAY_INDEX]
			arr[Mesh.ARRAY_INDEX] = idx
			arr[Mesh.ARRAY_TANGENT] = null
			var cols := PackedColorArray()
			var orig := PackedColorArray()
			if albedo and arr[Mesh.ARRAY_COLOR] != null:
				orig = arr[Mesh.ARRAY_COLOR]
				cols = orig.duplicate()
			else:
				cols.resize(n)
				cols.fill(Color(1, 1, 1, 1))
			arr[Mesh.ARRAY_COLOR] = cols
			var mat := mi.get_active_material(si)
			var light: bool = mi.has_meta("light") or (mat is ShaderMaterial and car.light_mats.has(mat))
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var removed := PackedByteArray()
			removed.resize(idx.size() / 3)
			var scr := PackedFloat32Array()
			scr.resize(n)
			var dead := PackedByteArray()
			dead.resize(n)
			var sf := {"arr": arr, "base": v.duplicate(), "verts": v, "nrm": nrm, "cols": cols, "orig": orig,
				"scr": scr, "dead": dead, "idx": idx, "removed": removed, "mat": mat, "light": light, "wind": _winding(v, nrm, idx),
				"grid": _bucket(v)}
			part.surfs.append(sf)
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(si, mat)
			for p in v:
				if first:
					bounds = AABB(p, Vector3.ZERO)
					first = false
				else:
					bounds = bounds.expand(p)
		mi.mesh = am
		parts.append(part)
	max_dent = clampf(bounds.size.x * 0.2, 0.18, 0.42)
	_find_lamps()
	if not car.is_bike:
		_find_bumpers()


## Vertex indices by 0.4 m cell (of the undamaged shape), so a hit only visits what is near it.
static func _bucket(v: PackedVector3Array) -> Dictionary:
	var g := {}
	for i in v.size():
		var p := v[i]
		var c := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
		if g.has(c):
			(g[c] as PackedInt32Array).append(i)
		else:
			g[c] = PackedInt32Array([i])
	return g


## +1 if triangles wind so that (b - a) x (c - a) points along the stored normals, else -1.
static func _winding(v: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array) -> float:
	var score := 0.0
	var t := 0
	while t < idx.size() and t < 600:
		var a := idx[t]
		var fn := (v[idx[t + 1]] - v[a]).cross(v[idx[t + 2]] - v[a])
		score += signf(fn.dot(nrm[a]))
		t += 3
	return 1.0 if score >= 0.0 else -1.0


func _find_lamps() -> void:
	var acc := {}
	var zc := bounds.get_center().z
	for part in parts:
		for sf in part.surfs:
			if not sf.light:
				continue
			for p in sf.verts as PackedVector3Array:
				var side := 0.0 if car.is_bike else (-1.0 if p.x < 0.0 else 1.0)
				var key := "%d:%d" % [int(side), 1 if p.z > zc else 0]
				if not acc.has(key):
					acc[key] = [Vector3.ZERO, 0, side, p.z > zc]
				acc[key][0] += p
				acc[key][1] += 1
	for k in acc:
		var a: Array = acc[k]
		lamps.append({"pos": a[0] / float(a[1]), "side": a[2], "rear": a[3], "ok": true})
	if lamps.is_empty():
		# no lamp material (one texture atlas): the lamps are just places on the nose, but their
		# beams can still be knocked out
		for b in car.beams.get_children():
			var side: float = b.get_meta("side", 0.0)
			var y := bounds.position.y + bounds.size.y * 0.42
			lamps.append({"pos": Vector3(side * bounds.size.x * 0.33, y, bounds.position.z), "side": side, "rear": false, "ok": true})


func _find_bumpers() -> void:
	var depth := clampf(bounds.size.z * 0.075, 0.22, 0.42)
	var ytop := bounds.position.y + bounds.size.y * 0.42
	for b in 2:
		var total := 0
		for pi in parts.size():
			var surfs: Array = parts[pi].surfs
			for si in surfs.size():
				var sf: Dictionary = surfs[si]
				var v: PackedVector3Array = sf.verts
				var idx: PackedInt32Array = sf.idx
				var tris := PackedInt32Array()
				for t in idx.size() / 3:
					var ok := true
					for k in 3:
						var p := v[idx[t * 3 + k]]
						var inside := p.z < bounds.position.z + depth if b == 0 else p.z > bounds.end.z - depth
						if not inside or p.y > ytop:
							ok = false
							break
					if ok:
						tris.append(t)
				if not tris.is_empty():
					_bumper_tris[b]["%d:%d" % [pi, si]] = tris
					total += tris.size()
		if total < 8:
			_bumper_tris[b] = {}


# ------------------------------------------------------------------------------ input from the car
## The hits of one physics step, in car space: [point, dir the body was shoved, strength], strength
## = change of speed at the contact (m/s). Every contact dents the body; each part (engine,
## bumper, lamp, wheel) takes the hardest blow of the step once, however many contacts it had.
func step_hits(hits: Array) -> void:
	var s_front := 0.0
	var s_any := 0.0
	var s_bump := [0.0, 0.0]
	var s_wheel := [0.0, 0.0, 0.0, 0.0]
	for h in hits:
		var p: Vector3 = h[0]
		var dir: Vector3 = h[1]
		var s: float = h[2]
		if s < 1.8:
			continue
		_dent(p, dir, s)
		s_any = maxf(s_any, s)
		if p.z < bounds.position.z + bounds.size.z * 0.35:
			s_front = maxf(s_front, s)
		for b in 2:
			if p.z < bounds.position.z + 0.75 if b == 0 else p.z > bounds.end.z - 0.75:
				s_bump[b] = maxf(s_bump[b], s)
		for L in lamps:
			if L.ok and s > 3.2 and (L.pos as Vector3).distance_to(p) < 0.5 + s * 0.02:
				_break_lamp(L)
		if not car.is_bike:
			for i in 4:
				var c: Vector3 = car.mounts[i] - Vector3(0, car.rest_length * 0.75, 0)
				var d := Vector2(p.x - c.x, p.z - c.z).length()
				# only a blow from the side bends a wheel: scraping the ground or a nose-on crash doesn't
				if d < 0.62 and p.y < c.y + car.radius[i] + 0.3 and absf(dir.x) > 0.55:
					s_wheel[i] = maxf(s_wheel[i], s * absf(dir.x))
	if s_any <= 0.0:
		return
	# engine: hits to the nose, plus a share of any really big one
	var before := engine
	if car.is_bike:
		engine -= maxf(0.0, s_any - 6.0) * 0.02
	else:
		engine -= maxf(0.0, s_front - 3.0) * 0.033 * randf_range(0.85, 1.15)
		engine -= maxf(0.0, s_any - 10.0) * 0.012
	engine = maxf(engine, 0.0)
	if engine <= 0.0 and before > 0.0:
		car.wrecked.emit("engine")
	elif engine < 0.3 and not _warned_engine:
		_warned_engine = true
		car.wrecked.emit("smoke")
	for b in 2:
		if bumper_off[b] or _bumper_tris[b].is_empty() or s_bump[b] <= 0.0:
			continue
		bumper_hp[b] -= maxf(0.0, s_bump[b] - 3.0) * 0.075 * randf_range(0.8, 1.2)
		if bumper_hp[b] <= 0.0:
			_detach_bumper(b, Vector3(0, 0, 1) if b == 0 else Vector3(0, 0, -1))
	for i in 4:
		if s_wheel[i] > 0.0:
			_hurt_wheel(i, maxf(0.0, s_wheel[i] - 6.0) * 0.06)


func _dent(p: Vector3, dir: Vector3, s: float) -> void:
	var k := s - 1.8
	var depth := minf(0.26, k * 0.022)
	var rad := clampf(0.3 + s * 0.035, 0.3, 1.0)
	var scr := clampf(k * 0.12, 0.0, 1.0)
	for h in _pending:
		if (h[0] as Vector3).distance_to(p) < 0.3:
			h[2] = maxf(h[2], depth)
			h[3] = maxf(h[3], rad)
			h[4] = maxf(h[4], scr)
			if h[1] == Vector3.ZERO:
				h[1] = dir.normalized()
			return
	_pending.append([p, dir.normalized(), depth, rad, scr])


## The body sliding along the ground or a wall: paint wears off, no dents.
func scrape(p: Vector3, amount: float) -> void:
	for h in _pending:
		if (h[0] as Vector3).distance_to(p) < 0.3 and h[2] == 0.0:
			h[4] = minf(1.0, h[4] + amount * 0.12)
			return
	_pending.append([p, Vector3.ZERO, 0.0, 0.35, minf(1.0, amount * 0.12)])


## Suspension slammed into its bump stop (a big landing).
func wheel_strain(i: int, comp_vel: float) -> void:
	if not car.is_bike:
		_hurt_wheel(i, (comp_vel - 11.0) * 0.025)


func _hurt_wheel(i: int, amount: float) -> void:
	if amount <= 0.0 or wheel_off[i]:
		return
	wheel_hp[i] -= amount * randf_range(0.8, 1.2)
	# a wheel only looks and pulls bent once it has really been hit (and it bends one way, so it
	# can't jitter about)
	if _bend_dir[i] == 0.0:
		_bend_dir[i] = -1.0 if randf() < 0.5 else 1.0
	var bent := clampf(0.65 - wheel_hp[i], 0.0, 0.65) / 0.65
	toe[i] = _bend_dir[i] * bent * 0.035
	camber[i] = signf(car.mounts[i].x) * bent * 0.12
	if wheel_hp[i] <= 0.0:
		_detach_wheel(i)


func headlamps_ok() -> int:
	var n := 0
	var total := 0
	for L in lamps:
		if not L.rear:
			total += 1
			if L.ok:
				n += 1
	if total == 0:
		return 2
	return n * 2 if total == 1 else n


func lamp_ok_side(side: float) -> bool:
	for L in lamps:
		if not L.rear and (L.side == side or side == 0.0 or L.side == 0.0):
			return L.ok
	return true


# ------------------------------------------------------------------------------ mesh work
func _process(dt: float) -> void:
	_timer -= dt
	if _timer <= 0.0 and not _pending.is_empty():
		_timer = 0.07
		_apply(_pending)
		_pending.clear()
	_clean_timer -= dt
	if _clean_timer <= 0.0:
		_clean_timer = 1.0
		_clean_debris()


static func _crumple(v: Vector3) -> float:
	return fposmod(sin(v.x * 12.9898 + v.y * 78.233 + v.z * 37.719) * 43758.5453, 1.0)


func _apply(hits: Array) -> void:
	for part in parts:
		for sf in part.surfs:
			if _apply_surface(sf, hits):
				part.dirty = true
	_commit_dirty()


func _apply_surface(sf: Dictionary, hits: Array) -> bool:
	var verts: PackedVector3Array = sf.verts
	var base: PackedVector3Array = sf.base
	var scr: PackedFloat32Array = sf.scr
	var grid: Dictionary = sf.grid
	var n := verts.size()
	var touched := PackedByteArray()
	var any := false
	for h in hits:
		var c: Vector3 = h[0]
		var dir: Vector3 = h[1]
		var depth: float = h[2]
		var r: float = h[3]
		var sc: float = h[4]
		# cells of the undamaged shape that can hold a vertex within reach (dents move them up to max_dent)
		var reach := r + max_dent
		var lo := Vector3i(floori((c.x - reach) / CELL), floori((c.y - reach) / CELL), floori((c.z - reach) / CELL))
		var hi := Vector3i(floori((c.x + reach) / CELL), floori((c.y + reach) / CELL), floori((c.z + reach) / CELL))
		var near := PackedInt32Array()
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				for cz in range(lo.z, hi.z + 1):
					var cell = grid.get(Vector3i(cx, cy, cz))
					if cell != null:
						near.append_array(cell)
		for i in near:
			var v := verts[i]
			var d := v - c
			if absf(d.x) > r or absf(d.y) > r or absf(d.z) > r:
				continue
			var dist := d.length()
			if dist >= r:
				continue
			var w := 1.0 - dist / r
			w = w * w * (3.0 - 2.0 * w)
			if not any:
				touched.resize(n)
				any = true
			touched[i] = 1
			if depth > 0.0:
				var nv := v + dir * (depth * w * (0.6 + 0.8 * _crumple(base[i])))
				var off := nv - base[i]
				if off.length() > max_dent:
					nv = base[i] + off.normalized() * max_dent
				verts[i] = nv
			if sc > 0.0:
				scr[i] = maxf(scr[i], minf(1.0, sc * (0.4 + w)))
	if not any:
		return false
	sf.verts = verts
	sf.scr = scr
	_renormal(sf, touched)
	_recolor(sf, touched)
	return true


func _renormal(sf: Dictionary, touched: PackedByteArray) -> void:
	var verts: PackedVector3Array = sf.verts
	var nrm: PackedVector3Array = sf.nrm
	var idx: PackedInt32Array = sf.idx
	var wind: float = sf.wind
	var accum := {}
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if touched[a] == 0 and touched[b] == 0 and touched[c] == 0:
			continue
		var fn := (verts[b] - verts[a]).cross(verts[c] - verts[a]) * wind
		for k in [a, b, c]:
			accum[k] = accum.get(k, Vector3.ZERO) + fn
	for k in accum:
		var v: Vector3 = accum[k]
		if v.length_squared() > 1e-12:
			nrm[k] = v.normalized()
	sf.nrm = nrm


func _recolor(sf: Dictionary, touched: PackedByteArray) -> void:
	var verts: PackedVector3Array = sf.verts
	var base: PackedVector3Array = sf.base
	var scr: PackedFloat32Array = sf.scr
	var dead: PackedByteArray = sf.dead
	var cols: PackedColorArray = sf.cols
	var orig: PackedColorArray = sf.orig
	for i in verts.size():
		if touched.size() > 0 and touched[i] == 0:
			continue
		var dent := clampf((verts[i] - base[i]).length() / max_dent, 0.0, 1.0)
		if albedo_mode and orig.size() > i:
			var o := orig[i]
			var c := o.lerp(Color(METAL.r, METAL.g, METAL.b, o.a), scr[i] * 0.8)
			var k := 1.0 - dent * 0.35
			c = Color(c.r * k, c.g * k, c.b * k, o.a)
			if dead[i] != 0:
				c = Color(0.05, 0.05, 0.06, o.a)
			cols[i] = c
		else:
			cols[i] = Color(1.0 - scr[i], 1.0 - dent, 0.0 if dead[i] != 0 else 1.0, 1.0)
	sf.cols = cols


func _commit_dirty() -> void:
	for part in parts:
		if part.dirty:
			part.dirty = false
			_commit(part)


func _commit(part: Dictionary) -> void:
	var m: ArrayMesh = part.mesh
	m.clear_surfaces()
	var si := 0
	for sf in part.surfs:
		var arr: Array = sf.arr
		arr[Mesh.ARRAY_VERTEX] = sf.verts
		arr[Mesh.ARRAY_NORMAL] = sf.nrm
		arr[Mesh.ARRAY_COLOR] = sf.cols
		var idx: PackedInt32Array = sf.idx
		var removed: PackedByteArray = sf.removed
		var live := PackedInt32Array()
		if removed.count(1) > 0:
			for t in removed.size():
				if removed[t] == 0:
					live.append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
			if live.is_empty():
				live = PackedInt32Array([0, 0, 0])   # keep the surface (materials are per index)
		else:
			live = idx
		arr[Mesh.ARRAY_INDEX] = live
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(si, sf.mat)
		si += 1


func _break_lamp(L: Dictionary) -> void:
	L.ok = false
	var zc := bounds.get_center().z
	for part in parts:
		for sf in part.surfs:
			if not sf.light:
				continue
			var verts: PackedVector3Array = sf.verts
			var dead: PackedByteArray = sf.dead
			var touched := PackedByteArray()
			touched.resize(verts.size())
			var any := false
			for i in verts.size():
				var p := verts[i]
				if (p.z > zc) != L.rear:
					continue
				if L.side != 0.0 and signf(p.x) != L.side:
					continue
				dead[i] = 1
				touched[i] = 1
				any = true
			sf.dead = dead
			if any:
				_recolor(sf, touched)
				part.dirty = true
	_commit_dirty()


# ------------------------------------------------------------------------------ parts coming off
func _detach_bumper(b: int, dir: Vector3) -> void:
	bumper_off[b] = true
	var piece := ArrayMesh.new()
	var pts := PackedVector3Array()
	var center := Vector3.ZERO
	var count := 0
	var pieces: Array = []
	for key in _bumper_tris[b]:
		var ps: PackedStringArray = (key as String).split(":")
		var part: Dictionary = parts[int(ps[0])]
		var sf: Dictionary = part.surfs[int(ps[1])]
		var tris: PackedInt32Array = _bumper_tris[b][key]
		var verts: PackedVector3Array = sf.verts
		var idx: PackedInt32Array = sf.idx
		var removed: PackedByteArray = sf.removed
		var arr: Array = sf.arr
		var uv = arr[Mesh.ARRAY_TEX_UV]
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pc := PackedColorArray()
		var pu := PackedVector2Array()
		var nrm: PackedVector3Array = sf.nrm
		var cols: PackedColorArray = sf.cols
		for t in tris:
			if removed[t] != 0:
				continue
			removed[t] = 1
			for k in 3:
				var vi := idx[t * 3 + k]
				pv.append(verts[vi])
				pn.append(nrm[vi])
				var c := cols[vi]
				if sf.light:
					c = Color(0.05, 0.05, 0.06, c.a) if albedo_mode else Color(c.r, c.g, 0.0, 1.0)
				pc.append(c)
				if uv != null:
					pu.append((uv as PackedVector2Array)[vi])
				center += verts[vi]
				count += 1
		sf.removed = removed
		part.dirty = true
		if not pv.is_empty():
			pieces.append([pv, pn, pc, pu if uv != null else null, sf.mat])
	_commit_dirty()
	if count == 0:
		return
	center /= float(count)
	for pc in pieces:
		var pv: PackedVector3Array = pc[0]
		for i in pv.size():
			pv[i] -= center
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pv
		a[Mesh.ARRAY_NORMAL] = pc[1]
		a[Mesh.ARRAY_COLOR] = pc[2]
		a[Mesh.ARRAY_TEX_UV] = pc[3]
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		piece.surface_set_material(piece.get_surface_count() - 1, pc[4])
		var stride := maxi(1, pv.size() / 90)
		for i in range(0, pv.size(), stride):
			pts.append(pv[i])
	# lamps that were part of it are gone
	for L in lamps:
		if L.ok and L.rear == (b == 1) and (L.pos.z < bounds.position.z + 0.5 if b == 0 else L.pos.z > bounds.end.z - 0.5):
			_break_lamp(L)
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var push := car.global_basis * (dir * 1.5) + Vector3.UP * 1.2
	_spawn(piece, null, shape, center, 16.0, push, Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3)))
	car.wrecked.emit("bumper")


func _detach_wheel(i: int) -> void:
	wheel_off[i] = true
	for w in car.vis_wheels:
		if not (w.mounts as Array).has(i):
			continue
		var pivot: Node3D = w.pivot
		if not pivot.visible:
			continue
		pivot.visible = false
		var holder := Node3D.new()
		for c in pivot.get_children():
			if c is MeshInstance3D:
				var copy := (c as MeshInstance3D).duplicate() as MeshInstance3D
				copy.transform = (c as Node3D).transform
				holder.add_child(copy)
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(0.2, float(w.r))
		cyl.height = maxf(0.12, float(w.w))
		var local := car.model.transform * pivot.transform
		var spin := car.global_basis.x * (-car.speed / maxf(0.2, float(w.r)))
		_spawn(null, holder, cyl, local.origin, 22.0, car.global_basis * Vector3(signf(car.mounts[i].x) * 2.0, 1.0, 0.0), spin, true)
	car.wrecked.emit("wheel")


func _spawn(mesh: Mesh, holder: Node3D, shape: Shape3D, local_pos: Vector3, m: float, push: Vector3, spin: Vector3, wheel := false) -> void:
	var rb := RigidBody3D.new()
	rb.mass = m
	rb.collision_layer = Car.LOOSE_LAYER
	rb.collision_mask = 1 | 2 | Car.LOOSE_LAYER
	rb.continuous_cd = true
	rb.set_meta("debris", true)
	rb.set_meta("surface", "Wood")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.15
	rb.physics_material_override = pm
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		rb.add_child(mi)
	if holder != null:
		rb.add_child(holder)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	if wheel:
		cs.rotation = Vector3(0, 0, PI * 0.5)
	rb.add_child(cs)
	var parent := car.get_parent()
	parent.add_child(rb)
	var gp := car.global_transform * local_pos
	rb.global_transform = Transform3D(car.global_basis, gp)
	rb.linear_velocity = car._point_velocity(gp) + push
	rb.angular_velocity = car.angular_velocity + spin
	rb.add_collision_exception_with(car)
	var tree := get_tree()
	if tree != null:
		var wcar: WeakRef = weakref(car)
		var wrb: WeakRef = weakref(rb)
		tree.create_timer(0.7).timeout.connect(func() -> void:
			var a = wrb.get_ref()
			var b = wcar.get_ref()
			if a != null and b != null:
				(a as RigidBody3D).remove_collision_exception_with(b))
	debris.append([rb, Time.get_ticks_msec() / 1000.0])
	while debris.size() > DEBRIS_MAX:
		var old: Array = debris.pop_front()
		if is_instance_valid(old[0]):
			(old[0] as Node).queue_free()


func _clean_debris() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var cp := car.global_position
	var keep: Array = []
	for d in debris:
		var rb = d[0]
		if not is_instance_valid(rb):
			continue
		var p: Vector3 = (rb as Node3D).global_position
		if now - float(d[1]) > DEBRIS_LIFE or p.distance_to(cp) > 220.0 or p.y < -60.0:
			(rb as Node).queue_free()
		else:
			keep.append(d)
	debris = keep
