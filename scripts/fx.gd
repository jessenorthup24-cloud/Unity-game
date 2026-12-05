class_name CarFx
extends Node3D
## Wheel dust/snow spray, water splashes, exhaust puffs, tire tracks, sparks from scraping metal
## and smoke from a damaged engine.
## Particles are simulated here and drawn as MultiMesh billboards.

var car: Car
var dust: Puffs
var splash: Puffs
var exhaust: Puffs
var marks: Skids
var sparks: Puffs
var smoke: Puffs
var _exhaust_timer := 0.0
var _smoke_timer := 0.0


class Puffs:
	extends MultiMeshInstance3D
	var cap := 0
	var gravity := 0.0
	var size_from := 1.0
	var size_to := 1.0
	var fade_in := 0.12
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var max_life := PackedFloat32Array()
	var size := PackedFloat32Array()
	var col := PackedColorArray()
	var count := 0

	func setup(n: int, mat: Material) -> void:
		cap = n
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		mm.mesh = q
		mm.instance_count = n
		mm.visible_instance_count = 0
		multimesh = mm
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = 16384.0
		pos.resize(n)
		vel.resize(n)
		life.resize(n)
		max_life.resize(n)
		size.resize(n)
		col.resize(n)

	func emit(p: Vector3, v: Vector3, s: float, c: Color, l: float) -> void:
		var i := count
		if count >= cap:
			# recycle the oldest-looking particle
			i = randi() % cap
		else:
			count += 1
		pos[i] = p
		vel[i] = v
		life[i] = 0.0
		max_life[i] = l
		size[i] = s
		col[i] = c

	func step(dt: float) -> void:
		var i := 0
		var mm := multimesh
		while i < count:
			life[i] += dt
			if life[i] >= max_life[i]:
				count -= 1
				pos[i] = pos[count]
				vel[i] = vel[count]
				life[i] = life[count]
				max_life[i] = max_life[count]
				size[i] = size[count]
				col[i] = col[count]
				continue
			vel[i].y -= gravity * 9.81 * dt
			vel[i] *= 1.0 - minf(0.9, dt * 0.8)
			pos[i] += vel[i] * dt
			var t := life[i] / max_life[i]
			var s := size[i] * lerpf(size_from, size_to, t)
			var a := col[i].a
			if t < fade_in:
				a *= t / fade_in
			else:
				a *= 1.0 - smoothstep(0.4, 1.0, t)
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos[i]))
			mm.set_instance_color(i, Color(col[i].r, col[i].g, col[i].b, a))
			i += 1
		mm.visible_instance_count = count


class Skids:
	extends MultiMeshInstance3D
	const MAX := 1400
	var next := 0
	var used := 0
	var last := [null, null, null, null]

	func _init() -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var p := PlaneMesh.new()
		p.size = Vector2(1, 1)
		mm.mesh = p
		mm.instance_count = MAX
		mm.visible_instance_count = 0
		multimesh = mm
		material_override = load("res://materials/skid.tres")
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = 16384.0

	func add(wheel: int, p: Vector3, n: Vector3, c: Color, half_width := 0.32) -> void:
		if last[wheel] == null:
			last[wheel] = p
			return
		var a: Vector3 = last[wheel]
		var d := p - a
		if d.length() < 0.35:
			return
		if d.length() > 3.0:
			last[wheel] = p
			return
		var z := d
		var x := n.cross(z).normalized() * half_width
		var y := n
		var mm := multimesh
		mm.set_instance_transform(next, Transform3D(Basis(x, y, z), (a + p) * 0.5))
		mm.set_instance_color(next, c)
		next = (next + 1) % MAX
		used = mini(used + 1, MAX)
		mm.visible_instance_count = used
		last[wheel] = p

	func brk(wheel: int) -> void:
		last[wheel] = null


