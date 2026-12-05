class_name Ambient
extends Node3D
## Life around the player: circling birds and coastal gulls, animals (deer, foxes, wolves, farm
## animals and dogs from the animated pack) that graze, wander and bolt from the car,
## tumbleweeds in the desert, and weather particles (snow, fireflies, blowing sand, falling leaves).

const WIND := Vector2(0.86, -0.5)

var car: Car
var cam: Camera3D
var flocks: Array = []   # {birds: [[node, wl, wr, phase]], center, radius, height, ang, ang_speed, gulls}
var deer: Array = []     # procedural fallback deer: {node, legs, head, home, heading, speed, timer, phase, state}
var animals: Array = []  # {a: Animals.Animal, home, heading, speed, timer, state, run, wild, on}
var use_pack_animals := false
var weeds: Array[RigidBody3D] = []
var snow: GPUParticles3D
var fireflies: GPUParticles3D
var sand: GPUParticles3D
var leaves: GPUParticles3D
var _relocate := 0.0
var _world_mat: Material


func _ready() -> void:
	_world_mat = load("res://materials/world.tres")
	for i in 4:
		flocks.append(_make_flock(i >= 3))
	use_pack_animals = Animals.available("Deer")
	if use_pack_animals:
		for i in 9:
			animals.append({"a": null, "home": Vector3.ZERO, "heading": 0.0, "speed": 0.0, "timer": 0.0, "state": 0, "run": 8.0, "wild": true, "on": false})
	else:
		for i in 6:
			deer.append(_make_deer(i))
	for i in 7:
		weeds.append(_make_weed(i))
	var dust: Material = load("res://materials/dust.tres")
	snow = _weather(900, 7.0, dust, Color(1, 1, 1, 0.9), 0.12, 0.22, Vector3(35, 1, 35), Vector3(0.35, -1.0, -0.04), 22.0, 1.7, 2.9)
	fireflies = _weather(110, 6.0, load("res://materials/spark.tres"), Color(0.75, 1.0, 0.35, 1.0), 0.12, 0.2, Vector3(30, 3, 30), Vector3.UP, 180.0, 0.05, 0.35)
	var fg := Gradient.new()
	fg.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.7, 1.0])
	fg.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fg
	(fireflies.process_material as ParticleProcessMaterial).color_ramp = ft
	sand = _weather(120, 4.0, dust, Color(0.92, 0.8, 0.6, 0.28), 0.6, 1.6, Vector3(40, 0.5, 40), Vector3(0.9, 0.02, -0.4), 8.0, 5.5, 9.5)
	leaves = _weather(80, 8.0, dust, Color(0.95, 0.55, 0.2, 0.9), 0.12, 0.22, Vector3(30, 2, 30), Vector3(0.6, -0.7, -0.1), 35.0, 1.0, 2.0)
	var lg := Gradient.new()
	lg.colors = PackedColorArray([Color(1, 1, 1), Color(0.88, 0.5, 0.75)])
	var lt := GradientTexture1D.new()
	lt.gradient = lg
	(leaves.process_material as ParticleProcessMaterial).color_initial_ramp = lt


func _weather(amount: int, life: float, mat: Material, c: Color, s0: float, s1: float, box: Vector3, dir: Vector3, spread: float, v0: float, v1: float) -> GPUParticles3D:
	var ps := GPUParticles3D.new()
	ps.amount = amount
	ps.lifetime = life
	ps.local_coords = false
	ps.amount_ratio = 0.0
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 50, 120))
	var q := QuadMesh.new()
	q.material = mat
	ps.draw_pass_1 = q
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = box
	m.direction = dir.normalized()
	m.spread = spread
	m.initial_velocity_min = v0
	m.initial_velocity_max = v1
	m.gravity = Vector3.ZERO
	m.scale_min = s0
	m.scale_max = s1
	m.color = c
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.1, 0.85, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	ps.process_material = m
	add_child(ps)
	ps.emitting = false
	return ps


