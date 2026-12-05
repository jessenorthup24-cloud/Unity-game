class_name Traffic
extends Node3D
## Other people on the island. A handful of cars, vans and trucks drive the highways in their own
## lane: they slow for bends, follow each other, brake for you (and honk if you sit in the way),
## take the side roads at junctions and turn on their lights at night. Hit one hard and it is a
## wreck: it turns into a loose rigid body and stays where it ends up.
## Out at sea a yacht cruises along the coast and a cargo ship crawls along the horizon.

const COUNT := 7
const SPAWN_MIN := 170.0
const SPAWN_MAX := 520.0
const DESPAWN := 640.0
const LAYER := 4
## [vehicle id, weight]
const MODELS := [["camper", 3], ["jeep", 3], ["pickup", 4], ["hatch", 4], ["flatbed", 2], ["rv", 2],
	["hotdog", 1], ["fifties", 2], ["boxy", 2], ["utility", 1], ["muscle", 2], ["pony", 2],
	["stainless", 1], ["spygt", 1], ["tuner", 2], ["drifter", 1], ["runner", 2], ["sixwheel", 1],
	["flat6", 1], ["v12", 1]]

static var inst: Traffic

var car: Car
var roads: Array = []          # highway dicts from WorldData (p, dir, half_width, loop)
var seg := []                  # per road: PackedFloat32Array of segment lengths
var links := []                # per road: {index: [[road, index, end]]} side roads joining it
var ends := []                 # per road: [start link or null, end link or null]
var cars: Array = []           # Dictionary per car
var wrecks: Array = []         # [RigidBody3D, time]
var _model_cache := {}
var _timer := 0.0
var boats: Array = []          # {node, pts, cum, total, s, speed}


func setup(c: Car) -> void:
	inst = self
	car = c
	for r in WorldData.roads:
		if r.kind == "Highway":
			roads.append(r)
	for r in roads:
		var p: PackedVector3Array = r.p
		var sl := PackedFloat32Array()
		sl.resize(p.size())
		for i in p.size() - 1:
			sl[i] = maxf(0.2, p[i].distance_to(p[i + 1]))
		sl[p.size() - 1] = sl[maxi(0, p.size() - 2)]
		seg.append(sl)
		r["loop"] = p[0].distance_to(p[p.size() - 1]) < 6.0
		links.append({})
		ends.append([null, null])
	# where one highway ends on another: both ends become junctions
	for a in roads.size():
		var pa: PackedVector3Array = roads[a].p
		if roads[a].loop:
			continue
		for e in 2:
			var q := pa[0] if e == 0 else pa[pa.size() - 1]
			for b in roads.size():
				if b == a:
					continue
				var pb: PackedVector3Array = roads[b].p
				var best := -1
				var bd := 14.0
				for i in pb.size():
					var d := Vector2(pb[i].x - q.x, pb[i].z - q.z).length()
					if d < bd:
						bd = d
						best = i
				if best >= 0:
					ends[a][e] = [b, best]
					var l: Dictionary = links[b]
					if not l.has(best):
						l[best] = []
					l[best].append([a, e])
					break
	for k in COUNT:
		_spawn(true)
	_make_boats()


# ------------------------------------------------------------------------------ models
func _model(id: String) -> Dictionary:
	if _model_cache.has(id):
		return _model_cache[id]
	var path := "res://vehicles/%s.glb" % id
	if not ResourceLoader.exists(path):
		_model_cache[id] = {}
		return {}
	var scene: Node = (load(path) as PackedScene).instantiate()
	var body := scene.find_child("Body", true, false) as MeshInstance3D
	var mats := {}
	var info := {"body": body.mesh, "body_mats": _mats(body, mats), "wheels": [], "aabb": body.mesh.get_aabb()}
	for n in scene.find_children("Wheel_*", "MeshInstance3D", true, false):
		var w := n as MeshInstance3D
		var fix := scene.find_child("WheelFix_" + w.name.trim_prefix("Wheel_"), true, false) as MeshInstance3D
		# straighten front wheels that the model was posed with turned (see Car._wheel_yaw)
		var yaw := Car._wheel_yaw(w.mesh)
		info.wheels.append({"pos": w.position, "mesh": Car._turned(w, yaw), "mats": _mats(w, mats), "r": w.mesh.get_aabb().size.y * 0.5,
			"fix": Car._turned(fix, yaw) if fix != null else null, "fix_mats": _mats(fix, mats) if fix != null else []})
	scene.free()
	_model_cache[id] = info
	return info