func _ready() -> void:
	dust = Puffs.new()
	dust.setup(500, load("res://materials/dust.tres"))
	dust.gravity = -0.02
	dust.size_from = 0.6
	dust.size_to = 2.4
	add_child(dust)
	splash = Puffs.new()
	splash.setup(300, load("res://materials/dust.tres"))
	splash.gravity = 1.4
	splash.fade_in = 0.02
	add_child(splash)
	exhaust = Puffs.new()
	exhaust.setup(80, load("res://materials/smoke.tres"))
	exhaust.gravity = -0.05
	exhaust.size_from = 0.4
	exhaust.size_to = 2.0
	add_child(exhaust)
	marks = Skids.new()
	add_child(marks)
	sparks = Puffs.new()
	sparks.setup(160, load("res://materials/spark.tres"))
	sparks.gravity = 0.9
	sparks.size_from = 0.16
	sparks.size_to = 0.05
	sparks.fade_in = 0.01
	add_child(sparks)
	smoke = Puffs.new()
	smoke.setup(120, load("res://materials/smoke.tres"))
	smoke.gravity = -0.09
	smoke.size_from = 0.6
	smoke.size_to = 3.2
	add_child(smoke)
	car.landed.connect(_on_landed)
	car.impact.connect(_on_impact)


static func dust_color(s: int) -> Array:
	match s:
		WorldData.S.SAND: return [Color(0.9, 0.76, 0.56, 0.55), 1.0]
		WorldData.S.DIRT: return [Color(0.62, 0.48, 0.34, 0.5), 0.8]
		WorldData.S.GRAVEL: return [Color(0.72, 0.66, 0.56, 0.45), 0.7]
		WorldData.S.SNOW: return [Color(0.96, 0.98, 1.0, 0.75), 1.0]
		WorldData.S.GRASS: return [Color(0.56, 0.62, 0.4, 0.35), 0.3]
		WorldData.S.ICE: return [Color(0.9, 0.96, 1.0, 0.5), 0.25]
	return [Color(0.6, 0.6, 0.62, 0.4), 0.0]


static func _rand_sphere() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)


func _on_landed(air: float) -> void:
	if air < 0.5:
		return
	for i in 4:
		if not car.grounded[i]:
			continue
		var dc := dust_color(car.surface[i])
		var c: Color = dc[0] if dc[1] > 0.0 else Color(0.7, 0.7, 0.7, 0.35)
		for k in 10:
			dust.emit(car.contact[i] + _rand_sphere() * 0.4, (_rand_sphere() + Vector3.UP) * 2.5, randf_range(0.8, 1.6), c, 1.4)


## Sparks fly from hard hits.
func _on_impact(s: float) -> void:
	if s < 5.0:
		return
	var p := car.scrape_point if car.scraping > 0.0 else car.global_position
	for k in int(clampf(s, 5.0, 24.0)):
		sparks.emit(p + _rand_sphere() * 0.3, _rand_sphere() * randf_range(2.0, 6.0) + Vector3.UP * 2.0, 1.0,
			Color(1.0, 0.7, 0.3, 1.0), randf_range(0.25, 0.6))


