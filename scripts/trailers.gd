class_name Trailers
extends Node3D
## Semi-trailers parked along the island's roads, and hitching them to a tractor cab. A cab
## (VehicleCatalog "hitch": its fifth wheel) backs up until the hitch is under a trailer's kingpin,
## then the HITCH button couples them with a joint that lets the trailer swing and tip a little.
## Unhitching leaves the trailer standing on its legs where it is.

const LIST := [
	{"id": "trailer_box", "name": "Box trailer", "mass": 6500.0, "kingpin": [0.0, 1.01, -3.92]},
	{"id": "trailer_curtain", "name": "Curtain trailer", "mass": 6000.0, "kingpin": [0.0, 1.01, -3.54]},
	{"id": "trailer_logs", "name": "Log trailer", "mass": 9000.0, "kingpin": [0.0, 1.01, -3.6]},
	{"id": "trailer_tank", "name": "Tank trailer", "mass": 7000.0, "kingpin": [0.0, 0.96, -2.36]},
]
const COPIES := 2          # of each trailer around the island
const REACH := 2.2         # how close hitch and kingpin must be to couple (m)
const SEED := 20261208

var game: Game
var car: Car
var trailers: Array[Trailer] = []
var hitched: Trailer
var _joint: Generic6DOFJoint3D
var _cam_scale := 1.0


func setup(g: Game) -> int:
	game = g
	car = g.car
	var have := []
	for t in LIST:
		if ResourceLoader.exists("res://vehicles/%s.glb" % t.id):
			have.append(t)
	if have.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var spots := _spots(rng, have.size() * COPIES)
	for i in spots.size():
		var t := Trailer.new()
		t.name = "Trailer%d" % i
		t.setup(have[i % have.size()])
		add_child(t)
		var sp: Array = spots[i]
		t.global_transform = Transform3D(Basis.looking_at(sp[1], Vector3.UP), sp[0])
		trailers.append(t)
	car.vehicle_changed.connect(func() -> void:
		if hitched != null:
			unhitch(false))
	return trailers.size()


## Places beside straight, flat bits of road, well apart: [position, forward].
func _spots(rng: RandomNumberGenerator, n: int) -> Array:
	var out := []
	var space := get_world_3d().direct_space_state
	var tries := 0
	while out.size() < n and tries < 4000 and not WorldData.roads.is_empty():
		tries += 1
		var r: Dictionary = WorldData.roads[rng.randi() % WorldData.roads.size()]
		var p: PackedVector3Array = r.p
		if p.size() < 8:
			continue
		var i := rng.randi_range(3, p.size() - 4)
		if (r.span as PackedByteArray)[i - 3] != 0 or (r.span as PackedByteArray)[i + 3] != 0:
			continue
		var a := p[i - 3]
		var b := p[i + 3]
		var f := Vector3(b.x - a.x, 0, b.z - a.z)
		if f.length() < 4.0 or absf(b.y - a.y) > f.length() * 0.06:
			continue
		f = f.normalized()
		var d: Vector2 = (r.dir as PackedVector2Array)[i]
		if Vector2(f.x, f.z).dot(d.normalized()) < 0.97:
			continue   # bendy here
		var side := f.cross(Vector3.UP).normalized()
		var pos := p[i] + side * (float(r.half_width) + 3.4)
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 30.0, pos + Vector3.DOWN * 30.0, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.96 or absf((hit.position as Vector3).y - p[i].y) > 1.5:
			continue
		pos = hit.position
		var ok := true
		for o in out:
			if (o[0] as Vector3).distance_to(pos) < 220.0:
				ok = false
				break
		if ok:
			out.append([pos + Vector3.UP * 0.15, f])
	return out


func can_hitch() -> bool:
	return car.spec.has("hitch")


## A cab's fifth wheel takes semi-trailers; a tow truck's lift takes cars.
func _fits(t: Trailer) -> bool:
	return String(t.spec.get("kind", "semi")) == String(car.spec.get("hitch_kind", "semi"))


## Adds a towable thing placed by someone else (a broken-down car for a tow job).
func add(t: Trailer) -> void:
	if t.get_parent() == null:
		add_child(t)
	trailers.append(t)


func remove(t: Trailer) -> void:
	if hitched == t:
		unhitch()
	trailers.erase(t)
	t.queue_free()


