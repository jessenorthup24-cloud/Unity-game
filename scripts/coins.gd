class_name Coins
extends Node3D
## Gold coins all over the island, and coins earned by driving well.
## Pickups are placed, not sprinkled: a short line every couple of hundred metres of road, a trail
## of coins over hill crests off-road (where you'd catch air anyway) and rings at the places to find.
## A collected coin comes back RESPAWN seconds later. They are drawn as MultiMeshes in 128 m
## buckets (each fades out past VIEW m) and spin in the shader, so they cost almost nothing.
## Earnings: catching air, drifting and holding a high speed, each paid when the trick ends and
## only if it ends without a crash (a hard hit or a wreck loses what was building up).

const VALUE := 10
const RESPAWN := 300.0
const PICK_R := 3.6
const CELL := 32.0
const BUCKET := 128.0
const VIEW := 240.0
const SEED := 20261206

var game: Game
var car: Car
var pos := PackedVector3Array()
var back_at := PackedFloat32Array()   # 0 = there; otherwise the time it comes back
var mm_of: Array[MultiMesh] = []
var mm_idx := PackedInt32Array()
var grid := {}                         # Vector2i -> PackedInt32Array
var _gone: Array[int] = []
var _clock := 0.0
var _respawn_timer := 0.0

# tricks in progress
var _drift_t := 0.0
var _drift_off := 0.0
var _speed_t := 0.0
var _speed_off := 0.0
var _air_pending := 0      # coins for a jump, paid once the landing is clean
var _air_wait := 0.0
var _crash_cool := 0.0


func setup(g: Game) -> int:
	game = g
	car = g.car
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_place_on_roads(rng)
	_place_offroad(rng)
	_place_at_places()
	if g.ramps:
		for p in g.ramps.coin_spots:
			_add(p)
	back_at.resize(pos.size())
	_build_meshes()
	car.impact.connect(_on_impact)
	car.wrecked.connect(func(_w: String) -> void: _crash())
	car.landed.connect(_on_landed)
	return pos.size()


# ------------------------------------------------------------------------------ placement
func _add(p: Vector3) -> void:
	if not WorldData.in_world(p.x, p.z, 10.0):
		return
	var i := pos.size()
	pos.append(p)
	var c := _cell(p)
	if not grid.has(c):
		grid[c] = PackedInt32Array()
	var arr: PackedInt32Array = grid[c]
	arr.append(i)
	grid[c] = arr


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## A line of five coins every 180-280 m of road, weaving between the lanes, in tunnels and on
## bridges too (the road's own height, not the ground's).
func _place_on_roads(rng: RandomNumberGenerator) -> void:
	for r in WorldData.roads:
		if r.kind == "Rail":
			continue
		var p: PackedVector3Array = r.p
		var dir: PackedVector2Array = r.dir
		var hw: float = r.half_width
		var i := rng.randi_range(10, 40)
		while i < p.size() - 12:
			var side := rng.randf_range(-0.55, 0.55) * hw
			for k in 5:
				var j := i + k * 3
				var d := dir[j]
				var rt := Vector3(-d.y, 0.0, d.x)
				_add(p[j] + rt * side + Vector3.UP * 1.0)
			i += rng.randi_range(90, 140)   # samples are 2 m apart


## Short trails of coins over hill crests and rises off-road, away from water and roads: a reason
## to leave the road and take the jump, without coins in every field.
func _place_offroad(rng: RandomNumberGenerator) -> void:
	var h := WorldData.half - 30.0
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 20000:
		tries += 1
		var x := rng.randf_range(-h, h)
		var z := rng.randf_range(-h, h)
		var g := WorldData.ground_height(x, z)
		if g < WorldData.sea + 1.0 or WorldData.lake_at(x, z, 4.0) != null:
			continue
		if WorldData.road_dist(x, z) < 14.0 or WorldData.tube_at(Vector3(x, g, z)) != null:
			continue
		# not on cliffs: the ground must be fairly level across the cluster
		var g2 := WorldData.ground_height(x + 6.0, z + 6.0)
		if absf(g2 - g) > 4.0:
			continue
		# on a rise: higher than the ground 18 m around it
		var around := (WorldData.ground_height(x + 18.0, z) + WorldData.ground_height(x - 18.0, z) + WorldData.ground_height(x, z + 18.0) + WorldData.ground_height(x, z - 18.0)) * 0.25
		if g - around < 1.2:
			continue
		var n := rng.randi_range(3, 6)
		var a := rng.randf() * TAU
		for k in n:
			var q := Vector3(x + cos(a) * k * 4.0, 0.0, z + sin(a) * k * 4.0)
			q.y = WorldData.ground_height(q.x, q.z) + 1.0
			_add(q)
		placed += 1


