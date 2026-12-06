class_name CameraRig
extends Camera3D
## Chase / far chase / hood / cinematic / free cameras with touch orbit, shake and speed FOV.
## Free: drag to orbit around the vehicle and the camera stays at that angle (relative to the
## vehicle) instead of easing back behind it.

const MODE_NAMES := ["Chase", "Far", "Hood", "Cinematic", "Free"]
const FREE := 4

var car: Car
var mode := 0
var _vel := Vector3.ZERO
var _heading := Vector3.FORWARD
var _yaw_off := 0.0
var _pitch_off := 0.0
var _orbit_hold := 0.0
var _shake := 0.0
var _fov_kick := 0.0
var _cine_spot := Vector3.ZERO
var _cine_valid := false
var _cine_timer := 0.0
var _sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	mode = int(Settings.get_v("cam"))
	fov = 60.0
	near = 0.3
	far = 1300.0
	_sphere.radius = 0.4
	_query.shape = _sphere
	_query.collision_mask = 1
	Toon.apply()


static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length_squared() > 1e-4 else Vector3.FORWARD


func snap() -> void:
	if car == null:
		return
	_heading = _flat(-car.global_basis.z)
	if mode != FREE:
		_yaw_off = 0.0
		_pitch_off = 0.0
	_cine_valid = false
	_roll_applied = 0.0
	var target := car.global_position + Vector3.UP * 1.4
	global_position = target - _heading * 7.0 + Vector3.UP * 2.4
	look_at(target)
	_vel = Vector3.ZERO


func next_mode() -> void:
	mode = (mode + 1) % MODE_NAMES.size()
	Settings.set_v("cam", mode)
	_cine_valid = false
	_yaw_off = 0.0
	_pitch_off = 0.0


## Drag delta in screen pixels (y down).
func orbit(delta: Vector2) -> void:
	_yaw_off = wrapf(_yaw_off + delta.x * 0.22, -180.0, 180.0)
	_pitch_off = clampf(_pitch_off + delta.y * 0.12, -12.0, 70.0 if mode == FREE else 50.0)
	_orbit_hold = 1.6


func shake(amount: float) -> void:
	_shake = minf(1.2, _shake + amount)


func kick(f: float) -> void:
	_fov_kick = maxf(_fov_kick, f)


static func _smooth_damp(cur: Vector3, target: Vector3, vel: Vector3, smooth: float, dt: float) -> Array:
	# Unity's critically damped SmoothDamp
	smooth = maxf(0.0001, smooth)
	var omega := 2.0 / smooth
	var x := omega * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (vel + omega * change) * dt
	vel = (vel - omega * temp) * e
	var out := target + (change + temp) * e
	return [out, vel]


func _rotate_toward(look_dir: Vector3, t: float) -> void:
	if look_dir.length_squared() < 1e-6:
		return
	var want := Basis.looking_at(look_dir.normalized(), Vector3.UP).get_rotation_quaternion()
	var cur := global_basis.get_rotation_quaternion()
	global_basis = Basis(cur.slerp(want, clampf(t, 0.0, 1.0)))


## Roll (radians, right side down) layered on top of every camera mode, for horizon tilt.
var horizon_roll := 0.0
var _roll_applied := 0.0


func _process(dt: float) -> void:
	if car == null:
		return
	# take last frame's roll off so the follow logic works on the level camera, then put it back
	if _roll_applied != 0.0:
		global_basis = global_basis * Basis(Vector3(0, 0, 1), _roll_applied)
	_follow(dt)
	_roll_applied = horizon_roll
	if _roll_applied != 0.0:
		global_basis = global_basis * Basis(Vector3(0, 0, 1), -_roll_applied)