## The vehicle shader for each surface (shared per model; lights driven per model too).
static func _mats(mi: MeshInstance3D, cache: Dictionary) -> Array:
	var out := []
	for si in mi.mesh.get_surface_count():
		var src := mi.get_active_material(si)
		if cache.has(src):
			out.append(cache[src])
			continue
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/vehicle.gdshader")
		var light := false
		if src is BaseMaterial3D:
			var b := src as BaseMaterial3D
			m.set_shader_parameter("albedo_tex", b.albedo_texture)
			var c := b.albedo_color
			m.set_shader_parameter("tint", Vector4(c.r, c.g, c.b, 1.0))
			var orm: Texture2D = b.roughness_texture if b.roughness_texture != null else b.metallic_texture
			if orm != null:
				m.set_shader_parameter("orm_tex", orm)
			m.set_shader_parameter("has_orm", 1.0 if orm != null else 0.0)
			light = b.emission_enabled
		m.set_shader_parameter("is_light", 1.0 if light else 0.0)
		m.set_meta("light", light)
		cache[src] = m
		out.append(m)
	return out


static func _mesh_node(mesh: Mesh, mats: Array, parent: Node3D, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	for si in mats.size():
		mi.set_surface_override_material(si, mats[si])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pick_model() -> String:
	var total := 0
	for m in MODELS:
		total += int(m[1])
	var k := randi() % total
	for m in MODELS:
		k -= int(m[1])
		if k < 0:
			return m[0]
	return "pickup"


# ------------------------------------------------------------------------------ spawning
func _spawn(initial: bool) -> void:
	var id := _pick_model()
	var info := _model(id)
	if info.is_empty():
		return
	var cp := car.global_position
	# a spot on a highway, out of sight but not too far
	for tries in 40:
		var ri := randi() % roads.size()
		if randf() < 0.6:
			ri = 0
		var p: PackedVector3Array = roads[ri].p
		var i := randi_range(3, p.size() - 4)
		var d := Vector2(p[i].x - cp.x, p[i].z - cp.z).length()
		if d < (60.0 if initial else SPAWN_MIN) or d > SPAWN_MAX:
			continue
		var dir := 1 if randf() < 0.5 else -1
		var busy := false
		for o in cars:
			if o.road == ri and absf(o.s - i) < 15.0:
				busy = true
		if busy:
			continue
		_add_car(id, info, ri, float(i), dir)
		return


func _add_car(id: String, info: Dictionary, ri: int, s: float, dir: int) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = true
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.set_meta("traffic", true)
	body.set_meta("surface", "Concrete")
	add_child(body)
	var model := Node3D.new()
	body.add_child(model)
	var mats := []
	_mesh_node(info.body, info.body_mats, model)
	for m in info.body_mats:
		if not mats.has(m):
			mats.append(m)
	var wheels := []
	for w in info.wheels:
		var pivot := Node3D.new()
		pivot.position = w.pos
		model.add_child(pivot)
		var spin := _mesh_node(w.mesh, w.mats, pivot, false)
		if w.fix != null:
			_mesh_node(w.fix, w.fix_mats, pivot, false)
		wheels.append([spin, float(w.r), w.pos.z < 0.0])
	var ab: AABB = info.aabb
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ab.size.x * 0.94, ab.size.y * 0.8, ab.size.z * 0.96)
	cs.shape = box
	cs.position = ab.get_center() + Vector3(0, ab.size.y * 0.06, 0)
	body.add_child(cs)
	var eng := AudioStreamPlayer3D.new()
	var heavy := id in ["flatbed", "rv", "hotdog", "utility", "sixwheel"]
	var sport := id in ["v12", "flat6", "tuner", "muscle", "pony", "spygt"]
	var snd := "truck_low_loop" if heavy else ("muscle_car_low_loop" if sport else "car_low_loop")
	if ResourceLoader.exists("res://sfx/%s.ogg" % snd):
		var st: AudioStream = load("res://sfx/%s.ogg" % snd)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		eng.stream = st
	eng.unit_size = 9.0
	eng.max_distance = 140.0
	eng.volume_db = -8.0
	eng.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	eng.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	body.add_child(eng)
	var horn := AudioStreamPlayer3D.new()
	var hs := "truck_air_horn_01" if heavy else "car_horn_short_01"
	if ResourceLoader.exists("res://sfx/%s.ogg" % hs):
		horn.stream = load("res://sfx/%s.ogg" % hs)
	horn.unit_size = 14.0
	horn.max_distance = 160.0
	horn.bus = eng.bus
	body.add_child(horn)
	var c := {"id": id, "body": body, "model": model, "mats": mats, "wheels": wheels, "road": ri, "s": s, "dir": dir,
		"speed": 0.0, "cruise": randf_range(15.0, 21.0) * (0.8 if heavy else (1.12 if sport else 1.0)),
		"len": ab.size.z, "half": ab.size.x * 0.5, "eng": eng, "horn": horn, "blocked": 0.0, "honked": 0.0,
		"branch_cd": 0.0, "xf": Transform3D(), "placed": false, "lights": -1.0}
	cars.append(c)
	_place(c, 0.0)