## A ring of eight coins around every place worth finding.
func _place_at_places() -> void:
	for pl in WorldData.places:
		var c := Vector3(pl.x, 0.0, pl.z)
		for k in 8:
			var a := k * TAU / 8.0
			var q := c + Vector3(cos(a), 0.0, sin(a)) * 16.0
			var g := WorldData.ground_height(q.x, q.z)
			if g < WorldData.sea + 0.5:
				continue
			_add(Vector3(q.x, g + 1.0, q.z))


func _build_meshes() -> void:
	var mesh := _coin_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/coin.gdshader")
	mesh.surface_set_material(0, mat)
	# the shader spins the disc, so the bounds must cover it at any angle
	mesh.custom_aabb = AABB(Vector3(-0.75, -0.9, -0.75), Vector3(1.5, 1.8, 1.5))
	var buckets := {}
	for i in pos.size():
		var b := Vector2i(floori(pos[i].x / BUCKET), floori(pos[i].z / BUCKET))
		if not buckets.has(b):
			buckets[b] = PackedInt32Array()
		var arr: PackedInt32Array = buckets[b]
		arr.append(i)
		buckets[b] = arr
	mm_of.resize(pos.size())
	mm_idx.resize(pos.size())
	for b in buckets:
		var ids: PackedInt32Array = buckets[b]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for k in ids.size():
			var i := ids[k]
			mm.set_instance_transform(k, _xf(i))
			mm_of[i] = mm
			mm_idx[i] = k
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = VIEW
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mmi)


## The coin model (models/coin.bin: a 480-triangle, flat-shaded cut of the shiny gold coin,
## made by tools/coin_lowpoly.py) standing upright, its face along z. A plain disc if it's missing.
static func _coin_mesh() -> ArrayMesh:
	var am := ArrayMesh.new()
	var f := FileAccess.open("res://models/coin.bin", FileAccess.READ)
	if f == null:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.62
		cm.height = 0.14
		cm.radial_segments = 14
		var arr := cm.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = Vector3(v[i].x, v[i].z, v[i].y)
			nn[i] = Vector3(nn[i].x, nn[i].z, nn[i].y)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		var c := PackedColorArray()
		c.resize(v.size())
		c.fill(Color(0.85, 0.66, 0.2))
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TANGENT] = null
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am
	var n := f.get_32()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_float32_array()
	arr[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_float32_array()
	var rgb := f.get_buffer(n * 12).to_float32_array()
	var pos3 := PackedVector3Array()
	var nor3 := PackedVector3Array()
	var col := PackedColorArray()
	pos3.resize(n)
	nor3.resize(n)
	col.resize(n)
	var pv: PackedFloat32Array = arr[Mesh.ARRAY_VERTEX]
	var nv: PackedFloat32Array = arr[Mesh.ARRAY_NORMAL]
	for i in n:
		pos3[i] = Vector3(pv[i * 3], pv[i * 3 + 1], pv[i * 3 + 2])
		nor3[i] = Vector3(nv[i * 3], nv[i * 3 + 1], nv[i * 3 + 2])
		col[i] = Color(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2])
	arr[Mesh.ARRAY_VERTEX] = pos3
	arr[Mesh.ARRAY_NORMAL] = nor3
	arr[Mesh.ARRAY_COLOR] = col
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _xf(i: int) -> Transform3D:
	# the shader stands the disc on edge and spins it about the vertical
	return Transform3D(Basis(), pos[i])