func hitch_point() -> Vector3:
	var h: Array = car.spec.hitch
	return car.global_transform * Vector3(h[0], h[1], h[2])


## The parked trailer whose kingpin is closest to the cab's hitch, and how far: [trailer, m].
func nearest() -> Array:
	if not can_hitch():
		return [null, INF]
	var hp := hitch_point()
	var best: Trailer = null
	var bd := INF
	for t in trailers:
		if t == hitched or not _fits(t):
			continue
		var d := Vector2((t.global_transform * t.kingpin).x - hp.x, (t.global_transform * t.kingpin).z - hp.z).length()
		if d < bd:
			bd = d
			best = t
	return [best, bd]


## For the HUD: show the HITCH button?
func button_visible() -> bool:
	return hitched != null or (can_hitch() and float(nearest()[1]) < 25.0)


## HITCH tapped: couple or uncouple. Returns a message for the HUD.
func toggle() -> String:
	if hitched != null:
		var nm: String = hitched.spec.name
		unhitch()
		return nm + " unhitched"
	if not can_hitch():
		return "Only tractor cabs and tow trucks can hitch up"
	var nr := nearest()
	var t: Trailer = nr[0]
	if t == null:
		return "Nothing to hitch nearby"
	if car.speed_kmh() > 8.0:
		return "Slow down to hitch up"
	if float(nr[1]) > REACH:
		return ("Back up to its front bumper: %.1f m to go" if String(t.spec.get("kind", "semi")) == "tow" else "Back up under the trailer: %.1f m to go") % float(nr[1])
	var fa := -car.global_basis.z
	var fb := -t.global_basis.z
	if Vector2(fa.x, fa.z).normalized().dot(Vector2(fb.x, fb.z).normalized()) < 0.8:
		return "Line up straighter with it"
	_couple(t)
	return t.spec.name + " hitched"


func _couple(t: Trailer) -> void:
	t.wake()
	# slide the trailer the last bit so the kingpin sits on the fifth wheel
	var hp := hitch_point()
	var kp := t.global_transform * t.kingpin
	t.global_position += hp - kp
	t.linear_velocity = car.linear_velocity
	t.angular_velocity = Vector3.ZERO
	t.hitched_to = car
	t.add_collision_exception_with(car)
	car.add_collision_exception_with(t)
	_joint = Generic6DOFJoint3D.new()
	add_child(_joint)
	_joint.global_transform = Transform3D(car.global_basis, hp)
	for ax in ["x", "y", "z"]:
		_joint.set("linear_limit_%s/enabled" % ax, true)
		_joint.set("linear_limit_%s/upper_distance" % ax, 0.0)
		_joint.set("linear_limit_%s/lower_distance" % ax, 0.0)
	_joint.set("angular_limit_x/enabled", true)
	_joint.set("angular_limit_x/upper_angle", deg_to_rad(14.0))
	_joint.set("angular_limit_x/lower_angle", deg_to_rad(-14.0))
	_joint.set("angular_limit_y/enabled", true)
	_joint.set("angular_limit_y/upper_angle", deg_to_rad(88.0))
	_joint.set("angular_limit_y/lower_angle", deg_to_rad(-88.0))
	_joint.set("angular_limit_z/enabled", true)
	_joint.set("angular_limit_z/upper_angle", deg_to_rad(10.0))
	_joint.set("angular_limit_z/lower_angle", deg_to_rad(-10.0))
	_joint.node_a = car.get_path()
	_joint.node_b = t.get_path()
	hitched = t
	_cam_scale = car.cam_scale
	car.cam_scale = minf(car.cam_scale * 1.7, 3.6)


func unhitch(restore_cam := true) -> void:
	if _joint != null:
		_joint.queue_free()
		_joint = null
	if hitched != null:
		var t := hitched
		hitched = null
		t.park()
		t.remove_collision_exception_with(car)
		car.remove_collision_exception_with(t)
		if restore_cam:
			car.cam_scale = _cam_scale


func _physics_process(_dt: float) -> void:
	if hitched == null:
		return
	# a respawn, fast travel or a jack-knife past the limits: let go
	var hp := hitch_point()
	if hp.distance_to(hitched.global_transform * hitched.kingpin) > 3.0:
		unhitch()