func _follow(dt: float) -> void:
	var spd := absf(car.speed)
	var car_pos := car.global_position
	_orbit_hold -= dt
	if _orbit_hold <= 0.0 and mode != FREE:
		_yaw_off = lerp_angle(deg_to_rad(_yaw_off), 0.0, dt * 2.2) * 180.0 / PI
		_pitch_off = lerpf(_pitch_off, 0.0, dt * 2.2)
	_fov_kick = move_toward(_fov_kick, 0.0, dt * 8.0)
	_shake = move_toward(_shake, 0.0, dt * 2.5)
	var shake_off := Vector3.ZERO
	if _shake > 0.01:
		shake_off = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.15

	if mode == 2:
		global_position = car.global_transform * car.hood_pos + shake_off * 0.3
		global_basis = car.global_basis * Basis.from_euler(Vector3(deg_to_rad(-4.0 - _pitch_off * 0.3), deg_to_rad(-_yaw_off), 0))
		fov = lerpf(fov, 70.0 + clampf(spd * 0.25, 0.0, 12.0) + _fov_kick, dt * 4.0)
		return
	if mode == 3:
		_cinematic(dt, car_pos, spd)
		return

	# chase: follow the travel direction (or the nose when slow / reversing)
	var fwd := _flat(-car.global_basis.z)
	var v := car.linear_velocity
	v.y = 0.0
	if car.speed > 6.0 and v.length() > 6.0 and mode != FREE:
		fwd = fwd.slerp(v.normalized(), 0.35)
	_heading = _heading.slerp(fwd, clampf(dt * (1.2 if car.wheels_down == 0 else 3.6), 0.0, 1.0)).normalized()
	var is_far := mode == 1
	var k := car.cam_scale
	var dist := (11.5 if is_far else 6.9) * k + spd * (0.05 if is_far else 0.035)
	var height := (4.3 if is_far else 2.35) * lerpf(1.0, k, 0.8)
	var target := car_pos + Vector3.UP * 1.35 * lerpf(1.0, k, 0.6)
	var dir_h := _heading.rotated(Vector3.UP, deg_to_rad(-_yaw_off))
	var p := deg_to_rad(_pitch_off)
	var orbit_dir := (dir_h * cos(p) + Vector3.DOWN * sin(p)).normalized()
	var desired := target - orbit_dir * dist + Vector3.UP * (height - (target.y - car_pos.y) + _pitch_off * 0.03)
	# keep out of terrain and walls
	var dir := desired - target
	var len := dir.length()
	if len > 0.01:
		_query.transform = Transform3D(Basis.IDENTITY, target)
		_query.motion = dir
		var res := get_world_3d().direct_space_state.cast_motion(_query)
		if res.size() == 2 and res[0] < 1.0:
			desired = target + dir / len * maxf(1.2, res[0] * len - 0.15)
	if not car.in_tunnel:
		var g := WorldData.ground_height(desired.x, desired.z)
		if desired.y < g + 0.8:
			desired.y = g + 0.8
		var wl := WorldData.water_level_at(desired.x, desired.z)
		if desired.y < wl + 0.6:
			desired.y = wl + 0.6
	var smooth := 0.14 if car.wheels_down == 0 else 0.06
	var sd := _smooth_damp(global_position, desired, _vel, smooth, dt)
	_vel = sd[1]
	global_position = sd[0] + shake_off
	var look := target + (fwd * clampf(spd * 0.08, 0.0, 3.0) if mode != FREE else Vector3.ZERO)
	_rotate_toward(look - global_position, dt * 14.0)
	fov = lerpf(fov, 58.0 + clampf(spd * 0.32, 0.0, 16.0) + _fov_kick, dt * 3.0)


func _cinematic(dt: float, car_pos: Vector3, spd: float) -> void:
	_cine_timer -= dt
	var v := car.linear_velocity
	var travel := _flat(v) if v.length_squared() > 4.0 else _flat(-car.global_basis.z)
	var behind := _cine_valid and (car_pos - _cine_spot).dot(travel) > 18.0
	if not _cine_valid or behind or (_cine_spot - car_pos).length_squared() > 90.0 * 90.0 or _cine_timer <= 0.0:
		var side := travel.cross(Vector3.UP)
		var s := 1.0 if randf() > 0.5 else -1.0
		var p := car_pos + travel * clampf(spd * 2.2, 18.0, 55.0) + side * s * randf_range(7.0, 14.0)
		if not car.in_tunnel:
			p.y = maxf(WorldData.ground_height(p.x, p.z), WorldData.water_level_at(p.x, p.z)) + randf_range(1.2, 4.0)
		else:
			p = car_pos + travel * 25.0 + Vector3.UP * 2.0
		_cine_spot = p
		_cine_valid = true
		_cine_timer = 9.0
	global_position = _cine_spot
	_rotate_toward(car_pos + Vector3.UP * 1.1 - global_position, dt * 8.0)
	var d := global_position.distance_to(car_pos)
	fov = lerpf(fov, clampf(1400.0 / maxf(8.0, d), 22.0, 60.0), dt * 2.0)