func _mi(mesh: String, parent: Node3D, mat: Material = null, shadows := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://world/meshes/" + mesh + ".res")
	mi.material_override = mat if mat != null else _world_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# ------------------------------------------------------------------ birds
func _make_flock(gulls: bool) -> Dictionary:
	var f := {"gulls": gulls, "radius": randf_range(40, 90), "height": randf_range(25, 55),
		"ang_speed": randf_range(0.12, 0.22) * (1.0 if randf() > 0.5 else -1.0), "ang": randf() * TAU, "center": Vector3.ZERO, "birds": []}
	var mat := _world_mat
	if gulls:
		mat = _world_mat.duplicate()
		mat.set_shader_parameter("tint", Vector4(3.8, 3.8, 3.6, 1))
	for i in randi_range(5, 8):
		var b := Node3D.new()
		add_child(b)
		_mi("bird_body", b, mat)
		var wl := _mi("bird_wing", b, mat)
		var wr := _mi("bird_wing_r", b, mat)
		b.scale = Vector3.ONE * (1.5 if gulls else 1.0)
		b.visible = false
		f.birds.append([b, wl, wr, randf() * 6.0])
	return f


# ------------------------------------------------------------------ deer
func _make_deer(i: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	_mi("deer_body", root, null, true)
	var neck := Node3D.new()
	neck.position = Vector3(0, 1.25, -0.55)
	root.add_child(neck)
	_mi("deer_head%d" % (i % 2), neck, null, true)
	var legs: Array[Node3D] = []
	for k in 4:
		var l := Node3D.new()
		l.position = Vector3(-0.18 if k % 2 == 0 else 0.18, 0.82, -0.5 if k < 2 else 0.5)
		root.add_child(l)
		_mi("deer_leg", l, null, true)
		legs.append(l)
	root.visible = false
	return {"node": root, "legs": legs, "head": neck, "home": Vector3.ZERO, "heading": randf() * TAU,
		"speed": 0.0, "timer": randf_range(2, 6), "phase": randf() * 6.0, "state": 0}


# ------------------------------------------------------------------ tumbleweeds
func _make_weed(i: int) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = 2.0
	rb.linear_damp = 0.2
	rb.angular_damp = 0.2
	rb.collision_layer = 4
	rb.collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.5
	cs.shape = sp
	rb.add_child(cs)
	_mi("weed_%d" % i, rb, null, true)
	add_child(rb)
	_set_weed(rb, false)
	return rb


func _set_weed(rb: RigidBody3D, on: bool) -> void:
	rb.visible = on
	rb.freeze = not on
	rb.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


# ------------------------------------------------------------------ public
func startle(pos: Vector3, radius: float) -> void:
	for d in deer:
		if d.node.visible and d.node.global_position.distance_squared_to(pos) < radius * radius:
			_flee(d, pos)
	for an in animals:
		if an.on and an.a.node.global_position.distance_squared_to(pos) < radius * radius:
			_flee_animal(an, pos)


func _flee_animal(an: Dictionary, from: Vector3) -> void:
	var away: Vector3 = an.a.node.global_position - from
	an.heading = atan2(away.x, away.z) + deg_to_rad(randf_range(-30, 30))
	an.state = 2
	an.timer = randf_range(3, 5) if an.wild else randf_range(1.5, 2.5)


func _flee(d: Dictionary, from: Vector3) -> void:
	var away: Vector3 = d.node.global_position - from
	d.heading = atan2(away.x, away.z) + deg_to_rad(randf_range(-25, 25))
	d.state = 2
	d.timer = randf_range(3, 5)


# ------------------------------------------------------------------ update
func _process(dt: float) -> void:
	if car == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var cp := car.global_position
	var w := WorldData.weights(cp.x, cp.z)
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	var inside := car.in_tunnel
	_relocate -= dt
	if _relocate <= 0.0:
		_relocate = 1.0
		_relocate_all(cp)
	# birds
	for f in flocks:
		var show: bool = night < 0.6 and not inside
		f.ang += f.ang_speed * dt
		var sgn := signf(f.ang_speed)
		for i in f.birds.size():
			var b: Array = f.birds[i]
			var node: Node3D = b[0]
			node.visible = show
			if not show:
				continue
			var a: float = f.ang + i * 0.18
			var r: float = f.radius + sin(t * 0.5 + i) * 6.0
			var p: Vector3 = f.center + Vector3(cos(a) * r, f.height + sin(t * 0.8 + i * 1.3) * 3.0, sin(a) * r)
			var tangent := Vector3(-sin(a), 0, cos(a)) * sgn
			node.global_transform = Transform3D(Basis.looking_at(tangent, Vector3.UP) * Basis(Vector3.BACK, deg_to_rad(-sgn * 18.0)) * Basis.from_scale(node.scale), p)
			var flap := sin(t * (6.0 if f.gulls else 11.0) + b[3]) * (25.0 if f.gulls else 40.0)
			if f.gulls and sin(t * 0.7 + b[3]) > 0.3:
				flap = 8.0   # gliding
			b[1].rotation = Vector3(0, 0, deg_to_rad(flap))
			b[2].rotation = Vector3(0, 0, deg_to_rad(-flap))
	# deer
	for d in deer:
		var node: Node3D = d.node
		if not node.visible:
			continue
		var dist := (cp - node.global_position).length()
		if d.state != 2 and dist < 28.0 + absf(car.speed) * 1.2:
			_flee(d, cp)
		d.timer -= dt
		var target_speed := 10.0 if d.state == 2 else (1.4 if d.state == 1 else 0.0)
		if d.timer <= 0.0:
			if d.state == 2:
				d.state = 0
				d.timer = randf_range(3, 7)
			else:
				d.state = 1 if d.state == 0 else 0
				d.timer = randf_range(2, 6)
				d.heading += deg_to_rad(randf_range(-70, 70))
		var to_home: Vector3 = d.home - node.global_position
		to_home.y = 0.0
		if to_home.length() > 60.0 and d.state != 2:
			d.heading = atan2(to_home.x, to_home.z)
		d.speed = move_toward(d.speed, target_speed, dt * 12.0)
		var fwd := Vector3(sin(d.heading), 0, cos(d.heading))
		var np: Vector3 = node.global_position + fwd * d.speed * dt
		if WorldData.road_dist(np.x, np.z) < 0.0 and d.state != 2:
			d.heading += deg_to_rad(120.0) * dt
		np.y = WorldData.ground_height(np.x, np.z)
		if np.y < WorldData.water_level_at(np.x, np.z):
			d.heading += PI
			np = node.global_position
		var gait := 14.0 if d.state == 2 else 6.0
		if d.state == 2:
			np.y += absf(sin(t * gait * 0.5 + d.phase)) * 0.25
		node.global_position = np
		node.rotation.y = lerp_angle(node.rotation.y, d.heading + PI, clampf(dt * 6.0, 0.0, 1.0))
		var swing := sin(t * gait + d.phase) * (45.0 if d.state == 2 else 22.0) if d.speed > 0.2 else 0.0
		for k in 4:
			d.legs[k].rotation.x = deg_to_rad(-(swing if (k == 0 or k == 3) else -swing))
		var head_down := 55.0 + sin(t * 1.5 + d.phase) * 6.0 if d.state == 0 else (-10.0 if d.state == 2 else 0.0)
		d.head.rotation.x = lerpf(d.head.rotation.x, deg_to_rad(-head_down), clampf(dt * 3.0, 0.0, 1.0))
	_update_animals(dt, cp)
	# tumbleweeds roll downwind and bounce
	for wd in weeds:
		if not wd.visible:
			continue
		wd.apply_central_force(Vector3(WIND.x, 0, WIND.y) * 9.0 + Vector3.UP * (60.0 if randf() < 0.01 else 0.0))
		if wd.global_position.distance_squared_to(cp) > 150.0 * 150.0 or wd.global_position.y < -5.0:
			_set_weed(wd, false)
	# weather near the camera
	var c := cam.global_position if cam != null else cp
	var cfwd := -car.global_basis.z
	var sl := WorldData.snow_line(cp.z)
	var snowy := clampf(maxf(smoothstep(300.0, 420.0, -cp.z) * w[5] * 2.0, smoothstep(sl - 10.0, sl + 10.0, cp.y)), 0.0, 1.0)
	_rate(snow, 0.0 if inside else snowy, c + Vector3(0, 16, 0))
	var forest := clampf(w[3] + w[1] * 0.5 + w[4] * 0.4, 0.0, 1.0)
	_rate(fireflies, 0.0 if inside else night * forest, c + Vector3(0, 1.5, 0) + cfwd * 18.0)
	_rate(sand, 0.0 if inside or night > 0.6 else smoothstep(0.55, 0.85, w[0]), c + Vector3(-25, 0.8, 15) + cfwd * 20.0)
	_rate(leaves, 0.0 if inside or night > 0.7 else w[3], c + Vector3(0, 10, 0) + cfwd * 10.0)


func _rate(ps: GPUParticles3D, ratio: float, pos: Vector3) -> void:
	if Settings.get_v("safe"):
		ratio = 0.0
	ps.emitting = ratio > 0.001
	ps.amount_ratio = clampf(ratio, 0.0, 1.0)
	ps.global_position = pos


func _relocate_all(cp: Vector3) -> void:
	var w := WorldData.weights(cp.x, cp.z)
	# flocks circle within view of the player
	for f in flocks:
		if (f.center as Vector3).distance_squared_to(cp) < 260.0 * 260.0:
			continue
		var o := Vector2.from_angle(randf() * TAU) * randf_range(80, 200)
		var c := cp + Vector3(o.x, 0, o.y)
		if f.gulls:
			# gulls prefer the coast: walk outwards to the shoreline
			var dir := Vector2(c.x, c.z).normalized()
			var cc := Vector2(c.x, c.z) + dir * (WorldData.coast_dist(c.x, c.z) - 20.0)
			if cc.distance_to(Vector2(cp.x, cp.z)) < 400.0:
				c = Vector3(cc.x, 0, cc.y)
		c.y = maxf(WorldData.ground_height(c.x, c.z), 0.0)
		f.center = c
	_relocate_animals(cp)
	# deer graze in forests and pine hills
	for d in deer:
		var node: Node3D = d.node
		if node.visible and node.global_position.distance_squared_to(cp) < 240.0 * 240.0:
			continue
		node.visible = false
		for tries in 6:
			var o := Vector2.from_angle(randf() * TAU) * randf_range(70, 180)
			var x := cp.x + o.x
			var z := cp.z + o.y
			if not WorldData.in_world(x, z, 20.0):
				continue
			var ww := WorldData.weights(x, z)
			var h := WorldData.ground_height(x, z)
			if ww[3] + ww[4] + ww[1] * 0.5 < 0.5 or h < WorldData.water_level_at(x, z) + 1.0 or WorldData.road_dist(x, z) < 8.0 or ww[6] < 0.8:
				continue
			d.home = Vector3(x, h, z)
			node.global_position = d.home
			d.state = 0
			d.timer = randf_range(2, 6)
			node.visible = true
			break
	# tumbleweeds spawn upwind in the desert
	if w[0] > 0.6:
		for wd in weeds:
			if wd.visible:
				continue
			var o := -WIND * randf_range(40, 90) + Vector2.from_angle(randf() * TAU) * randf() * 50.0
			var x := cp.x + o.x
			var z := cp.z + o.y
			if WorldData.weights(x, z)[0] < 0.6:
				continue
			_set_weed(wd, true)
			wd.global_position = Vector3(x, WorldData.ground_height(x, z) + 1.0, z)
			wd.linear_velocity = Vector3(WIND.x, 0, WIND.y) * 4.0
			break


# ------------------------------------------------------------------ animated animals
func _update_animals(dt: float, cp: Vector3) -> void:
	for an in animals:
		if not an.on:
			continue
		var a: Animals.Animal = an.a
		var node := a.node
		var dist := (cp - node.global_position).length()
		var scare := (28.0 + absf(car.speed) * 1.2) if an.wild else (7.0 + absf(car.speed) * 0.4)
		if an.state != 2 and dist < scare and (an.wild or absf(car.speed) > 2.0):
			_flee_animal(an, cp)
		an.timer -= dt
		if an.timer <= 0.0:
			if an.state == 2:
				an.state = 0
				an.timer = randf_range(3, 7)
			else:
				an.state = 1 if an.state == 0 else 0
				an.timer = randf_range(3, 8) if an.state == 0 else randf_range(2, 6)
				an.heading += deg_to_rad(randf_range(-80, 80))
		var to_home: Vector3 = an.home - node.global_position
		to_home.y = 0.0
		if to_home.length() > (60.0 if an.wild else 25.0) and an.state != 2:
			an.heading = atan2(to_home.x, to_home.z)
			an.state = 1
		var target_speed: float = an.run if an.state == 2 else (1.3 if an.state == 1 else 0.0)
		an.speed = move_toward(an.speed, target_speed, dt * (14.0 if an.state == 2 else 3.0))
		var fwd := Vector3(sin(an.heading), 0, cos(an.heading))
		var np: Vector3 = node.global_position + fwd * an.speed * dt
		if WorldData.road_dist(np.x, np.z) < 0.0 and an.state != 2:
			an.heading += deg_to_rad(120.0) * dt
		np.y = WorldData.ground_height(np.x, np.z)
		if np.y < WorldData.water_level_at(np.x, np.z):
			an.heading += PI
			np = node.global_position
		node.global_position = np
		node.rotation.y = lerp_angle(node.rotation.y, an.heading, clampf(dt * 5.0, 0.0, 1.0))
		if an.speed > an.run * 0.45:
			a.play("Gallop", 0.2, clampf(an.speed / an.run, 0.6, 1.4))
		elif an.speed > 0.15:
			a.play("Walk", 0.3, clampf(an.speed / 1.3, 0.5, 1.6))
		else:
			a.play(an.get("idle", "Idle"), 0.5, 1.0)


func _pick_species(x: float, z: float) -> Array:
	## [species list, herd size, wild]
	var p := Vector3(x, 0, z)
	for pl in WorldData.places:
		var d := Vector2(pl.x - x, pl.z - z).length()
		if pl.kind == "Farm" and d < 160.0:
			return [["Cow", "Cow", "Bull", "Horse", "Horse_White", "Donkey", "Alpaca"], 4, false]
		if pl.kind in ["Village", "Campsite", "Cabin", "SkiLodge"] and d < pl.radius + 40.0:
			return [["Husky", "ShibaInu"] if pl.kind != "SkiLodge" else ["Husky"], 1, false]
	var w := WorldData.weights(x, z)
	if w[0] > 0.55:
		return [["Donkey", "Fox"], 2, true]
	if w[5] > 0.45 or WorldData.ground_height(x, z) > WorldData.snow_line(z) - 10.0:
		return [["Wolf", "Wolf", "Stag"], 3, true]
	if w[3] + w[4] > 0.5:
		return [["Deer", "Deer", "Stag", "Fox"], 3, true]
	if w[2] > 0.4:
		return [["Horse", "Cow", "Alpaca"], 2, false]
	return [["Deer", "Fox", "Horse"], 2, true]


func _relocate_animals(cp: Vector3) -> void:
	# keep herds within a few hundred metres; respawn the ones left behind
	var free: Array = []
	for an in animals:
		if an.on and an.a.node.global_position.distance_squared_to(cp) < 260.0 * 260.0:
			continue
		if an.on:
			an.a.node.queue_free()
			an.on = false
			an.a = null
		free.append(an)
	if free.size() < 3:
		return
	for tries in 8:
		var o := Vector2.from_angle(randf() * TAU) * randf_range(70, 170)
		var x := cp.x + o.x
		var z := cp.z + o.y
		if not WorldData.in_world(x, z, 20.0):
			continue
		var h := WorldData.ground_height(x, z)
		if h < WorldData.water_level_at(x, z) + 1.0 or WorldData.road_dist(x, z) < 8.0 or WorldData.tube_at(Vector3(x, h + 1.0, z)) != null:
			continue
		var pick := _pick_species(x, z)
		var list: Array = pick[0]
		var n: int = mini(pick[1], free.size())
		for k in n:
			var an: Dictionary = free[k]
			var sp: String = list[randi() % list.size()]
			if not Animals.available(sp):
				continue
			var a := Animals.make(sp)
			add_child(a.node)
			var off := Vector2.from_angle(randf() * TAU) * randf_range(1.5, 6.0)
			var px := x + off.x
			var pz := z + off.y
			a.node.global_position = Vector3(px, WorldData.ground_height(px, pz), pz)
			an.a = a
			an.on = true
			an.home = Vector3(x, h, z)
			an.heading = randf() * TAU
			a.node.rotation.y = an.heading
			an.state = 0
			an.timer = randf_range(1, 6)
			an.speed = 0.0
			an.wild = pick[2]
			an.run = Animals.SPECIES.get(sp, {}).get("run", 8.0)
			an.idle = ["Eating", "Idle", "Idle_2", "Idle_Headlow", "Idle_2_HeadLow"][randi() % 5]
			if not a.has(an.idle):
				an.idle = "Idle"
			if a.player:
				a.player.seek(randf() * 2.0, true)
		return
