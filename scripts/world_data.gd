class_name WorldData
## Read-only queries about the baked island (heights, biomes, roads, tunnels, lakes, places).
## Data comes from res://world/grids.bin and gamedata.json written by the bake.

enum S { ASPHALT, GRAVEL, DIRT, SAND, GRASS, SNOW, ICE, ROCK, WOOD, CONCRETE, WATER }
const SURFACE_NAMES := ["Asphalt", "Gravel", "Dirt", "Sand", "Grass", "Snow", "Ice", "Rock", "Wood", "Concrete", "Water"]

static var loaded := false
static var half := 840.0
static var cell := 7.0
static var V := 241
static var sea := 0.0
static var heights := PackedFloat32Array()
static var road_dist_grid := PackedFloat32Array()
static var coast_grid := PackedFloat32Array()
static var weights_grid := PackedByteArray()
static var places: Array = []
static var roads: Array = []
static var rail: Dictionary = {}   # {pts: [x, y, z...] rail tops, station: sample index}
static var tubes: Array = []
static var lakes: Array = []


static func load_all() -> void:
	if loaded:
		return
	var f := FileAccess.open("res://world/grids.bin", FileAccess.READ)
	V = f.get_32()
	heights = f.get_buffer(V * V * 4).to_float32_array()
	road_dist_grid = f.get_buffer(V * V * 4).to_float32_array()
	coast_grid = f.get_buffer(V * V * 4).to_float32_array()
	weights_grid = f.get_buffer(V * V * 8)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/gamedata.json"))
	half = d.half
	cell = d.cell
	sea = d.sea
	places = d.places
	lakes = d.lakes
	rail = d.get("rail", {})
	for r in d.roads:
		var pts: Array = r.pts
		var n := pts.size() / 6
		var p := PackedVector3Array()
		var dir := PackedVector2Array()
		var span := PackedByteArray()
		p.resize(n)
		dir.resize(n)
		span.resize(n)
		for i in n:
			p[i] = Vector3(pts[i * 6], pts[i * 6 + 1], pts[i * 6 + 2])
			dir[i] = Vector2(pts[i * 6 + 3], pts[i * 6 + 4])
			span[i] = int(pts[i * 6 + 5])
		roads.append({"name": r.name, "kind": r.kind, "half_width": r.half_width, "p": p, "dir": dir, "span": span})
	for t in d.tubes:
		var path := PackedVector3Array()
		for i in range(0, t.path.size(), 3):
			path.append(Vector3(t.path[i], t.path[i + 1], t.path[i + 2]))
		t.path = path
		t.half_w = PackedFloat32Array(t.half_w)
		t.ceil = PackedFloat32Array(t.ceil)
		t.along = PackedFloat32Array(t.along)
		tubes.append(t)
	loaded = true