# ------------------------------------------------------------------------------ driving
func _road_pos(ri: int, s: float) -> Array:
	var r: Dictionary = roads[ri]
	var p: PackedVector3Array = r.p
	var n := p.size()
	if r.loop:
		s = fposmod(s, float(n))
	s = clampf(s, 0.0, float(n - 1) - 0.001)
	var i := int(s)
	var t := s - i
	var j := (i + 1) % n
	var pos := p[i].lerp(p[j], t)
	var d2: Vector2 = (r.dir[i] as Vector2).lerp(r.dir[j], t)
	return [pos, Vector3(d2.x, 0, d2.y).normalized()]


func _place(c: Dictionary, dt: float) -> void:
	var rp := _road_pos(c.road, c.s)
	var pos: Vector3 = rp[0]
	var fwd: Vector3 = rp[1] * float(c.dir)
	# a point a little ahead sets the pitch on grades
	var ahead: Vector3 = _road_pos(c.road, c.s + float(c.dir) * 2.0)[0]
	var right := Vector3(-fwd.z, 0, fwd.x)
	var hw: float = roads[c.road].half_width
	var lane := right * (hw * 0.42)
	var target_pos := pos + lane
	var look := (ahead + lane) - target_pos
	if look.length_squared() < 0.01:
		look = fwd
	var b := Basis.looking_at(look.normalized(), Vector3.UP)
	var want := Transform3D(b, target_pos)
	if not c.placed or dt <= 0.0:
		c.xf = want
		c.placed = true
	else:
		# smooth over the hop at junctions
		var k := 1.0 - exp(-dt * 8.0)
		var o: Vector3 = (c.xf as Transform3D).origin.lerp(want.origin, k)
		var q: Quaternion = (c.xf as Transform3D).basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), k)
		c.xf = Transform3D(Basis(q), o)
	(c.body as AnimatableBody3D).global_transform = c.xf


func _curve_limit(c: Dictionary) -> float:
	var v: float = c.speed
	var look := maxf(18.0, v * 2.4)
	var a: Vector3 = _road_pos(c.road, c.s)[1]
	var b: Vector3 = _road_pos(c.road, c.s + float(c.dir) * look / 2.0)[1]
	var ang := acos(clampf(a.dot(b), -1.0, 1.0))
	if ang < 0.02:
		return 99.0
	var radius := look / ang
	return sqrt(2.6 * radius)


func _obstacle_limit(c: Dictionary) -> float:
	var xf: Transform3D = c.xf
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var lim := 99.0
	var others: Array = [car.global_position]
	for o in cars:
		if o != c:
			others.append((o.xf as Transform3D).origin)
	var me: Vector3 = xf.origin
	var reach: float = 10.0 + c.speed * 2.2
	var blocked_by_player := false
	for k in others.size():
		var d: Vector3 = others[k] - me
		var along := d.dot(fwd)
		if along < 0.0 or along > reach:
			continue
		if absf(d.dot(right)) > 2.4:
			continue
		var gap: float = along - c.len * 0.5 - 4.0
		lim = minf(lim, maxf(0.0, gap * 0.55))
		if k == 0 and gap < 6.0:
			blocked_by_player = true
	c.blocked = (c.blocked + get_physics_process_delta_time()) if blocked_by_player else 0.0
	return lim