# ------------------------------------------------------------------------------ pickups
func _physics_process(dt: float) -> void:
	if car == null or not game.ready_to_play:
		return
	_clock += dt
	var cp := car.global_position
	var c := _cell(cp)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var arr = grid.get(c + Vector2i(dx, dz))
			if arr == null:
				continue
			for i in arr as PackedInt32Array:
				if back_at[i] > 0.0:
					continue
				var d := pos[i] - cp
				if absf(d.y) < 3.5 and Vector2(d.x, d.z).length_squared() < PICK_R * PICK_R:
					_collect(i)
	_respawn_timer -= dt
	if _respawn_timer <= 0.0:
		_respawn_timer = 1.0
		_respawn()
	_tricks(dt)
	Wallet.tick()


func _collect(i: int) -> void:
	back_at[i] = _clock + RESPAWN
	_gone.append(i)
	mm_of[i].set_instance_transform(mm_idx[i], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), pos[i]))
	Wallet.add(VALUE)
	game.hud.set_coins(Wallet.coins(), true)
	if game.audio != null:
		game.audio.coin()


func _respawn() -> void:
	var keep: Array[int] = []
	for i in _gone:
		if _clock >= back_at[i]:
			# don't pop one back in right under the car
			if pos[i].distance_squared_to(car.global_position) < 400.0:
				keep.append(i)
				continue
			back_at[i] = 0.0
			mm_of[i].set_instance_transform(mm_idx[i], _xf(i))
		else:
			keep.append(i)
	_gone = keep


# ------------------------------------------------------------------------------ earnings
func _tricks(dt: float) -> void:
	_crash_cool = maxf(0.0, _crash_cool - dt)
	var spd := absf(car.speed)
	var down := car.wheels_down >= 3
	# drift: sliding sideways on the ground at a decent speed
	if down and spd > 9.0 and absf(car.drift_angle) > 15.0 and _crash_cool <= 0.0:
		_drift_t += dt
		_drift_off = 0.0
	elif _drift_t > 0.0:
		_drift_off += dt
		if _drift_off > 0.5:
			if _drift_t >= 1.0:
				_pay(int(_drift_t * 10.0), "DRIFT")
			_drift_t = 0.0
	# speed: holding over 100 km/h without hitting anything
	# planes in the air are not speed runs (Car never sends them a landing either: no air coins)
	var flying := car.is_plane and car.wheels_down == 0
	if spd > 27.8 and _crash_cool <= 0.0 and not flying:
		_speed_t += dt
		_speed_off = 0.0
		if _speed_t >= 30.0:   # long runs pay as they go
			_pay(int(_speed_t * 2.0), "SPEED RUN")
			_speed_t = 0.0
	elif _speed_t > 0.0:
		_speed_off += dt
		if _speed_off > 1.0:
			if _speed_t >= 5.0:
				_pay(int(_speed_t * 2.0), "SPEED RUN")
			_speed_t = 0.0
	# air: paid a moment after a landing that didn't end in a crash
	if _air_pending > 0:
		_air_wait -= dt
		if _air_wait <= 0.0:
			_pay(_air_pending, "BIG AIR" if _air_pending >= 25 else "AIR")
			_air_pending = 0
	elif car.wheels_down == 0 and car.air_time > 0.7 and not car.is_plane:
		game.hud.show_trick("AIR  %.1f s" % car.air_time)
	elif _drift_t >= 1.0:
		game.hud.show_trick("DRIFT  +%d" % int(_drift_t * 10.0))


func _on_landed(t: float) -> void:
	if t < 0.7 or _crash_cool > 0.0:
		return
	_air_pending = int(round(t * 15.0))
	_air_wait = 0.6


func _on_impact(strength: float) -> void:
	if strength > 7.0:
		_crash()


func _crash() -> void:
	var lost := 0
	if _drift_t >= 1.0:
		lost += int(_drift_t * 10.0)
	if _speed_t >= 5.0:
		lost += int(_speed_t * 2.0)
	lost += _air_pending
	_drift_t = 0.0
	_speed_t = 0.0
	_air_pending = 0
	_crash_cool = 1.5
	if lost > 0:
		game.hud.show_reward("CRASHED  -%d" % lost, false)


func _pay(n: int, what: String) -> void:
	if n <= 0:
		return
	Wallet.add(n)
	game.hud.set_coins(Wallet.coins(), true)
	game.hud.show_reward("%s  +%d" % [what, n], true)