# ------------------------------------------------------------------------------ grids
static func _sample(grid: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + half) / cell, 0.0, V - 1.001)
	var fz := clampf((z + half) / cell, 0.0, V - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var k := j * V + i
	var a := lerpf(grid[k], grid[k + 1], u)
	var b := lerpf(grid[k + V], grid[k + V + 1], u)
	return lerpf(a, b, v)


static func ground_height(x: float, z: float) -> float:
	return _sample(heights, x, z)


static func road_dist(x: float, z: float) -> float:
	return _sample(road_dist_grid, x, z)


## Distance inland from the coastline (negative out at sea).
static func coast_dist(x: float, z: float) -> float:
	return _sample(coast_grid, x, z)


## [desert, meadow, farm, forest, alpine, snow, ground normal y]
static func weights(x: float, z: float) -> PackedFloat32Array:
	var fx := clampf((x + half) / cell, 0.0, V - 1.001)
	var fz := clampf((z + half) / cell, 0.0, V - 1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var k := (j * V + i) * 8
	var out := PackedFloat32Array()
	out.resize(7)
	for c in 7:
		var a := lerpf(weights_grid[k + c], weights_grid[k + 8 + c], u)
		var b := lerpf(weights_grid[k + V * 8 + c], weights_grid[k + V * 8 + 8 + c], u)
		out[c] = lerpf(a, b, v) / 255.0
	return out


static func in_world(x: float, z: float, margin := 0.0) -> bool:
	return x > -half + margin and x < half - margin and z > -half + margin and z < half - margin


## Snow line height (the generator's z axis runs the other way).
static func snow_line(z: float) -> float:
	return 92.0 - 58.0 * smoothstep(120.0, 460.0, -z)


static func lake_at(x: float, z: float, pad := 0.0):
	for L in lakes:
		if Vector2(x - L.x, z - L.z).length() < L.radius + pad:
			return L
	return null


static func water_level_at(x: float, z: float) -> float:
	var L = lake_at(x, z, 6.0)
	return L.level if L != null else sea


static func surface_at(x: float, z: float, h: float, ny: float) -> int:
	var L = lake_at(x, z)
	if L != null and L.frozen and h <= L.level + 0.3:
		return S.ICE
	if h < sea + 0.2:
		return S.SAND
	var w := weights(x, z)
	if h > snow_line(z) or w[5] * smoothstep(300.0, 380.0, -z) > 0.5:
		return S.ROCK if ny < 0.7 else S.SNOW
	if ny < 0.7:
		return S.ROCK
	if w[0] > 0.5:
		return S.SAND
	if h < 2.6 and x * x + z * z > 400.0 * 400.0:
		return S.SAND
	if w[2] > 0.5:
		return S.DIRT
	return S.GRASS


static func surface_from_name(n: String) -> int:
	var i := SURFACE_NAMES.find(n)
	return i if i >= 0 else S.CONCRETE


# ------------------------------------------------------------------------------ tunnels & caves
static func _project(t: Dictionary, p: Vector2) -> Array:
	# returns [lateral distance, along s, floor y, half width, ceiling]
	var best := INF
	var res := [INF, 0.0, 0.0, 0.0, 0.0]
	var path: PackedVector3Array = t.path
	for i in path.size() - 1:
		var a := Vector2(path[i].x, path[i].z)
		var b := Vector2(path[i + 1].x, path[i + 1].z)
		var ab := b - a
		var l2 := ab.length_squared()
		var tt := 0.0 if l2 < 1e-9 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := p.distance_to(a + ab * tt)
		if d < best:
			best = d
			res[0] = d
			res[1] = t.along[i] + (t.along[i + 1] - t.along[i]) * tt
			res[2] = lerpf(path[i].y, path[i + 1].y, tt)
			res[3] = lerpf(t.half_w[i], t.half_w[i + 1], tt)
			res[4] = lerpf(t.ceil[i], t.ceil[i + 1], tt)
	return res


## The tunnel or cave whose open interior contains p, or null.
static func tube_at(p: Vector3):
	for t in tubes:
		if p.x < t.min[0] or p.x > t.max[0] or p.z < t.min[1] or p.z > t.max[1]:
			continue
		var r := _project(t, Vector2(p.x, p.z))
		if r[1] < 0.5 or r[1] > t.length - 0.5:
			continue
		if r[0] < r[3] + 0.5 and p.y > r[2] - 1.5 and p.y < r[2] + r[4]:
			return t
	return null


## 0 at an open portal .. 1 deep inside (25 m in).
static func tube_depth01(t: Dictionary, p: Vector3) -> float:
	var r := _project(t, Vector2(p.x, p.z))
	var from_start: float = r[1] if t.open_start else 999.0
	var from_end: float = t.length - r[1] if t.open_end else 999.0
	return clampf(minf(from_start, from_end) / 25.0, 0.0, 1.0)


# ------------------------------------------------------------------------------ roads & places
## [road, index] of the closest road sample, or [] if none.
static func nearest_road(pos: Vector3) -> Array:
	var best := INF
	var out := []
	for r in roads:
		var p: PackedVector3Array = r.p
		for i in range(0, p.size(), 2):
			var dx := p[i].x - pos.x
			var dz := p[i].z - pos.z
			var d := dx * dx + dz * dz
			if d < best:
				best = d
				out = [r, i]
	return out


static func road_named(n: String):
	for r in roads:
		if r.name == n:
			return r
	return roads[0]


static func area_name(p: Vector3) -> String:
	var t = tube_at(p + Vector3.UP)
	if t != null:
		return t.name
	for pl in places:
		if pl.kind in ["Tunnel", "CrystalCave", "IceCave"]:
			continue
		if Vector2(pl.x - p.x, pl.z - p.z).length() < pl.radius:
			return pl.name
	var w := weights(p.x, p.z)
	if p.y > snow_line(p.z) or (w[5] > 0.4 and -p.z > 320.0):
		return "Frostpeak Range"
	if coast_dist(p.x, p.z) < 80.0:
		return "The Coast"
	var best := w[0]
	var name := "Painted Desert"
	if w[3] > best:
		best = w[3]
		name = "Whispering Woods"
	if w[1] > best:
		best = w[1]
		name = "Juniper Valley"
	if w[2] > best:
		best = w[2]
		name = "Golden Fields"
	if w[4] > best:
		best = w[4]
		name = "Pine Hills"
	if w[5] > best:
		name = "Frostpeak Foothills"
	return name


## Map texture coordinates (0..1, v down = south) for a world position.
static func to_uv(p: Vector3) -> Vector2:
	return Vector2((p.x + half) / (half * 2.0), (p.z + half) / (half * 2.0))
