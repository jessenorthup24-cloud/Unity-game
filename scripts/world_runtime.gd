class_name WorldRuntime
extends Node
## Keeps the baked island alive: prop LOD by distance, night lamps, spinning windmills and beams,
## the chairlift, chimney smoke / campfires / mist, and drifting clouds.

var world: Node3D
var cam: Camera3D
var chunks: Array = []      # [center, near, far, state]
var spinners: Array = []    # [node, axis, speed, anim, base_pos, phase]
var chairlifts: Array = []  # {chairs, path, cum, total, speed, offset}
var lamps: Array = []       # [light, night_only, flicker, base, phase]
var emitters: Array = []    # [pos, particles, on]
var clouds: Array[Node3D] = []
var beam_mat: ShaderMaterial
var _lod_timer := 0.0


func setup(w: Node3D) -> void:
	world = w
	var t0 := Time.get_ticks_msec()
	var n := PackLib.spawn_all(w)
	print("pack items placed: %d (%d ms)" % [n, Time.get_ticks_msec() - t0])
	for c in w.get_node("Terrain").get_children():
		chunks.append([c.get_meta("center"), c.get_node_or_null("Near"), c.get_node_or_null("Far"), -1, c.get_node_or_null("Pack")])
	for p in get_tree().get_nodes_in_group("parts"):
		spinners.append([p, (p.get_meta("axis") as Vector3).normalized(), p.get_meta("speed"), p.get_meta("anim"), p.position, randf() * 10.0])
	for p in get_tree().get_nodes_in_group("chairlifts"):
		_setup_chairlift(p)
	for l in get_tree().get_nodes_in_group("lamps"):
		lamps.append([l, l.get_meta("night"), l.get_meta("kind") == "Flicker", l.get_meta("energy"), l.get_meta("phase")])
	for e in get_tree().get_nodes_in_group("emitters"):
		var ps := Emitters.make(e.get_meta("kind"), e.get_meta("scale"))
		e.add_child(ps)
		emitters.append([e.global_position, ps, false])
	for c in w.get_node("Clouds").get_children():
		clouds.append(c)
	beam_mat = load("res://materials/beam_part.tres")


func _setup_chairlift(p: Node3D) -> void:
	var path: PackedVector3Array = p.get_meta("path")
	var proto: MeshInstance3D = p.get_node("Chair")
	var cum := PackedFloat32Array()
	cum.resize(path.size() + 1)
	for i in path.size():
		cum[i + 1] = cum[i] + path[i].distance_to(path[(i + 1) % path.size()])
	var total: float = cum[path.size()]
	var count := maxi(6, roundi(total / 16.0))
	var chairs: Array[MeshInstance3D] = []
	for i in count:
		var c := proto.duplicate() as MeshInstance3D
		c.visible = true
		p.add_child(c)
		chairs.append(c)
	chairlifts.append({"chairs": chairs, "path": path, "cum": cum, "total": total, "speed": p.get_meta("speed"), "offset": 0.0})


func apply_quality() -> void:
	for c in chunks:
		c[3] = -1


func _process(dt: float) -> void:
	if cam == null:
		return
	var cp := cam.global_position
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	_lod_timer -= dt
	if _lod_timer <= 0.0:
		_lod_timer = 0.25
		var hq: bool = Settings.get_v("hq")
		var near_d := 260.0 if hq else 190.0
		var far_d := 820.0 if hq else 600.0
		for c in chunks:
			var ctr: Vector3 = c[0]
			var d := Vector2(ctr.x - cp.x, ctr.z - cp.z).length() - 70.0
			var st := 0 if d < near_d else (1 if d < far_d else 2)
			if st == c[3]:
				continue
			c[3] = st
			if c[1]:
				c[1].visible = st == 0
			if c[2]:
				c[2].visible = st == 1
			if c[4]:
				c[4].visible = st == 0
		for L in lamps:
			var light: OmniLight3D = L[0]
			var in_range := light.global_position.distance_squared_to(cp) < 220.0 * 220.0
			var k: float = night if L[1] else 1.0
			var on := in_range and k > 0.05
			light.visible = on
			if on and not L[2]:
				light.light_energy = L[3] * k
		for e in emitters:
			var on: bool = (e[0] as Vector3).distance_squared_to(cp) < 320.0 * 320.0 and not Settings.get_v("safe")
			if on != e[2]:
				e[2] = on
				Emitters.set_on(e[1], on)
	var t := Time.get_ticks_msec() / 1000.0
	for s in spinners:
		var n: Node3D = s[0]
		if s[3] == "Spin":
			n.rotate_object_local(s[1], deg_to_rad(s[2] * dt))
		elif s[3] == "Bob":
			n.position = s[4] + Vector3(0, sin(t * 1.3 + s[5]) * 0.08, 0)
			n.rotate_object_local(Vector3.BACK, deg_to_rad(sin(t * 0.9 + s[5]) * 2.0 * dt))
	for ch in chairlifts:
		var path: PackedVector3Array = ch.path
		var cum: PackedFloat32Array = ch.cum
		var total: float = ch.total
		ch.offset = fposmod(ch.offset + ch.speed * dt, total)
		var chairs: Array = ch.chairs
		for i in chairs.size():
			var s := fposmod(ch.offset + i * total / chairs.size(), total)
			var seg := 0
			while seg < path.size() - 1 and cum[seg + 1] < s:
				seg += 1
			var a := path[seg]
			var b := path[(seg + 1) % path.size()]
			var u := (s - cum[seg]) / maxf(0.01, cum[seg + 1] - cum[seg])
			var f := b - a
			f.y = 0.0
			var bas: Basis = chairs[i].basis
			if f.length_squared() > 0.01:
				bas = Basis.looking_at(f.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(-sin(t * 1.4 + i) * 3.0))
			chairs[i].global_transform = Transform3D(bas, a.lerp(b, u))
	for L in lamps:
		if not L[2] or not L[0].visible:
			continue
		var k: float = night if L[1] else 1.0
		L[0].light_energy = L[3] * k * (0.8 + 0.2 * sin(t * 13.0 + L[4] * 7.0) * sin(t * 7.3 + L[4]))
	# drift clouds with the wind, wrapping around the island
	var wind := Vector3(3.2, 0, -1.4) * dt
	for c in clouds:
		var p := c.position + wind
		if p.x > 1200.0:
			p.x -= 2400.0
		if p.z < -1200.0:
			p.z += 2400.0
		c.position = p


