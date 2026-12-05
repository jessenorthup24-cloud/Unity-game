class_name Car
extends RigidBody3D
## Raycast-suspension vehicle: spring/damper per wheel, friction circle per surface, AWD 40/60,
## handbrake drifts, air control, anti-roll bars, downforce, buoyancy. Forward is -Z.
## Every vehicle in VehicleCatalog drives on four suspension rays; motorcycles use a narrow
## track, keep themselves upright and lean their model (and rider) into the bends.

signal landed(air_time: float)
signal impact(strength: float)
signal vehicle_changed

const CLASSIC_MOUNTS := [Vector3(-0.86, 0.86, -1.36), Vector3(0.86, 0.86, -1.36), Vector3(-0.86, 0.86, 1.3), Vector3(0.86, 0.86, 1.3)]
const GRIP := [1.18, 0.86, 0.9, 0.74, 0.8, 0.6, 0.2, 0.95, 1.0, 1.1, 0.6]
const DRAG := [0.15, 0.5, 0.6, 2.2, 0.9, 1.4, 0.15, 0.15, 0.15, 0.15, 0.15]
const LOOSE := [false, true, true, true, true, true, false, true, false, false, false]
const GEAR_TOP := [0.0, 9.0, 17.0, 26.0, 35.0, 99.0]
const SPRING_PER_KG := 26.7
const STATIC_SAG := 9.81 / 4.0 / SPRING_PER_KG

var rest_length := 0.5
var spring_k := 36000.0
var damper := 3700.0
var anti_roll := 9000.0
var max_steer := 34.0
var engine_force := 9200.0
var brake_force := 16000.0
var top_speed := 45.0
var reverse_top := 11.0
var grip_road := 1.0
var grip_off := 1.0

# the current vehicle
var spec: Dictionary = {}
var is_bike := false
var mounts: Array[Vector3] = []
var radius := PackedFloat32Array([0.44, 0.44, 0.44, 0.44])
var size := Vector3(1.9, 1.9, 4.6)     # model bounds
var front_z := -2.3
var rear_z := 2.3
var exhaust_pos := Vector3(0.5, 0.55, 2.3)
var hood_pos := Vector3(0, 1.72, -0.45)
var cam_scale := 1.0
var lean := 0.0

# inputs (set by the HUD)
var throttle_in := 0.0
var brake_in := 0.0
var steer_in := 0.0
var handbrake_in := false
var light_mode := 0   # 0 auto, 1 on, 2 off