func _physics_process(dt: float) -> void:
	if car == null:
		return
	var cp := car.global_position
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	var lights_on := night > 0.45
	var gone: Array = []
	for c in cars:
		var r: Dictionary = roads[c.road]
		var n: int = (r.p as PackedVector3Array).size()
		var target: float = minf(c.cruise, minf(_curve_limit(c), _obstacle_limit(c)))
		var dv: float = target - c.speed
		c.speed = clampf(c.speed + clampf(dv, -7.0 * dt, 2.0 * dt), 0.0, 40.0)
		# honk at whoever is blocking the lane
		c.honked = maxf(0.0, c.honked - dt)
		if c.blocked > 2.5 and c.honked <= 0.0:
			(c.horn as AudioStreamPlayer3D).play()
			c.honked = randf_range(4.0, 8.0)
		var sl: PackedFloat32Array = seg[c.road]
		var si := clampi(int(fposmod(c.s, float(n)) if r.loop else c.s), 0, n - 1)
		c.s += float(c.dir) * c.speed * dt / sl[si]
		c.branch_cd = maxf(0.0, c.branch_cd - dt)
		# side roads joining here: sometimes take them
		if c.branch_cd <= 0.0:
			var here := int(round(fposmod(c.s, float(n)) if r.loop else c.s))
			var l: Dictionary = links[c.road]
			if l.has(here):
				c.branch_cd = 3.0   # decide once per junction
			if l.has(here) and randf() < 0.35:
				var opt: Array = l[here][randi() % l[here].size()]
				var nr: int = opt[0]
				var np: PackedVector3Array = roads[nr].p
				c.road = nr
				c.s = 1.0 if opt[1] == 0 else float(np.size() - 2)
				c.dir = 1 if opt[1] == 0 else -1
				c.branch_cd = 6.0
		# the end of a road: carry on along the one it joins, or turn back
		if not roads[c.road].loop:
			var nn: int = (roads[c.road].p as PackedVector3Array).size()
			if c.s <= 0.5 or c.s >= float(nn) - 1.5:
				var e := 0 if c.s <= 0.5 else 1
				var j = ends[c.road][e]
				if j != null:
					c.road = j[0]
					c.s = float(j[1])
					c.dir = 1 if randf() < 0.5 else -1
					c.branch_cd = 6.0
				else:
					c.dir = -c.dir
					c.s = clampf(c.s, 1.0, float(nn) - 2.0)
		_place(c, dt)
		# wheels and engine
		for w in c.wheels:
			var spin: Node3D = w[0]
			spin.rotate_x(-c.speed * dt / maxf(0.2, float(w[1])))
		var eng: AudioStreamPlayer3D = c.eng
		var d := (c.xf as Transform3D).origin.distance_to(cp)
		if d < 130.0:
			if not eng.playing and eng.stream != null:
				eng.play(randf() * 2.0)
			eng.pitch_scale = 0.75 + c.speed / 28.0
		elif eng.playing:
			eng.stop()
		if lights_on != (c.lights > 0.0):
			c.lights = 1.0 if lights_on else -1.0
			for m in c.mats:
				if m.get_meta("light", false):
					m.set_shader_parameter("head_glow", 2.0 if lights_on else 0.0)
					m.set_shader_parameter("tail_glow", 0.9 if lights_on else 0.0)
		if d > DESPAWN:
			gone.append(c)
	for c in gone:
		cars.erase(c)
		(c.body as Node).queue_free()
	_timer -= dt
	if _timer <= 0.0:
		_timer = 1.0
		while cars.size() < COUNT:
			var before := cars.size()
			_spawn(false)
			if cars.size() == before:
				break
		_clean_wrecks(cp)
	_move_boats(dt)


# ------------------------------------------------------------------------------ crashes
## The player hit a traffic car (s = change of speed at the contact, m/s). Hard enough and it
## stops being traffic: a loose wreck pushed by the blow.
static func on_hit(body: Object, s: float, push: Vector3) -> void:
	if inst == null or s < 5.0:
		return
	for c in inst.cars:
		if c.body == body:
			inst._wreck(c, push)
			return


