class_name Winch
extends Node3D
## A winch every land vehicle carries (think Off The Road): tap to throw the hook at the nearest
## tree, rock, post or bit of hillside within REACH (front first, then behind), and the drum reels
## the cable in, dragging the vehicle out of the ditch. Tap again to unhook. The cable is a spring
## that only pulls: slack until it is shorter than the gap, then up to MAX_PULL times the
## vehicle's weight. Cars, traffic and loose rocks can be hooked too; they get pulled back.

const REACH := 35.0
const REEL := 1.6          # m/s of cable in
const MIN_LEN := 2.0
const MAX_PULL := 1.4      # times the vehicle's weight
const RAYS := 13

var car: Car
var attached := false
var anchor_body: Node3D          # what the hook is on (a static or a rigid body)
var anchor_local := Vector3.ZERO # hook point in that body's space
var mount_local := Vector3.ZERO  # where the cable leaves the vehicle (bumper, front or back)
var length := 0.0
var strain := 0.0                # 0..1, how hard it is pulling (HUD / sound)
var _cable: MeshInstance3D
var _hook: MeshInstance3D
var _last_pos := Vector3.ZERO


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.13)
	mat.roughness = 0.6
	mat.metallic = 0.6
	_cable = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	_cable.mesh = cm
	_cable.material_override = mat
	_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cable.top_level = true
	add_child(_cable)
	_hook = MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.12
	hm.height = 0.24
	hm.radial_segments = 8
	hm.rings = 4
	_hook.mesh = hm
	var hmat := mat.duplicate() as StandardMaterial3D
	hmat.albedo_color = Color(0.85, 0.2, 0.15)
	_hook.material_override = hmat
	_hook.top_level = true
	add_child(_hook)
	_cable.visible = false
	_hook.visible = false
	car.vehicle_changed.connect(func() -> void:
		if attached and car.morphing <= 0.0:
			release())


func available() -> bool:
	return not car.is_plane


## Throws the hook, or lets go. Returns a short message for the HUD.
func toggle() -> String:
	if attached:
		release()
		return "Winch unhooked"
	if not available():
		return ""
	if _attach():
		return "Winch hooked, %d m of cable. Reeling in" % roundi(length)
	return "Nothing to hook within %d m" % roundi(REACH)


func release() -> void:
	attached = false
	anchor_body = null
	strain = 0.0
	_cable.visible = false
	_hook.visible = false


func _attach() -> bool:
	var space := car.get_world_3d().direct_space_state
	var xf := car.global_transform
	var best := {}
	var best_d := INF
	var best_mount := Vector3.ZERO
	var h := clampf(car.size.y * 0.35, 0.5, 1.2)
	for side in [-1.0, 1.0]:   # front first, then the back
		var mount := Vector3(0, h, car.front_z if side < 0.0 else car.rear_z)
		var from := xf * mount
		var q := PhysicsRayQueryParameters3D.new()
		q.collision_mask = 1 | Car.LOOSE_LAYER | 2 | 4
		q.exclude = [car.get_rid()]
		q.hit_back_faces = false
		for k in RAYS:
			var a := lerpf(-1.2, 1.2, float(k) / float(RAYS - 1))
			for tilt in [0.12, -0.05, 0.35]:
				var dir := (xf.basis * Vector3(sin(a), tilt, side * cos(a))).normalized()
				q.from = from
				q.to = from + dir * REACH
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var d: float = from.distance_to(hit.position)
				# a straight-ahead anchor beats a slightly closer one off to the side
				var score := d * (1.0 + absf(a) * 0.35)
				if d > 1.5 and score < best_d:
					best_d = score
					best = hit
					best_mount = mount
		if not best.is_empty():
			break
	if best.is_empty():
		return false
	anchor_body = best.collider as Node3D
	if anchor_body == null:
		return false
	anchor_local = anchor_body.global_transform.affine_inverse() * (best.position as Vector3)
	mount_local = best_mount
	length = (xf * mount_local).distance_to(best.position)
	attached = true
	_last_pos = car.global_position
	_cable.visible = true
	_hook.visible = true
	return true


func anchor_point() -> Vector3:
	return anchor_body.global_transform * anchor_local


func _physics_process(dt: float) -> void:
	if not attached:
		return
	if not is_instance_valid(anchor_body) or not anchor_body.is_inside_tree():
		release()
		return
	# a respawn or fast travel moves the vehicle away: the hook comes off
	if car.global_position.distance_to(_last_pos) > 8.0:
		release()
		return
	_last_pos = car.global_position
	var a := anchor_point()
	var m := car.global_transform * mount_local
	var gap := a - m
	var d := gap.length()
	if d > REACH + 15.0:
		release()
		return
	length = maxf(MIN_LEN, minf(length, d + 0.5) - REEL * dt)
	strain = 0.0
	if d > length and d > 0.01:
		var dir := gap / d
		var limit := car.mass * 9.81 * MAX_PULL
		var vel := car.linear_velocity + car.angular_velocity.cross(m - (car.global_transform * car.center_of_mass))
		var other := Vector3.ZERO
		if anchor_body is RigidBody3D:
			other = (anchor_body as RigidBody3D).linear_velocity
		var stretch := d - length
		var f := clampf(stretch * car.mass * 30.0 - (vel - other).dot(dir) * car.mass * 2.0, 0.0, limit)
		strain = f / limit
		car.apply_force(dir * f, m - car.global_position)
		if anchor_body is RigidBody3D:
			var rb := anchor_body as RigidBody3D
			if rb.freeze and rb.has_meta("loose"):
				LooseProps.wake(rb)
			elif not rb.freeze:
				rb.apply_force(-dir * f, a - rb.global_position)


func _process(_dt: float) -> void:
	if not attached or not is_instance_valid(anchor_body):
		return
	var a := anchor_point()
	var m := car.global_transform * mount_local
	var d := a.distance_to(m)
	if d < 0.05:
		return
	var mid := (a + m) * 0.5
	var up := (a - m) / d
	var side := up.cross(Vector3.UP)
	if side.length() < 0.01:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var b := Basis(side, up, side.cross(up)) * Basis.from_scale(Vector3(1.0, d, 1.0))
	_cable.global_transform = Transform3D(b, mid)
	_hook.global_position = a
