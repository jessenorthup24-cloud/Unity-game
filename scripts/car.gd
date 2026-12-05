class_name Car
extends RigidBody3D
## Raycast-suspension 4x4: spring/damper per wheel, friction circle per surface, AWD 40/60,
## handbrake drifts, air control, anti-roll bars, downforce, buoyancy. Forward is -Z.

signal landed(air_time: float)
signal impact(strength: float)

const MOUNTS := [Vector3(-0.86, 0.86, -1.36), Vector3(0.86, 0.86, -1.36), Vector3(-0.86, 0.86, 1.3), Vector3(0.86, 0.86, 1.3)]
const WHEEL_RADIUS := 0.44
const GRIP := [1.18, 0.86, 0.9, 0.74, 0.8, 0.6, 0.2, 0.95, 1.0, 1.1, 0.6]
const DRAG := [0.15, 0.5, 0.6, 2.2, 0.9, 1.4, 0.15, 0.15, 0.15, 0.15, 0.15]
const GEAR_TOP := [0.0, 9.0, 17.0, 26.0, 35.0, 99.0]

var rest_length := 0.5
var spring_k := 36000.0
var damper := 3700.0
var anti_roll := 9000.0
var max_steer := 34.0
var engine_force := 9200.0
var brake_force := 16000.0
var top_speed := 45.0
var reverse_top := 11.0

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

var wheel_vis: Array[Node3D] = []
var wheel_spin: Array[Node3D] = []
var mat_paint: ShaderMaterial
var mat_glass: ShaderMaterial
var mat_head: ShaderMaterial
var mat_tail: ShaderMaterial
var beams: MeshInstance3D
var head_light: SpotLight3D
var ray := PhysicsRayQueryParameters3D.new()


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _ready() -> void:
	mass = 1350.0
	collision_layer = 2
	collision_mask = 1 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.52, -0.08)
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
	_add_box(Vector3(1.9, 0.72, 4.3), Vector3(0, 0.98, 0))
	_add_box(Vector3(1.7, 0.66, 2.5), Vector3(0, 1.62, 0.75))
	ray.collision_mask = 1
	ray.hit_back_faces = true
	_build_visuals()


func _add_box(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	add_child(cs)


func _mesh(name: String, mat: Material, parent: Node3D = self, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://world/meshes/" + name + ".res")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_visuals() -> void:
	mat_paint = load("res://materials/car_paint.tres").duplicate()
	mat_glass = load("res://materials/car_glass.tres").duplicate()
	mat_head = load("res://materials/car_head.tres").duplicate()
	mat_tail = load("res://materials/car_tail.tres").duplicate()
	_mesh("car_body", mat_paint)
	_mesh("car_glass", mat_glass)
	_mesh("car_head", mat_head, self, false)
	_mesh("car_tail", mat_tail, self, false)
	beams = _mesh("car_beams", load("res://materials/car_beams.tres"), self, false)
	beams.visible = false
	var wheel_mesh: Mesh = load("res://world/meshes/car_wheel.res")
	for i in 4:
		var vis := Node3D.new()
		vis.position = MOUNTS[i] - Vector3(0, rest_length, 0)
		add_child(vis)
		var spin := MeshInstance3D.new()
		spin.mesh = wheel_mesh
		spin.material_override = load("res://materials/world.tres")
		vis.add_child(spin)
		wheel_vis.append(vis)
		wheel_spin.append(spin)
	head_light = SpotLight3D.new()
	head_light.position = Vector3(0, 1.05, -2.3)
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


func teleport(pos: Vector3, basis_: Basis) -> void:
	freeze = true
	global_transform = Transform3D(basis_, pos)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = false
	for i in 4:
		_last_comp[i] = 0.0
		_susp_len[i] = rest_length
	air_time = 0.0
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
		var mount: Vector3 = xf * MOUNTS[i]
		var ray_len := rest_length + WHEEL_RADIUS
		ray.from = mount
		ray.to = mount - up * ray_len
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			grounded[i] = true
			down += 1
			var dist: float = mount.distance_to(hit.position)
			var len := dist - WHEEL_RADIUS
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
			var grip: float = GRIP[s]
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
			long_f -= vf * quarter * (0.02 + DRAG[s] * 0.035)
			if absf(drive) < 0.01 and brake < 0.01:
				long_f -= clampf(vf, -1.0, 1.0) * quarter * 0.9
				# parked: hold position on slopes
				if absf(vf) < 1.2 and abs_speed < 1.5:
					long_f -= vf * quarter / dt * 0.5
			var max_f := grip * spring_f * 1.1 + 200.0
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
			var spin_rate := vf / WHEEL_RADIUS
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
			_spin[i] += (drive * 40.0 if absf(drive) > 0.1 else speed / WHEEL_RADIUS) * dt * 0.5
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
			apply_force(up * ar, xf.basis * MOUNTS[l])
		if grounded[r]:
			apply_force(-up * ar, xf.basis * MOUNTS[r])

	# aero + downforce
	apply_central_force(-vel * vel.length() * 0.55)
	if down > 0:
		apply_central_force(-up * abs_speed * abs_speed * 2.6)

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
	for i in 4:
		var m: Vector3 = MOUNTS[i]
		wheel_vis[i].position = Vector3(m.x, m.y - _susp_len[i], m.z)
		var yaw := 0.0
		if i < 2:
			yaw = _steer_smooth * max_steer * lerpf(1.0, 0.34, clampf(absf(speed) / 38.0, 0.0, 1.0))
		wheel_vis[i].rotation = Vector3(0, deg_to_rad(-yaw), 0)
		if m.x > 0.0:
			wheel_spin[i].basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, _spin[i])
		else:
			wheel_spin[i].basis = Basis(Vector3.RIGHT, -_spin[i])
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
	mat_paint.set_shader_parameter("exposure_mul", _exposure_cur)
	mat_glass.set_shader_parameter("exposure_mul", _exposure_cur)
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	var auto := night > 0.45 or in_tunnel
	lights_on = light_mode == 1 or (light_mode == 0 and auto)
	head_light.visible = lights_on
	mat_head.set_shader_parameter("glow_boost", 2.2 if lights_on else 0.0)
	var braking := (brake_in > 0.05 and speed > 0.5) or handbrake_in
	mat_tail.set_shader_parameter("glow_boost", 2.4 if braking else (0.9 if lights_on else 0.0) + (1.5 if reversing else 0.0))
	beams.visible = lights_on and (night > 0.35 or in_tunnel)