func _wreck(c: Dictionary, push: Vector3) -> void:
	cars.erase(c)
	var old: AnimatableBody3D = c.body
	var xf: Transform3D = c.xf
	var rb := RigidBody3D.new()
	rb.mass = 1500.0 if not (c.id in ["flatbed", "rv", "hotdog", "utility", "sixwheel"]) else 3200.0
	rb.collision_layer = Car.LOOSE_LAYER
	rb.collision_mask = 1 | 2 | Car.LOOSE_LAYER | 4
	rb.set_meta("surface", "Concrete")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	rb.physics_material_override = pm
	add_child(rb)
	rb.global_transform = xf
	for ch in old.get_children():
		if ch is AudioStreamPlayer3D:
			continue
		ch.reparent(rb, false)
	(c.eng as AudioStreamPlayer3D).stop()
	rb.linear_velocity = -xf.basis.z * c.speed + push.limit_length(12.0) * 0.6
	rb.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1))
	old.queue_free()
	wrecks.append([rb, Time.get_ticks_msec() / 1000.0])


func _clean_wrecks(cp: Vector3) -> void:
	var keep: Array = []
	for w in wrecks:
		var rb = w[0]
		if not is_instance_valid(rb):
			continue
		if (rb as Node3D).global_position.distance_to(cp) > 500.0 or (rb as Node3D).global_position.y < -60.0:
			(rb as Node).queue_free()
		else:
			keep.append(w)
	wrecks = keep


# ------------------------------------------------------------------------------ boats
func _make_boats() -> void:
	var mat: Material = load("res://materials/world.tres")
	for spec in [["yacht", 140.0, 5.5, 0.0], ["cargo_ship", 420.0, 3.2, PI]]:
		var path := "res://world/pack/%s.res" % spec[0]
		if not ResourceLoader.exists(path):
			continue
		# a lap of open water a set distance off the coast
		var pts := PackedVector3Array()
		for k in 180:
			var a := k / 180.0 * TAU
			var d := Vector2(cos(a), sin(a))
			var r := 500.0
			while r < 1450.0:
				var ok := true
				for t in [0.0, 60.0, 120.0]:
					var q: Vector2 = d * (r + t)
					if WorldData.ground_height(q.x, q.y) > -5.0:
						ok = false
						break
				if ok:
					break
				r += 20.0
			var q2: Vector2 = d * minf(r + float(spec[1]), 1480.0)
			pts.append(Vector3(q2.x, 0.0, q2.y))
		# smooth the lap
		for it in 3:
			var sm := PackedVector3Array()
			sm.resize(pts.size())
			for i in pts.size():
				sm[i] = (pts[(i - 1 + pts.size()) % pts.size()] + pts[i] * 2.0 + pts[(i + 1) % pts.size()]) * 0.25
			pts = sm
		var cum := PackedFloat32Array([0.0])
		for i in pts.size():
			cum.append(cum[i] + pts[i].distance_to(pts[(i + 1) % pts.size()]))
		var mi := MeshInstance3D.new()
		mi.mesh = load(path)
		mi.material_override = mat
		add_child(mi)
		boats.append({"node": mi, "pts": pts, "cum": cum, "total": cum[pts.size()], "s": float(spec[3]) / TAU * cum[pts.size()], "speed": spec[2]})


func _move_boats(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for b in boats:
		b.s = fposmod(b.s + b.speed * dt, b.total)
		var pts: PackedVector3Array = b.pts
		var cum: PackedFloat32Array = b.cum
		var i: int = cum.bsearch(float(b.s)) - 1
		i = clampi(i, 0, pts.size() - 1)
		var j := (i + 1) % pts.size()
		var f: float = (float(b.s) - cum[i]) / maxf(0.01, cum[i + 1] - cum[i])
		var p := pts[i].lerp(pts[j], f)
		var dir := (pts[j] - pts[i]).normalized()
		var node: Node3D = b.node
		# a gentle roll and pitch on the swell
		var bas := Basis.looking_at(-dir, Vector3.UP) * Basis.from_euler(Vector3(sin(t * 0.5) * 0.015, 0, sin(t * 0.37 + 1.0) * 0.025))
		node.global_transform = Transform3D(bas, p + Vector3(0, -0.6 + sin(t * 0.6) * 0.15, 0))