# state
var speed := 0.0          # signed forward speed m/s
var rpm := 900.0
var gear := 1
var reversing := false
var wheels_down := 0
var air_time := 0.0
var slip := 0.0
var drift_angle := 0.0
var main_surface := WorldData.S.ASPHALT
var in_tunnel := false
var in_water := false
var lights_on := false
var load_factor := 1.0
var grounded := [false, false, false, false]
var contact := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var contact_normal := [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
var surface := [0, 0, 0, 0]
var wheel_slip := [0.0, 0.0, 0.0, 0.0]
var compression := [0.0, 0.0, 0.0, 0.0]

var _steer_smooth := 0.0
var _exposure := 1.0
var _exposure_cur := 1.0
var _tunnel_timer := 0.0
var _spin := [0.0, 0.0, 0.0, 0.0]
var _last_comp := [0.0, 0.0, 0.0, 0.0]
var _susp_len := [0.5, 0.5, 0.5, 0.5]
var _shift_timer := 0.0
var _was_air := false
var _last_vel := Vector3.ZERO
var _surf_cache := {}

var model: Node3D
var vis_wheels: Array = []   # {pivot, spin, mounts, steer, flip}
var shapes: Array[Node] = []
var paint_mats: Array[ShaderMaterial] = []
var light_mats: Array[ShaderMaterial] = []
var mat_head: ShaderMaterial
var mat_tail: ShaderMaterial
var beams: MeshInstance3D
var head_light: SpotLight3D
var ray := PhysicsRayQueryParameters3D.new()
var _mass_k := 1.0
var _mat_cache := {}


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.02
	angular_damp = 0.6
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = false
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.05
	physics_material_override = pm
	ray.collision_mask = 1
	ray.hit_back_faces = true
	head_light = SpotLight3D.new()
	head_light.rotation_degrees = Vector3(-7, 0, 0)
	head_light.spot_range = 60.0
	head_light.spot_angle = 42.0
	head_light.spot_attenuation = 0.45
	head_light.light_energy = 3.0
	head_light.light_color = Color(1.0, 0.96, 0.86)
	head_light.light_specular = 0.0
	head_light.shadow_enabled = false
	head_light.visible = false
	add_child(head_light)
	if spec.is_empty():
		set_vehicle(VehicleCatalog.get_spec(Settings.get_v("vehicle")))


## Swaps the vehicle in place (same node, so everything holding a reference keeps working).
func set_vehicle(s: Dictionary) -> void:
	if s.kind != "classic" and not ResourceLoader.exists("res://vehicles/%s.glb" % s.id):
		s = VehicleCatalog.LIST[0]
	spec = s
	is_bike = s.kind == "bike"
	if model != null:
		model.queue_free()
	for c in shapes:
		c.queue_free()
	shapes.clear()
	vis_wheels.clear()
	paint_mats.clear()
	light_mats.clear()
	_mat_cache.clear()
	mat_head = null
	mat_tail = null
	lean = 0.0
	mass = s.mass
	_mass_k = mass / 1350.0
	spring_k = mass * SPRING_PER_KG * s.soft
	damper = mass * 2.74 * sqrt(s.soft)
	anti_roll = mass * float(s.get("roll", 9.0 if is_bike else 6.7))
	rest_length = s.susp
	engine_force = mass * s.accel
	brake_force = mass * 11.85
	top_speed = s.top
	max_steer = s.steer
	grip_road = s.grip
	grip_off = s.offroad
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	if s.kind == "classic":
		_build_classic()
	else:
		_build_model("res://vehicles/%s.glb" % s.id)
	var sag: float = STATIC_SAG / float(s.soft)
	_susp_len.fill(rest_length - sag)
	vehicle_changed.emit()


func _add_box(sz: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	cs.shape = b
	cs.position = pos
	add_child(cs)
	shapes.append(cs)


func _mesh(name: String, mat: Material, parent: Node3D, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://world/meshes/" + name + ".res")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_classic() -> void:
	mounts.assign(CLASSIC_MOUNTS)
	radius = PackedFloat32Array([0.44, 0.44, 0.44, 0.44])
	center_of_mass = Vector3(0, 0.52, -0.08)
	_add_box(Vector3(1.9, 0.72, 4.3), Vector3(0, 0.98, 0))
	_add_box(Vector3(1.7, 0.66, 2.5), Vector3(0, 1.62, 0.75))
	var paint: ShaderMaterial = load("res://materials/car_paint.tres").duplicate()
	var glass: ShaderMaterial = load("res://materials/car_glass.tres").duplicate()
	paint_mats.assign([paint, glass])
	mat_head = load("res://materials/car_head.tres").duplicate()
	mat_tail = load("res://materials/car_tail.tres").duplicate()
	_mesh("car_body", paint, model)
	_mesh("car_glass", glass, model)
	_mesh("car_head", mat_head, model, false)
	_mesh("car_tail", mat_tail, model, false)
	beams = _mesh("car_beams", load("res://materials/car_beams.tres"), model, false)
	beams.visible = false
	var wheel_mesh: Mesh = load("res://world/meshes/car_wheel.res")
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = mounts[i] - Vector3(0, rest_length, 0)
		model.add_child(pivot)
		var spin := MeshInstance3D.new()
		spin.mesh = wheel_mesh
		spin.material_override = load("res://materials/world.tres")
		pivot.add_child(spin)
		vis_wheels.append({"pivot": pivot, "spin": spin, "mounts": [i], "steer": i < 2, "flip": mounts[i].x > 0.0})
	size = Vector3(1.9, 1.95, 4.6)
	front_z = -2.3
	rear_z = 2.3
	exhaust_pos = Vector3(0.5, 0.55, 2.3)
	hood_pos = Vector3(0, 1.72, -0.45)
	cam_scale = 1.0
	head_light.position = Vector3(0, 1.05, -2.3)


func _vehicle_material(src: Material) -> ShaderMaterial:
	if _mat_cache.has(src):
		return _mat_cache[src]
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
	if light:
		light_mats.append(m)
	else:
		paint_mats.append(m)
	_mat_cache[src] = m
	return m


func _apply_materials(mi: MeshInstance3D) -> void:
	for si in mi.mesh.get_surface_count():
		var src := mi.get_active_material(si)
		if src != null:
			mi.set_surface_override_material(si, _vehicle_material(src))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_model(path: String) -> void:
	var scene: PackedScene = load(path)
	var inst := scene.instantiate()
	var body := inst.find_child("Body", true, false) as MeshInstance3D
	var aabb := body.mesh.get_aabb()
	size = aabb.size
	front_z = aabb.position.z
	rear_z = aabb.end.z
	# wheels: axle pivots, spinning tire/rim and the static bits (fenders, swingarms)
	var found: Array = []
	for n in inst.find_children("Wheel_*", "MeshInstance3D", true, false):
		var w := n as MeshInstance3D
		var idx := w.name.trim_prefix("Wheel_")
		var fix := inst.find_child("WheelFix_" + idx, true, false) as MeshInstance3D
		var r := w.mesh.get_aabb().size.y * 0.5
		found.append({"node": w, "fix": fix, "pos": w.position, "r": r})
	found.sort_custom(func(a, b) -> bool: return a.pos.z < b.pos.z)
	var model_body := body.duplicate() as MeshInstance3D
	model_body.transform = Transform3D.IDENTITY
	# the wheels are children of Body in the glb: drop the copies, they get their own steering pivots
	for c in model_body.get_children():
		model_body.remove_child(c)
		c.free()
	model.add_child(model_body)
	_apply_materials(model_body)
	var sag := STATIC_SAG / float(spec.soft)
	mounts.clear()
	radius = PackedFloat32Array()
	if is_bike:
		# two wheels in line: four rays on a narrow track keep the physics simple and stable
		var fw: Dictionary = found[0]
		var rw: Dictionary = found[found.size() - 1]
		var half := 0.3
		for k in 4:
			var wd: Dictionary = fw if k < 2 else rw
			var x := -half if k % 2 == 0 else half
			mounts.append(Vector3(x, wd.pos.y + rest_length - sag, wd.pos.z))
			radius.append(wd.r)
		for k in 2:
			var wd: Dictionary = fw if k == 0 else rw
			_add_wheel_visual(wd, [k * 2, k * 2 + 1], k == 0)
	else:
		# group by axle: front-most pair steers, the rest drive
		var front: Array = [found[0], found[1]]
		var rear: Array = [found[found.size() - 2], found[found.size() - 1]]
		for axle in [front, rear]:
			axle.sort_custom(func(a, b) -> bool: return a.pos.x < b.pos.x)
			var hx: float = (absf(axle[0].pos.x) + absf(axle[1].pos.x)) * 0.5
			var z: float = (axle[0].pos.z + axle[1].pos.z) * 0.5
			for k in 2:
				var wd: Dictionary = axle[k]
				mounts.append(Vector3(-hx if k == 0 else hx, wd.pos.y + rest_length - sag, z))
				radius.append(wd.r)
		for i in found.size():
			var wd: Dictionary = found[i]
			var best := 0
			var bd := 1e9
			for m in 4:
				var d: float = Vector2(mounts[m].x - wd.pos.x, mounts[m].z - wd.pos.z).length()
				if d < bd:
					bd = d
					best = m
			_add_wheel_visual(wd, [best], best < 2)
	# body collision: convex hull of the body, nudged up off the ground
	var cs := CollisionShape3D.new()
	cs.shape = body.mesh.create_convex_shape(true, true)
	add_child(cs)
	shapes.append(cs)
	var r0: float = radius[0]
	var zc := (mounts[0].z + mounts[2].z) * 0.5
	center_of_mass = Vector3(0, clampf(r0 + 0.12 + size.y * 0.06, 0.35, 1.3), zc)
	if is_bike:
		center_of_mass.y = r0 + 0.1
	if spec.has("com_y"):
		center_of_mass.y = spec.com_y
	# lamps, beams, exhaust, cameras
	var lamps := _find_headlamps(body, aabb)
	var hy: float = lamps[0].y if lamps.size() > 0 else aabb.size.y * 0.45
	head_light.position = Vector3(0, hy, front_z - 0.05)
	_build_beams(lamps)
	exhaust_pos = Vector3(0.15 if is_bike else size.x * 0.25, r0 * (1.1 if is_bike else 0.9), rear_z - (0.25 if is_bike else 0.02))
	hood_pos = Vector3(0, aabb.end.y - 0.12, front_z * 0.15) if not is_bike else Vector3(0, 1.55, -0.15)
	cam_scale = clampf(maxf(size.z / 4.6, size.y / 1.9), 0.85, 1.6) if not is_bike else 0.72
	_add_rider()
	inst.free()


func _add_wheel_visual(wd: Dictionary, ms: Array, steer: bool) -> void:
	var pivot := Node3D.new()
	pivot.position = wd.pos
	model.add_child(pivot)
	var spin := (wd.node as MeshInstance3D).duplicate() as MeshInstance3D
	spin.transform = Transform3D.IDENTITY
	pivot.add_child(spin)
	_apply_materials(spin)
	if wd.fix != null:
		var fix := (wd.fix as MeshInstance3D).duplicate() as MeshInstance3D
		fix.transform = Transform3D.IDENTITY
		pivot.add_child(fix)
		_apply_materials(fix)
	vis_wheels.append({"pivot": pivot, "spin": spin, "mounts": ms, "steer": steer, "flip": false, "base": wd.pos})


## Headlamp centers: the light-material vertices near the nose, one per side.
func _find_headlamps(body: MeshInstance3D, aabb: AABB) -> Array:
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var nl := 0
	var nr := 0
	for si in body.mesh.get_surface_count():
		var m := body.get_active_material(si)
		if not (m is BaseMaterial3D and (m as BaseMaterial3D).emission_enabled):
			continue
		var verts: PackedVector3Array = body.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for v in verts:
			# nose only, and below the roofline (skip light bars and cab lights)
			if v.z > front_z + aabb.size.z * 0.2 or v.y > aabb.position.y + aabb.size.y * 0.62:
				continue
			if v.x < 0.0:
				left += v
				nl += 1
			else:
				right += v
				nr += 1
	var out := []
	if is_bike and nl + nr > 0:
		out.append((left + right) / float(nl + nr))
	else:
		if nl > 0:
			out.append(left / float(nl))
		if nr > 0:
			out.append(right / float(nr))
	if out.is_empty():
		out = [Vector3(-size.x * 0.33, size.y * 0.42, front_z), Vector3(size.x * 0.33, size.y * 0.42, front_z)]
	return out


func _build_beams(lamps: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(1.0, 0.94, 0.82))
	for o3 in lamps:
		var o: Vector3 = o3
		var side := signf(o.x) if absf(o.x) > 0.1 else 0.0
		var e := o + Vector3(side * 1.2, -0.6, -13.0)
		for k in 6:
			var a0 := k / 6.0 * TAU
			var a1 := (k + 1) / 6.0 * TAU
			var r0 := Vector3(cos(a0), sin(a0), 0)
			var r1 := Vector3(cos(a1), sin(a1), 0)
			var q := [o + r0 * 0.1, e + r0 * 2.6, e + r1 * 2.6, o + r1 * 0.1]
			for t in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[t])
	st.generate_normals()
	beams = MeshInstance3D.new()
	beams.mesh = st.commit()
	beams.material_override = load("res://materials/car_beams.tres")
	beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beams.visible = false
	model.add_child(beams)


func _add_rider() -> void:
	var path := "res://vehicles/rider_%s.glb" % spec.id
	if not ResourceLoader.exists(path):
		return
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var copy := m.duplicate() as MeshInstance3D
		copy.transform = m.global_transform if m.is_inside_tree() else _accum(m, inst)
		model.add_child(copy)
		_apply_materials(copy)
	inst.free()


static func _accum(n: Node3D, root: Node) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func teleport(pos: Vector3, basis_: Basis) -> void:
	freeze = true
	global_transform = Transform3D(basis_, pos)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = false
	for i in 4:
		_last_comp[i] = 0.0
		_susp_len[i] = rest_length - STATIC_SAG / float(spec.get("soft", 1.0))
	air_time = 0.0
	lean = 0.0
	_last_vel = Vector3.ZERO


func _surface_of(hit: Dictionary) -> int:
	var col = hit.collider
	if col == null:
		return WorldData.S.CONCRETE
	if col.has_meta("terrain"):
		var p: Vector3 = hit.position
		return WorldData.surface_at(p.x, p.z, p.y, hit.normal.y)
	var id: int = col.get_instance_id()
	if not _surf_cache.has(id):
		_surf_cache[id] = WorldData.surface_from_name(col.get_meta("surface", "Concrete"))
	return _surf_cache[id]


func _point_velocity(p: Vector3) -> Vector3:
	var com := global_transform * center_of_mass
	return linear_velocity + angular_velocity.cross(p - com)


func _physics_process(dt: float) -> void:
	var xf := global_transform
	var up := xf.basis.y
	var fwd_car := -xf.basis.z
	var vel := linear_velocity
	speed = vel.dot(fwd_car)
	var abs_speed := absf(speed)
	var space := get_world_3d().direct_space_state

	# ---------------- driver intent
	var drive := 0.0
	var brake := 0.0
	reversing = false
	if throttle_in > 0.01:
		if speed < -1.0:
			brake = throttle_in
		else:
			drive = throttle_in
	if brake_in > 0.01:
		if speed > 1.0:
			brake = maxf(brake, brake_in)
		elif throttle_in < 0.01:
			drive = -brake_in
			reversing = true
	var steer_rate := 3.4 if absf(steer_in) > absf(_steer_smooth) else 5.5
	_steer_smooth = move_toward(_steer_smooth, steer_in, steer_rate * dt)
	var steer_angle := deg_to_rad(_steer_smooth * max_steer * lerpf(1.0, 0.34, clampf(abs_speed / 38.0, 0.0, 1.0)))

	# ---------------- wheels
	var down := 0
	var slip_sum := 0.0
	var load_sum := 0.0
	var main_s := main_surface
	var best_load := -1.0
	var quarter := mass * 0.25
	for i in 4:
		var front := i < 2
		var wr: float = radius[i]
		var mount: Vector3 = xf * mounts[i]
		var ray_len := rest_length + wr
		ray.from = mount
		ray.to = mount - up * ray_len
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			grounded[i] = true
			down += 1
			var dist: float = mount.distance_to(hit.position)
			var len := dist - wr
			var comp := rest_length - len
			var comp_vel: float = (comp - _last_comp[i]) / dt
			_last_comp[i] = comp
			_susp_len[i] = len
			compression[i] = comp / rest_length
			var spring_f := maxf(0.0, comp * spring_k + comp_vel * damper)
			spring_f = minf(spring_f, mass * 9.81 * 2.2)
			apply_force(up * spring_f, mount - xf.origin)
			var n: Vector3 = hit.normal
			contact[i] = hit.position
			contact_normal[i] = n
			var s := _surface_of(hit)
			surface[i] = s
			if spring_f > best_load:
				best_load = spring_f
				main_s = s
			var fwd := fwd_car.rotated(up, -steer_angle) if front else fwd_car
			fwd = (fwd - n * fwd.dot(n)).normalized()
			var side := fwd.cross(n)
			var pv := _point_velocity(hit.position)
			var vf := pv.dot(fwd)
			var vs := pv.dot(side)
			var grip: float = GRIP[s] * (grip_off if LOOSE[s] else grip_road)
			var lat_stiff := 0.95 if front else 0.9
			if not front and handbrake_in:
				grip *= 0.5
				lat_stiff *= 0.3
			# sliding tires keep sliding a bit (fun, catchable drifts)
			var slip_angle := absf(vs) / maxf(4.0, absf(vf))
			if not front:
				grip *= lerpf(1.0, 0.82, clampf((slip_angle - 0.15) * 3.0, 0.0, 1.0))
			var lat_f := -vs * quarter / dt * lat_stiff
			var long_f := 0.0
			if absf(drive) > 0.0:
				var share := 0.4 if front else 0.6
				var top := top_speed if drive > 0.0 else reverse_top
				var curve := clampf(1.0 - pow(clampf(absf(speed) / top, 0.0, 1.0), 2.2), 0.0, 1.0)
				if drive < 0.0 and speed > 0.5:
					curve = 0.0
				long_f += drive * engine_force * (1.0 if drive > 0.0 else 0.6) * curve * share * 0.5
			if brake > 0.0:
				var stop := minf(brake_force * 0.25 * brake, absf(vf) * quarter / dt)
				long_f -= signf(vf) * stop
			if not front and handbrake_in:
				var stop2 := minf(brake_force * 0.3, absf(vf) * quarter / dt)
				long_f -= signf(vf) * stop2
			# rolling resistance + soft ground drag
			long_f -= vf * quarter * (0.02 + DRAG[s] * 0.035 / (grip_off * grip_off if LOOSE[s] else 1.0))
			if absf(drive) < 0.01 and brake < 0.01:
				long_f -= clampf(vf, -1.0, 1.0) * quarter * 0.9
				# parked: hold position on slopes
				if absf(vf) < 1.2 and abs_speed < 1.5:
					long_f -= vf * quarter / dt * 0.5
			var max_f := grip * spring_f * 1.1 + 200.0 * _mass_k
			var f := Vector2(long_f, lat_f)
			var mag := f.length()
			var ws := 0.0
			if mag > max_f:
				ws = clampf((mag - max_f) / (max_f + 1.0), 0.0, 1.0)
				f *= max_f / mag
			wheel_slip[i] = maxf(ws, clampf((slip_angle - 0.2) * 1.6, 0.0, 1.0) * clampf(absf(vs) / 4.0, 0.0, 1.0))
			if not front and handbrake_in and abs_speed > 4.0:
				wheel_slip[i] = maxf(wheel_slip[i], 0.7)
			slip_sum += wheel_slip[i]
			load_sum += spring_f
			var at: Vector3 = hit.position + up * 0.32
			apply_force(fwd * f.x + side * f.y, at - xf.origin)
			var spin_rate := vf / wr
			if absf(drive) > 0.6 and ws > 0.3:
				spin_rate += signf(drive) * 30.0
			if (not front and handbrake_in) or (brake > 0.95 and ws > 0.2):
				spin_rate *= 0.1
			_spin[i] += spin_rate * dt
		else:
			grounded[i] = false
			_last_comp[i] = 0.0
			_susp_len[i] = move_toward(_susp_len[i], rest_length, dt * 3.0)
			compression[i] = 0.0
			wheel_slip[i] = 0.0
			_spin[i] += (drive * 40.0 if absf(drive) > 0.1 else speed / radius[i]) * dt * 0.5
	wheels_down = down
	main_surface = main_s
	slip = clampf(slip_sum / maxf(1, down) * 1.4, 0.0, 1.0) if down > 0 else 0.0
	load_factor = load_sum / (mass * 9.81)

	# anti-roll bars
	for axle in 2:
		var l := axle * 2
		var r := l + 1
		if not grounded[l] and not grounded[r]:
			continue
		var diff: float = (compression[l] if grounded[l] else 0.0) - (compression[r] if grounded[r] else 0.0)
		var ar := diff * anti_roll
		if grounded[l]:
			apply_force(up * ar, xf.basis * mounts[l])
		if grounded[r]:
			apply_force(-up * ar, xf.basis * mounts[r])

	# aero + downforce
	apply_central_force(-vel * vel.length() * 0.55 * _mass_k)
	if down > 0:
		apply_central_force(-up * abs_speed * abs_speed * 2.6 * _mass_k)

	# air control and airtime (angular accelerations in the car's local axes)
	var local_acc := Vector3.ZERO
	if down == 0:
		air_time += dt
		apply_central_force(Vector3.DOWN * 2.4 * mass)
		local_acc = Vector3(-(throttle_in - brake_in) * 2.2, -steer_in * 2.4, -steer_in * 1.2)
		_was_air = air_time > 0.35
	else:
		if _was_air:
			landed.emit(air_time)
		_was_air = false
		air_time = 0.0
		# a little yaw help so drifts feel controllable
		if handbrake_in and abs_speed > 5.0:
			local_acc = Vector3(0, -_steer_smooth * 1.6, 0)
	if local_acc != Vector3.ZERO:
		angular_velocity += xf.basis * local_acc * dt
	if is_bike:
		# a rider balances the bike: damp roll toward level (the lean you see is cosmetic)
		var roll := asin(clampf(xf.basis.x.y, -1.0, 1.0))
		var w_roll := angular_velocity.dot(fwd_car)
		var k := 40.0 if down > 0 else 8.0
		angular_velocity += fwd_car * (roll * k - w_roll * (8.0 if down > 0 else 2.0)) * dt
	# self-righting when stuck on the roof/side
	if up.y < 0.25 and abs_speed < 2.0 and angular_velocity.length() < 1.5:
		var axis := up.cross(Vector3.UP)
		if axis.length() > 0.001:
			angular_velocity += axis.normalized() * 6.0 * dt
		apply_central_force(Vector3.UP * 4.0 * mass)
	if angular_velocity.length() > 7.0:
		angular_velocity = angular_velocity.normalized() * 7.0

	# water: buoyancy + heavy drag
	var pos := xf.origin
	var wl := WorldData.water_level_at(pos.x, pos.z)
	var lake = WorldData.lake_at(pos.x, pos.z, 4.0)
	var frozen: bool = lake != null and lake.frozen
	var depth := wl + 0.2 - (pos.y + 0.6)
	in_water = not frozen and depth > 0.0
	if in_water:
		apply_central_force(Vector3.UP * minf(depth, 1.5) * 7.5 * mass)
		linear_velocity = linear_velocity.lerp(Vector3(0, linear_velocity.y, 0), dt * 1.4)

	# gears for sound
	_shift_timer -= dt
	if reversing:
		gear = -1
	else:
		if gear < 1:
			gear = 1
		if _shift_timer <= 0.0:
			if abs_speed > GEAR_TOP[gear] and gear < 5:
				gear += 1
				_shift_timer = 0.45
			elif gear > 1 and abs_speed < GEAR_TOP[gear - 1] - 3.0:
				gear -= 1
				_shift_timer = 0.35
	var lo: float = 0.0 if gear <= 1 else GEAR_TOP[gear - 1]
	var hi: float = reverse_top if gear < 1 else GEAR_TOP[gear]
	if gear == 5:
		hi = top_speed
	var g01 := clampf((abs_speed - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
	var target_rpm := 900.0 + g01 * 5400.0 + (0.0 if gear <= 1 else 900.0)
	if down == 0 or slip > 0.5:
		target_rpm += absf(throttle_in) * 1800.0
	if abs_speed < 1.0:
		target_rpm = 900.0 + maxf(throttle_in, brake_in) * 2600.0
	rpm = lerpf(rpm, minf(target_rpm, 7000.0), dt * (6.0 if _shift_timer > 0.2 else 10.0))
	var lv := xf.basis.inverse() * vel
	drift_angle = rad_to_deg(atan2(lv.x, absf(lv.z))) if abs_speed > 4.0 else 0.0

	# hits: a sudden velocity change while touching something
	var dv := (linear_velocity - _last_vel).length()
	if dv > 2.5 and get_contact_count() > 0:
		impact.emit(dv)
	_last_vel = linear_velocity


func _process(dt: float) -> void:
	# wheel visuals
	var steer_deg := _steer_smooth * max_steer * lerpf(1.0, 0.34, clampf(absf(speed) / 38.0, 0.0, 1.0))
	for w in vis_wheels:
		var ms: Array = w.mounts
		var sl := 0.0
		var sp := 0.0
		var my := 0.0
		for m in ms:
			sl += _susp_len[m]
			sp += _spin[m]
			my += mounts[m].y
		var n := float(ms.size())
		var pivot: Node3D = w.pivot
		pivot.position.y = my / n - sl / n
		pivot.rotation = Vector3(0, deg_to_rad(-steer_deg) if w.steer else 0.0, 0)
		var spin: Node3D = w.spin
		if w.flip:
			spin.basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, sp / n)
		else:
			spin.basis = Basis(Vector3.RIGHT, -sp / n)
	if is_bike:
		# lean into turns like a real rider: tan(lean) = lateral acceleration / g
		var yaw_rate := angular_velocity.dot(global_basis.y)
		var want := 0.0
		if wheels_down > 0 and absf(speed) > 2.0:
			want = clampf(atan(speed * yaw_rate / 9.81), -0.65, 0.65)
		lean = lerpf(lean, want, clampf(dt * 6.0, 0.0, 1.0))
		model.rotation = Vector3(0, 0, lean)
	# tunnels darken the car and switch the lights on
	_tunnel_timer -= dt
	if _tunnel_timer <= 0.0:
		_tunnel_timer = 0.15
		var t = WorldData.tube_at(global_position + Vector3.UP)
		in_tunnel = t != null
		_exposure = 1.0
		if t != null:
			_exposure = lerpf(1.0, 0.35 if t.style == "Ice" else 0.12, WorldData.tube_depth01(t, global_position))
	_exposure_cur = move_toward(_exposure_cur, _exposure, dt * 2.0)
	for m in paint_mats:
		m.set_shader_parameter("exposure_mul", _exposure_cur)
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	var auto := night > 0.45 or in_tunnel
	lights_on = light_mode == 1 or (light_mode == 0 and auto)
	head_light.visible = lights_on
	var braking := (brake_in > 0.05 and speed > 0.5) or handbrake_in
	var tail := 2.4 if braking else (0.9 if lights_on else 0.0) + (1.5 if reversing else 0.0)
	if mat_head != null:
		mat_head.set_shader_parameter("glow_boost", 2.2 if lights_on else 0.0)
		mat_tail.set_shader_parameter("glow_boost", tail)
	for m in light_mats:
		m.set_shader_parameter("head_glow", 2.0 if lights_on else 0.0)
		m.set_shader_parameter("tail_glow", tail)
		m.set_shader_parameter("exposure_mul", _exposure_cur)
	beams.visible = lights_on and (night > 0.35 or in_tunnel)