func _process(dt: float) -> void:
	var spd := absf(car.speed)
	# metal grinding on the road: a shower of sparks behind the scrape
	if car.scraping > 0.15:
		var n := int(floor(car.scraping * 90.0 * dt + randf()))
		for k in n:
			sparks.emit(car.scrape_point + _rand_sphere() * 0.15, -car.linear_velocity * randf_range(0.05, 0.25) + _rand_sphere() * 2.0 + Vector3.UP * 1.2,
				1.0, Color(1.0, 0.75, 0.35, 1.0), randf_range(0.2, 0.45))
	# a damaged engine smokes: grey wisps, then thick black smoke
	var dmg := car.damage
	if dmg != null and dmg.engine < 0.55:
		_smoke_timer -= dt
		if _smoke_timer <= 0.0:
			var e := dmg.engine
			_smoke_timer = lerpf(0.05, 0.22, e / 0.55)
			var grey := lerpf(0.12, 0.6, clampf(e / 0.55, 0.0, 1.0))
			smoke.emit(car.global_transform * car.engine_pos + _rand_sphere() * 0.25, Vector3.UP * randf_range(1.0, 2.0) + car.linear_velocity * 0.7 + _rand_sphere() * 0.4,
				lerpf(1.4, 0.7, e / 0.55), Color(grey, grey, grey * 1.02, lerpf(0.75, 0.35, e / 0.55)), randf_range(1.6, 2.6))
	var back := car.global_basis.z * 0.4
	for i in 4:
		var rear := i >= 2
		if not car.grounded[i]:
			marks.brk(i)
			continue
		var s: int = car.surface[i]
		var dc := dust_color(s)
		var colr: Color = dc[0]
		var amount: float = dc[1]
		var sl: float = car.wheel_slip[i]
		var hard := s == WorldData.S.ASPHALT or s == WorldData.S.CONCRETE
		var rate := amount * clampf(spd / 22.0, 0.0, 1.0) * (1.0 if rear else 0.45) * 26.0 + sl * 50.0 * (1.0 if amount > 0.0 else 0.6)
		if hard:
			rate = sl * 28.0 if sl > 0.35 else 0.0
		if car.in_tunnel and amount < 0.5:
			rate *= 0.4
		var n := int(floor(rate * dt + randf()))
		for k in n:
			dust.emit(car.contact[i] + back + _rand_sphere() * 0.3 + Vector3.UP * 0.2,
				-car.linear_velocity * 0.15 + _rand_sphere() * 1.2 + Vector3.UP * (0.6 + sl),
				randf_range(0.6, 1.2) * (1.2 if s == WorldData.S.SNOW else 1.0),
				Color(0.85, 0.85, 0.88, 0.3) if hard else colr, randf_range(1.0, 1.9))
		# tracks: slip marks on hard ground, ruts in snow/sand/dirt
		var soft := s in [WorldData.S.SNOW, WorldData.S.SAND, WorldData.S.DIRT, WorldData.S.GRASS]
		var ma := 0.35 if soft else (clampf(sl, 0.0, 1.0) * 0.6 if sl > 0.3 else 0.0)
		if ma > 0.02 and spd > 1.0:
			var mc: Color
			if s == WorldData.S.SNOW: mc = Color(0.55, 0.62, 0.75, ma)
			elif s == WorldData.S.SAND: mc = Color(0.58, 0.44, 0.3, ma)
			elif soft: mc = Color(0.3, 0.24, 0.16, ma)
			else: mc = Color(0.08, 0.08, 0.09, ma)
			if car.is_bike:
				if i % 2 == 0 and car.grounded[i + 1]:
					var mid: Vector3 = (car.contact[i] + car.contact[i + 1]) * 0.5
					marks.add(i, mid + car.contact_normal[i] * 0.04, car.contact_normal[i], mc, 0.12)
			else:
				marks.add(i, car.contact[i] + car.contact_normal[i] * 0.04, car.contact_normal[i], mc, 0.32)
		else:
			marks.brk(i)
	# splashes
	if car.in_water and spd > 1.5:
		var n := int(floor(spd * 4.0 * dt + randf()))
		for k in n:
			var p := car.global_position + car.global_basis.x * randf_range(-1.2, 1.2) - car.global_basis.z * randf_range(-1.8, 2.0)
			p.y = WorldData.water_level_at(p.x, p.z) + 0.1
			splash.emit(p, Vector3.UP * randf_range(2.0, 5.0) + _rand_sphere() * 2.0, randf_range(0.3, 0.8), Color(0.85, 0.94, 1.0, 0.7), 0.9)
	# exhaust puffs when revving
	_exhaust_timer -= dt
	if _exhaust_timer <= 0.0 and (car.throttle_in > 0.5 or spd < 1.0):
		_exhaust_timer = 0.05 if car.throttle_in > 0.5 else 0.35
		exhaust.emit(car.global_transform * car.exhaust_pos, car.global_basis.z * 1.5 + Vector3.UP * 0.3 + car.linear_velocity * 0.6,
			0.35, Color(0.7, 0.7, 0.72, 0.35 if car.throttle_in > 0.5 else 0.18), 1.0)
	dust.step(dt)
	splash.step(dt)
	exhaust.step(dt)
	sparks.step(dt)
	smoke.step(dt)