class Emitters:
	## Chimney smoke, campfires and waterfall mist as GPU particles.
	static func _ramp(c0: Color, c1: Color, a0: float, a1: float) -> GradientTexture1D:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
		g.colors = PackedColorArray([Color(c0, 0.0), Color(c0.lerp(c1, 0.12), a0), Color(c0.lerp(c1, 0.6), a1), Color(c1, 0.0)])
		var t := GradientTexture1D.new()
		t.gradient = g
		return t

	static func _curve(a: float, b: float) -> CurveTexture:
		var c := Curve.new()
		c.max_value = maxf(a, b)
		c.add_point(Vector2(0, a))
		c.add_point(Vector2(1, b))
		var t := CurveTexture.new()
		t.curve = c
		return t

	static func _system(amount: int, life: float, mat: Material) -> GPUParticles3D:
		var ps := GPUParticles3D.new()
		ps.amount = amount
		ps.lifetime = life
		ps.local_coords = false
		ps.emitting = false
		ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ps.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 34, 24))
		var q := QuadMesh.new()
		q.material = mat
		ps.draw_pass_1 = q
		return ps

	static func make(kind: String, scale: float) -> GPUParticles3D:
		var smoke_mat: Material = load("res://materials/smoke.tres")
		match kind:
			"Fire":
				var ps := _system(24, 0.8, load("res://materials/spark.tres"))
				var m := ParticleProcessMaterial.new()
				m.direction = Vector3.UP
				m.spread = 10.0
				m.initial_velocity_min = 0.6
				m.initial_velocity_max = 1.6
				m.gravity = Vector3.ZERO
				m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				m.emission_sphere_radius = 0.3
				m.scale_min = 0.35
				m.scale_max = 0.8
				m.scale_curve = _curve(1.0, 0.2)
				m.color = Color(1.0, 0.7, 0.3, 0.9)
				m.color_ramp = _ramp(Color(1.0, 0.8, 0.4), Color(0.9, 0.2, 0.05), 1.0, 0.6)
				ps.process_material = m
				var smoke := _system(16, 4.0, smoke_mat)
				var sm := ParticleProcessMaterial.new()
				sm.direction = Vector3.UP
				sm.spread = 6.0
				sm.initial_velocity_min = 0.8
				sm.initial_velocity_max = 0.8
				sm.gravity = Vector3(0.1, 0.0, -0.05)
				sm.scale_min = 0.6
				sm.scale_max = 1.4
				sm.scale_curve = _curve(0.6, 2.2)
				sm.color = Color(0.5, 0.5, 0.5, 0.35)
				sm.color_ramp = _ramp(Color.WHITE, Color.GRAY, 0.5, 0.3)
				smoke.process_material = sm
				smoke.position = Vector3(0, 1.2, 0)
				ps.add_child(smoke)
				return ps
			"Mist":
				var ps := _system(24, 3.0, smoke_mat)
				var m := ParticleProcessMaterial.new()
				m.direction = Vector3.UP
				m.spread = 180.0
				m.initial_velocity_min = 1.5
				m.initial_velocity_max = 1.5
				m.gravity = Vector3.ZERO
				m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				m.emission_sphere_radius = 2.0
				m.scale_min = 2.0
				m.scale_max = 4.0
				m.color = Color(1, 1, 1, 0.25)
				m.color_ramp = _ramp(Color.WHITE, Color.WHITE, 1.0, 0.7)
				ps.process_material = m
				return ps
		var sp := _system(18, 6.5, smoke_mat)
		var mm := ParticleProcessMaterial.new()
		mm.direction = Vector3.UP
		mm.spread = 5.0
		mm.initial_velocity_min = 0.6
		mm.initial_velocity_max = 1.1
		mm.gravity = Vector3(0.28, 0.0, -0.1)
		mm.damping_min = 0.05
		mm.damping_max = 0.1
		mm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		mm.emission_sphere_radius = 0.15
		mm.angle_min = 0.0
		mm.angle_max = 360.0
		mm.scale_min = 0.8 * scale
		mm.scale_max = 1.6 * scale
		mm.scale_curve = _curve(0.5, 3.0)
		mm.color = Color(0.86, 0.86, 0.88, 0.4)
		mm.color_ramp = _ramp(Color.WHITE, Color(0.7, 0.7, 0.72), 0.55, 0.35)
		sp.process_material = mm
		return sp

	static func set_on(ps: GPUParticles3D, on: bool) -> void:
		ps.emitting = on
		for c in ps.get_children():
			if c is GPUParticles3D:
				c.emitting = on
