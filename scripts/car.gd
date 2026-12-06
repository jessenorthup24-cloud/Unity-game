class_name Car
extends RigidBody3D
## Raycast-suspension vehicle tuned for weight: soft springs with bump and rebound damping, a
## slip-angle tire model with load sensitivity and a friction circle per surface, FWD/RWD/AWD
## drivetrains, a power-limited engine, brake bias, anti-roll bars and a body that leans and
## dives on its springs. Crashes dent and scrape the body, break lamps and knock off bumpers
## and wheels (see CarDamage). Forward is -Z.
## Motorcycles drive on four rays on a narrow track, keep themselves upright and lean their
## model (and rider) into the bends.
## Planes taxi on their landing gear (four rays, no drive to the wheels) and fly with an arcade
## model: thrust and drag, lift that fades below the stall speed, steering that banks, and a flight
## path that follows the nose. A ceiling and the world edge turn them back (see _plane_physics).

signal landed(air_time: float)
signal impact(strength: float)
signal vehicle_changed
signal wrecked(what: String)

const CLASSIC_MOUNTS := [Vector3(-0.86, 0.86, -1.36), Vector3(0.86, 0.86, -1.36), Vector3(-0.86, 0.86, 1.3), Vector3(0.86, 0.86, 1.3)]
const GRIP := [1.02, 0.76, 0.79, 0.64, 0.7, 0.53, 0.18, 0.86, 0.9, 0.97, 0.55]
const DRAG := [0.15, 0.5, 0.6, 2.2, 0.9, 1.4, 0.15, 0.15, 0.15, 0.15, 0.15]
const LOOSE := [false, true, true, true, true, true, false, true, false, false, false]
const GEAR_TOP := [0.0, 9.0, 17.0, 26.0, 35.0, 99.0]
const SPRING_PER_KG := 18.0
const STATIC_SAG := 9.81 / 4.0 / SPRING_PER_KG
const LOOSE_LAYER := 8

var rest_length := 0.5
var spring_k := 24000.0
var damper := 2500.0
var anti_roll := 7000.0
var max_steer := 34.0
var engine_force := 7500.0
var brake_force := 13500.0
var top_speed := 45.0
var reverse_top := 10.0
var grip_road := 1.0
var grip_off := 1.0
var front_share := 0.4

# the current vehicle
var spec: Dictionary = {}
var is_bike := false
var is_plane := false
var edge_turn := false     # planes: the autopilot is turning back from the world edge
var _steer_front := 1.0    # how much the front and rear rows steer (planes with a tail wheel steer at the back)
var _steer_rear := 0.0
var _edge_msg := 0.0
static var _ceiling := -1.0
var mounts: Array[Vector3] = []
var radius := PackedFloat32Array([0.44, 0.44, 0.44, 0.44])
var size := Vector3(1.9, 1.9, 4.6)     # model bounds
var front_z := -2.3
var rear_z := 2.3
var exhaust_pos := Vector3(0.5, 0.55, 2.3)
var hood_pos := Vector3(0, 1.72, -0.45)
var engine_pos := Vector3(0, 1.1, -1.5)   # where a damaged engine smokes from
var cam_scale := 1.0
var lean := 0.0

# inputs (set by the HUD)
var throttle_in := 0.0
var brake_in := 0.0
var steer_in := 0.0
var handbrake_in := false
## Traction + stability control (a setting). Off: the engine's full power goes to the tires, so
## strong cars spin them up, light the tail and need catching.
var traction_control := true
var tc_active := 0.0       # >0 while the system is cutting power or catching a slide (HUD lamp)
var _drift_hold := 0.0     # stability control waits a moment after the DRIFT button
var light_mode := 0   # 0 auto, 1 on, 2 off
# drivetrain and extras (switched from the HUD)
var four_wd := false       # drive to all four wheels (resets to the vehicle's own layout on a change)
var diff_lock := false     # locked: both wheels on an axle turn together (open: a lifted wheel spins)
var park_brake := false    # holds every wheel; the HUD lets it off when you press GAS
var nos_on := false        # nitrous switched on: burns while GAS is held, until the bottle is empty
var nos_left := 1.0        # bottle, 0..1; refills slowly while off
var nos_active := false
var pitch_in := 0.0        # planes: yoke pitch, -1..1 (+ = nose up); 0 leaves it to UP/DOWN
## Fuel, 0..1, shared by every vehicle and saved. A full tank is about TANK_SECONDS of normal
## driving; flat out burns it nearly twice as fast, idling hardly at all. Empty: the engine stops.
static var fuel := -1.0
const TANK_SECONDS := 600.0
const NOS_SECONDS := 5.0
const NOS_REFILL := 45.0
var _trac := [0.0, 0.0, 0.0, 0.0]   # grip each wheel had last step (open differential)
var _fuel_save := 0.0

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
var scraping := 0.0       # body sliding on something (sparks, grinding)
var scrape_point := Vector3.ZERO
var wreck_timer := 0.0    # bikes: rider lost balance after a big hit
var misfiring := false    # a damaged engine cutting out for a moment

var _steer_smooth := 0.0
var _exposure := 1.0
var _exposure_cur := 1.0
var _tunnel_timer := 0.0
var _spin := [0.0, 0.0, 0.0, 0.0]
var _last_comp := [0.0, 0.0, 0.0, 0.0]
var _had_contact := [false, false, false, false]
var morphing := 0.0        # seconds left of a mid-drive vehicle switch (see morph_to)
var _grace := 0.0          # seconds after a spawn, swap, flip or respawn: no crash damage from the drop
var _susp_len := [0.5, 0.5, 0.5, 0.5]
var _shift_timer := 0.0
var _was_air := false
var _last_vel := Vector3.ZERO
var _surf_cache := {}
var _prev_lin := Vector3.ZERO
var _prev_ang := Vector3.ZERO
var _hits: Array = []        # [global pos, dir the car was pushed, strength] from the last step
var _scrapes: Array = []     # [global pos, sliding speed]
var _acc_f := Vector3.ZERO   # smoothed local acceleration (body sway)
var _sway := Vector2.ZERO    # pitch, roll
var _sway_v := Vector2.ZERO
var _misfire := 0.0

var model: Node3D
var body_node: Node3D        # the sprung body: leans and dives (wheels stay on the ground)
var vis_wheels: Array = []   # {pivot, spin, mounts, steer, flip}
var shapes: Array[Node] = []
var paint_mats: Array[ShaderMaterial] = []
var light_mats: Array[ShaderMaterial] = []
var mat_head: ShaderMaterial
var mat_tail: ShaderMaterial
var beams: Node3D            # one beam mesh per headlamp (meta "side")
var head_light: SpotLight3D
var damage: CarDamage
var ray := PhysicsRayQueryParameters3D.new()
var _mass_k := 1.0
var _mat_cache := {}
var _sway_pivot := Vector3(0, 0.45, 0)
var _damage_meshes: Array[MeshInstance3D] = []
var _albedo_damage := false


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | LOOSE_LAYER | 16   # 16: light loose props (see LooseProps)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	# no blanket damping: drag, rolling resistance and tire forces do that job
	linear_damp = 0.0
	angular_damp = 0.12
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	traction_control = Settings.get_v("tc")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.04
	physics_material_override = pm
	ray.collision_mask = 1 | LOOSE_LAYER
	ray.hit_back_faces = true
	ray.exclude = [get_rid()]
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
		var vid: String = Settings.get_v("vehicle")
		set_vehicle(VehicleCatalog.get_spec(vid if Wallet.owns(vid) else Wallet.START_VEHICLE))


## Swaps the vehicle in place (same node, so everything holding a reference keeps working).
## Also how a vehicle gets repaired: it is rebuilt from scratch.
func set_vehicle(s: Dictionary) -> void:
	if s.kind != "classic" and not ResourceLoader.exists("res://vehicles/%s.glb" % s.id):
		s = VehicleCatalog.LIST[0]
	spec = s
	is_bike = s.kind == "bike"
	is_plane = s.kind == "plane"
	edge_turn = false
	four_wd = String(s.get("drive", "awd")) == "awd"
	diff_lock = false
	nos_on = false
	pitch_in = 0.0
	_steer_front = 1.0
	_steer_rear = 0.0
	if model != null:
		model.queue_free()
	if damage != null:
		damage.queue_free()
		damage = null
	for c in shapes:
		c.queue_free()
	shapes.clear()
	vis_wheels.clear()
	paint_mats.clear()
	light_mats.clear()
	_mat_cache.clear()
	_damage_meshes.clear()
	mat_head = null
	mat_tail = null
	lean = 0.0
	wreck_timer = 0.0
	mass = s.mass
	_mass_k = mass / 1350.0
	spring_k = mass * SPRING_PER_KG * s.soft
	damper = mass * 1.9 * sqrt(s.soft)
	anti_roll = mass * float(s.get("roll", 9.0 if is_bike else 5.2))
	rest_length = s.susp
	engine_force = mass * s.accel * 0.84
	brake_force = mass * 10.5
	top_speed = s.top
	reverse_top = minf(11.0, s.top * 0.25)
	max_steer = s.steer
	grip_road = s.grip
	grip_off = s.offroad
	_apply_drive()
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	body_node = Node3D.new()
	body_node.name = "Body"
	model.add_child(body_node)
	beams = Node3D.new()
	beams.name = "Beams"
	beams.visible = false
	body_node.add_child(beams)
	if s.kind == "classic":
		_build_classic()
	else:
		_build_model("res://vehicles/%s.glb" % s.id)
	var sag: float = STATIC_SAG / float(s.soft)
	_susp_len.fill(rest_length - sag)
	_sway_pivot = Vector3(0, radius[0], (mounts[0].z + mounts[2].z) * 0.5)
	_sway = Vector2.ZERO
	_sway_v = Vector2.ZERO
	damage = CarDamage.new()
	damage.name = "Damage"
	add_child(damage)
	damage.setup(self, _damage_meshes, _albedo_damage)
	_grace = 2.0
	vehicle_changed.emit()


## Switches to another vehicle on the move: same spot, heading and speed. The old body spins and
## shrinks away inside a flash while the new one grows in with a little overshoot, and the
## suspension gives a small hop so a bigger vehicle never starts inside the ground.
func morph_to(s: Dictionary) -> void:
	var xf := global_transform
	var lv := linear_velocity
	var av := angular_velocity
	var up := xf.basis.y.normalized()
	var old := model
	model = null           # set_vehicle would free it; it plays its way out below instead
	morphing = 0.6         # set first: vehicle_changed fires inside set_vehicle (no engine-start sound)
	set_vehicle(s)
	global_transform = Transform3D(xf.basis, xf.origin + Vector3.UP * 0.35)
	linear_velocity = lv + Vector3.UP * (1.6 if wheels_down > 0 else 0.0)
	angular_velocity = up * av.dot(up)   # keep the yaw, drop any roll or pitch wobble
	_grace = maxf(_grace, 2.5)
	if old != null:
		var spin := 0.9 if randf() < 0.5 else -0.9
		var t1 := old.create_tween().set_parallel()
		t1.tween_property(old, "scale", Vector3.ONE * 0.02, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t1.tween_property(old, "rotation:y", old.rotation.y + spin, 0.28)
		t1.chain().tween_callback(old.queue_free)
	model.scale = Vector3.ONE * 0.02
	var t2 := model.create_tween()
	t2.tween_interval(0.12)
	t2.tween_property(model, "scale", Vector3.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_morph_flash()


## A bright shell and two rings that burst outward and fade, centered on the body.
func _morph_flash() -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(0, 1.0, 0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.albedo_color = Color(0.7, 0.88, 1.0, 0.5)
	var shell := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	shell.mesh = sm
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.scale = Vector3(1.2, 0.8, 2.2)
	root.add_child(shell)
	var ring_mat := mat.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = Color(1.0, 0.8, 0.35, 1.0)
	var rings: Array[MeshInstance3D] = []
	for k in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.92
		tm.outer_radius = 1.0
		tm.rings = 32
		tm.ring_segments = 4
		ring.mesh = tm
		ring.material_override = ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = -0.6 + k * 1.0
		ring.scale = Vector3.ONE * 1.5
		root.add_child(ring)
		rings.append(ring)
	var t := root.create_tween().set_parallel()
	t.tween_property(shell, "scale", Vector3(2.6, 1.7, 3.8), 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.32).set_ease(Tween.EASE_OUT)
	for k in rings.size():
		t.tween_property(rings[k], "scale", Vector3.ONE * (5.5 + k * 1.5), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(k * 0.06)
	t.tween_property(ring_mat, "albedo_color:a", 0.0, 0.5).set_delay(0.08)
	t.chain().tween_callback(root.queue_free)


## Whether this vehicle has a 2WD/4WD switch and a differential lock (not bikes or planes).
func has_drivetrain() -> bool:
	return not is_bike and not is_plane


func _apply_drive() -> void:
	if four_wd:
		front_share = 0.4
	else:
		front_share = 1.0 if String(spec.get("drive", "awd")) == "fwd" else 0.0


func set_four_wd(on: bool) -> void:
	four_wd = on
	_apply_drive()


static func load_fuel() -> float:
	if fuel < 0.0:
		fuel = clampf(float(Settings._c().get_value("state", "fuel", 1.0)), 0.0, 1.0)
	return fuel


static func add_fuel(amount: float) -> void:
	load_fuel()
	fuel = clampf(fuel + amount, 0.0, 1.0)
	Settings._c().set_value("state", "fuel", fuel)


func repair() -> void:
	var xf := global_transform
	var lv := linear_velocity
	var av := angular_velocity
	set_vehicle(spec)
	global_transform = xf
	linear_velocity = lv
	angular_velocity = av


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
	center_of_mass = Vector3(0, 0.6, -0.08)
	_add_box(Vector3(1.9, 0.72, 4.3), Vector3(0, 0.98, 0))
	_add_box(Vector3(1.7, 0.66, 2.5), Vector3(0, 1.62, 0.75))
	var paint: ShaderMaterial = load("res://materials/car_paint.tres").duplicate()
	var glass: ShaderMaterial = load("res://materials/car_glass.tres").duplicate()
	paint_mats.assign([paint, glass])
	mat_head = load("res://materials/car_head.tres").duplicate()
	mat_tail = load("res://materials/car_tail.tres").duplicate()
	var b := _mesh("car_body", paint, body_node)
	var g := _mesh("car_glass", glass, body_node)
	var h := _mesh("car_head", mat_head, body_node, false)
	var t := _mesh("car_tail", mat_tail, body_node, false)
	h.set_meta("light", true)
	t.set_meta("light", true)
	_damage_meshes.assign([b, g, h, t])
	_albedo_damage = true
	# split the beam cone mesh into one per headlamp so each can go dark on its own
	var bm: Mesh = load("res://world/meshes/car_beams.res")
	var arr := bm.surface_get_arrays(0)
	for side in [-1.0, 1.0]:
		var mesh := _filter_side(arr, side)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = load("res://materials/car_beams.tres")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("side", side)
		beams.add_child(mi)
	var wheel_mesh: Mesh = load("res://world/meshes/car_wheel.res")
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = mounts[i] - Vector3(0, rest_length, 0)
		model.add_child(pivot)
		var spin := MeshInstance3D.new()
		spin.mesh = wheel_mesh
		spin.material_override = load("res://materials/world.tres")
		pivot.add_child(spin)
		vis_wheels.append({"pivot": pivot, "spin": spin, "mounts": [i], "steer": i < 2, "flip": mounts[i].x > 0.0, "r": 0.44, "w": 0.3})
	size = Vector3(1.9, 1.95, 4.6)
	front_z = -2.3
	rear_z = 2.3
	exhaust_pos = Vector3(0.5, 0.55, 2.3)
	hood_pos = Vector3(0, 1.72, -0.45)
	engine_pos = Vector3(0, 1.15, -1.55)
	cam_scale = 1.0
	head_light.position = Vector3(0, 1.05, -2.3)


## The triangles of a (non-indexed) mesh on one side of x = 0.
static func _filter_side(arr: Array, side: float) -> ArrayMesh:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx = arr[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	var tri_n: int = (idx as PackedInt32Array).size() / 3 if idx != null else v.size() / 3
	for t in tri_n:
		var a: int = idx[t * 3] if idx != null else t * 3
		var b: int = idx[t * 3 + 1] if idx != null else t * 3 + 1
		var c: int = idx[t * 3 + 2] if idx != null else t * 3 + 2
		if (v[a].x + v[b].x + v[c].x) * side > 0.0:
			keep.append_array([a, b, c])
	if keep.is_empty():
		return null
	var out := arr.duplicate()
	out[Mesh.ARRAY_INDEX] = keep
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m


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
		# some models are posed with the front wheels turned: straighten the meshes so they spin
		# true about the axle instead of wobbling like a bent rim
		var yaw := _wheel_yaw(w.mesh)
		var wmesh: Mesh = _turned(w, yaw)
		var fmesh: Mesh = _turned(fix, yaw) if fix != null else null
		var wa := wmesh.get_aabb()
		found.append({"node": w, "fix": fix, "mesh": wmesh, "fix_mesh": fmesh, "pos": w.position,
			"r": wa.size.y * 0.5, "w": wa.size.x})
	found.sort_custom(func(a, b) -> bool: return a.pos.z < b.pos.z)
	var model_body := body.duplicate() as MeshInstance3D
	model_body.transform = Transform3D.IDENTITY
	# the wheels are children of Body in the glb: drop the copies, they get their own steering pivots
	for c in model_body.get_children():
		model_body.remove_child(c)
		c.free()
	body_node.add_child(model_body)
	_apply_materials(model_body)
	_damage_meshes.assign([model_body])
	_albedo_damage = false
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
	elif is_plane:
		# the gear is part of the body mesh: two rows of contacts, front and rear. A single wheel
		# (nose or tail) gets two rays close together. The single wheel is the one that steers.
		var g: Array = spec.gear
		var wr := 0.3
		for row in 2:
			var z: float = g[row * 2]
			var hx: float = maxf(0.3, float(g[row * 2 + 1]))
			for k in 2:
				mounts.append(Vector3(-hx if k == 0 else hx, wr + rest_length - sag, z))
				radius.append(wr)
		if float(g[1]) > float(g[3]):
			_steer_front = 0.0     # tail-dragger: mains in front, the tail wheel steers
			_steer_rear = -1.0
	else:
		# group by axle: front-most pair steers, the rest drive
		var front: Array = [found[0], found[1]]
		var rear: Array = [found[found.size() - 2], found[found.size() - 1]]
		# six-wheelers: the rear "axle" sits between the two rear axles (a bogie)
		var rear_z := 0.0
		for k in range(2, found.size()):
			rear_z += float(found[k].pos.z)
		rear_z /= float(maxi(1, found.size() - 2))
		for axle in [front, rear]:
			axle.sort_custom(func(a, b) -> bool: return a.pos.x < b.pos.x)
			var hx: float = (absf(axle[0].pos.x) + absf(axle[1].pos.x)) * 0.5
			var z: float = (axle[0].pos.z + axle[1].pos.z) * 0.5 if axle == front else rear_z
			for k in 2:
				var wd: Dictionary = axle[k]
				mounts.append(Vector3(-hx if k == 0 else hx, wd.pos.y + rest_length - sag, z))
				radius.append(wd.r)
		for i in found.size():
			var wd: Dictionary = found[i]
			var best := 0
			var bd := 1e9
			for m in 4:
				var d: float = Vector2(mounts[m].x - wd.pos.x, (mounts[m].z if m < 2 else (wd.pos.z if i >= 2 else mounts[m].z)) - wd.pos.z).length()
				if d < bd:
					bd = d
					best = m
			_add_wheel_visual(wd, [best], best < 2)
	# body collision: convex hull of the body, nudged up off the ground
	var cs := CollisionShape3D.new()
	cs.shape = body.mesh.create_convex_shape(true, true)
	var floor_y: float = 0.25 if is_plane else float(spec.get("hull_floor", 0.0))
	if floor_y > 0.0:
		# planes (landing gear) and big rigs (mud flaps, trailer legs) have body parts down near
		# the road: flatten the bottom of the hull so they roll on their wheel rays, not drag
		var pts := (cs.shape as ConvexPolygonShape3D).points
		for k in pts.size():
			pts[k].y = maxf(pts[k].y, floor_y)
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		cs.shape = hull
	if spec.has("hitch"):
		# tractor cab: the hull stops in front of the fifth wheel, and a low box covers the chassis
		# behind it, so a trailer's front can swing over it
		var hz: float = spec.hitch[2]
		var hy: float = spec.hitch[1]
		var front_pts := PackedVector3Array()
		for p in (cs.shape as ConvexPolygonShape3D).points:
			if p.z < hz - 1.3:
				front_pts.append(p)
		if front_pts.size() >= 4:
			var fh := ConvexPolygonShape3D.new()
			fh.points = front_pts
			cs.shape = fh
			var rear := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			var z0 := hz - 1.3
			bx.size = Vector3(size.x * 0.8, maxf(0.15, hy - 0.3 - floor_y), maxf(0.5, rear_z - z0))
			rear.shape = bx
			rear.position = Vector3(0, floor_y + bx.size.y * 0.5, (z0 + rear_z) * 0.5)
			add_child(rear)
			shapes.append(rear)
	add_child(cs)
	shapes.append(cs)
	var r0: float = radius[0]
	var zc := (mounts[0].z + mounts[2].z) * 0.5
	# centre of mass about a quarter of the way up the body: tall vans and trucks lean and can tip
	center_of_mass = Vector3(0, clampf(aabb.position.y + aabb.size.y * 0.27, r0 + 0.05, 0.98), zc)
	if is_bike:
		center_of_mass.y = r0 + 0.1
	if is_plane:
		center_of_mass.y = clampf(aabb.size.y * 0.3, 0.6, 1.2)
	if spec.has("com_y"):
		center_of_mass.y = spec.com_y
	# lamps, beams, exhaust, cameras
	var lamps := _find_headlamps(body, aabb)
	var hy: float = lamps[0].y if lamps.size() > 0 else aabb.size.y * 0.45
	head_light.position = Vector3(0, hy, front_z - 0.05)
	_build_beams(lamps)
	exhaust_pos = Vector3(0.15 if is_bike else size.x * 0.25, r0 * (1.1 if is_bike else 0.9), rear_z - (0.25 if is_bike else 0.02))
	hood_pos = Vector3(0, aabb.end.y - 0.12, front_z * 0.15) if not is_bike else Vector3(0, 1.55, -0.15)
	engine_pos = Vector3(0, aabb.position.y + aabb.size.y * 0.5, front_z * 0.62) if not is_bike else Vector3(0, r0 * 1.4, 0.0)
	# long rigs and planes get the camera further back so it clears the trailer or the tail
	cam_scale = clampf(maxf(size.z / 4.6, size.y / 1.9), 0.85, 2.4 if size.z > 9.0 else 1.6) if not is_bike else 0.72
	_add_rider()
	inst.free()


static var _straight := {}   # mesh instance id -> [yaw, straightened mesh]


## How far a wheel mesh is turned about the vertical, in radians: the direction its axle (the
## thin way through a tire) points, measured from X. Zero for a straight wheel.
static func _wheel_yaw(mesh: Mesh) -> float:
	var verts := PackedVector3Array()
	for si in mesh.get_surface_count():
		verts.append_array(mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	if verts.size() < 12:
		return 0.0
	var mean := Vector3.ZERO
	for v in verts:
		mean += v
	mean /= float(verts.size())
	var cxx := 0.0
	var czz := 0.0
	var cxz := 0.0
	for v in verts:
		var d := v - mean
		cxx += d.x * d.x
		czz += d.z * d.z
		cxz += d.x * d.z
	# the axle is the direction of least spread in the ground plane
	var a := 0.5 * (atan2(cxz, 0.5 * (cxx - czz)) + PI)
	if a > PI * 0.5:
		a -= PI
	if absf(a) < deg_to_rad(3.0) or absf(a) > deg_to_rad(50.0):
		return 0.0
	return a


## A copy of a wheel part's mesh turned by yaw about the wheel centre, with its materials.
static func _turned(mi: MeshInstance3D, yaw: float) -> Mesh:
	if absf(yaw) < 0.0001:
		return mi.mesh
	var key := "%d:%.4f" % [mi.mesh.get_instance_id(), yaw]
	if _straight.has(key):
		return _straight[key]
	var b := Basis(Vector3.UP, yaw)
	var out := ArrayMesh.new()
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in vs.size():
			vs[k] = b * vs[k]
		arr[Mesh.ARRAY_VERTEX] = vs
		if arr[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for k in ns.size():
				ns[k] = b * ns[k]
			arr[Mesh.ARRAY_NORMAL] = ns
		if arr[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
			for k in range(0, ts.size() - 3, 4):
				var t := b * Vector3(ts[k], ts[k + 1], ts[k + 2])
				ts[k] = t.x
				ts[k + 1] = t.y
				ts[k + 2] = t.z
			arr[Mesh.ARRAY_TANGENT] = ts
		out.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(si), arr)
		out.surface_set_material(si, mi.get_active_material(si))
	_straight[key] = out
	return out


func _add_wheel_visual(wd: Dictionary, ms: Array, steer: bool) -> void:
	var pivot := Node3D.new()
	pivot.position = wd.pos
	model.add_child(pivot)
	var spin := MeshInstance3D.new()
	spin.name = (wd.node as Node).name
	spin.mesh = wd.mesh
	pivot.add_child(spin)
	_apply_materials(spin)
	if wd.fix != null:
		var fix := MeshInstance3D.new()
		fix.name = (wd.fix as Node).name
		fix.mesh = wd.fix_mesh
		pivot.add_child(fix)
		_apply_materials(fix)
	vis_wheels.append({"pivot": pivot, "spin": spin, "mounts": ms, "steer": steer, "flip": false, "base": wd.pos, "r": wd.r, "w": wd.w})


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
	for o3 in lamps:
		var o: Vector3 = o3
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color(1.0, 0.94, 0.82))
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
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = load("res://materials/car_beams.tres")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("side", side)
		beams.add_child(mi)


func _add_rider() -> void:
	var path := "res://vehicles/rider_%s.glb" % spec.id
	if not ResourceLoader.exists(path):
		return
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var copy := m.duplicate() as MeshInstance3D
		copy.transform = m.global_transform if m.is_inside_tree() else _accum(m, inst)
		body_node.add_child(copy)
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
	wreck_timer = 0.0
	_grace = 2.0
	_had_contact.fill(false)
	_last_vel = Vector3.ZERO
	_prev_lin = Vector3.ZERO
	_prev_ang = Vector3.ZERO
	_hits.clear()
	_scrapes.clear()
	_acc_f = Vector3.ZERO


func _surface_of(hit: Dictionary) -> int:
	var col = hit.collider
	if col == null:
		return WorldData.S.CONCRETE
	if col.has_meta("terrain"):
		var p: Vector3 = hit.position
		return WorldData.surface_at(p.x, p.z, p.y, hit.normal.y)
	var id: int = col.get_instance_id()
	if not _surf_cache.has(id):
		_surf_cache[id] = WorldData.surface_from_name(col.get_meta("surface", "Rock" if col is RigidBody3D else "Concrete"))
	return _surf_cache[id]


func _point_velocity(p: Vector3) -> Vector3:
	var com := global_transform * center_of_mass
	return linear_velocity + angular_velocity.cross(p - com)


## Engine output after damage: full power until the engine is hurt, then weaker, misfiring and dead.
## Stability control: when the car rotates more than the steering asks for (the tail stepping
## out) it brakes the slide back into line and backs the throttle off. Returns how much of the
## throttle to take away (0..1).
func _stability(dt: float, steer_angle: float, abs_speed: float) -> float:
	if _drift_hold > 0.0 or wheels_down < 3 or abs_speed < 4.0 or speed < 0.0 or is_bike or is_plane or wreck_timer > 0.0:
		return 0.0
	var up := global_basis.y
	var right := global_basis.x
	var wb := maxf(1.5, absf(mounts[0].z - mounts[2].z))
	var loose: bool = LOOSE[main_surface]
	var mu_est: float = GRIP[main_surface] * (grip_off if loose else grip_road)
	# the yaw rate the front wheels ask for, no more than the tires can hold at this speed
	var r_lim := 0.95 * 9.81 * mu_est / abs_speed
	var r_want := clampf(-speed * tan(steer_angle) / wb, -r_lim, r_lim)
	var r := angular_velocity.dot(up)
	var over := 0.0
	if absf(r) > 0.05 and (signf(r) != signf(r_want) or absf(r_want) < 0.02):
		over = absf(r) - 0.06                     # rotating against (or without) the steering
	elif absf(r) > absf(r_want):
		over = absf(r) - absf(r_want) - 0.06      # rotating faster than the steering asks
	# and the slide itself: how far the car points away from where it is going
	var beta := atan2(linear_velocity.dot(right), maxf(absf(speed), 0.1))
	var beta_ok := deg_to_rad(12.0 if loose else 7.0)
	var slide := maxf(0.0, absf(beta) - beta_ok)
	if over <= 0.0 and slide <= 0.0:
		return 0.0
	tc_active = 0.3
	# yaw back toward what the driver asked for, and turn the nose into the slide
	var fix := (r_want - r) * clampf(over * 3.0 + slide * 4.0, 0.0, 1.0) * 7.0
	fix += -signf(beta) * slide * 3.0
	angular_velocity += up * clampf(fix * dt, -0.12, 0.12)
	# the wheel braking that does it scrubs a little speed
	apply_central_force(-linear_velocity.normalized() * mass * clampf(over + slide, 0.0, 0.6) * 2.5)
	return clampf((over + slide) * 2.5, 0.0, 0.85)


func engine_power() -> float:
	if load_fuel() <= 0.0:
		return 0.0
	if damage == null:
		return 1.0
	var e := damage.engine
	if e <= 0.0:
		return 0.0
	return clampf(0.3 + e * 0.9, 0.0, 1.0)


## Contacts of the last step: crash strength = how hard the body was shoved at each contact.
func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	var lin := st.linear_velocity
	var ang := st.angular_velocity
	var n := st.get_contact_count()
	if n > 0:
		var com := st.transform.origin + st.center_of_mass
		var restore := false
		for i in n:
			var obj := st.get_contact_collider_object(i)
			var p := st.get_contact_local_position(i)
			# loose props start frozen: the first touch sets them free and the car carries on as if
			# it had hit a free object (the next step resolves the real, dynamic collision)
			if obj is RigidBody3D and (obj as RigidBody3D).freeze and obj.has_meta("loose"):
				LooseProps.wake(obj as RigidBody3D)
				restore = true
				continue
			var nrm := st.get_contact_local_normal(i)
			var r := p - com
			var dv := (lin + ang.cross(r)) - (_prev_lin + _prev_ang.cross(r))
			var s := absf(dv.dot(nrm))
			if s > 1.6:
				_hits.append([p, nrm * signf(dv.dot(nrm)), s])
			if obj != null and obj.has_meta("traffic"):
				Traffic.on_hit(obj, s, -dv * (mass / 1500.0))
			var other := st.get_contact_collider_velocity_at_position(i)
			var rel := lin + ang.cross(r) - other
			var vt := rel - nrm * rel.dot(nrm)
			if vt.length() > 2.5:
				_scrapes.append([p, vt.length()])
		if restore:
			st.linear_velocity = _prev_lin
			st.angular_velocity = _prev_ang
			lin = _prev_lin
			ang = _prev_ang
	_prev_lin = lin
	_prev_ang = ang


func _physics_process(dt: float) -> void:
	var xf := global_transform
	var up := xf.basis.y
	var fwd_car := -xf.basis.z
	var vel := linear_velocity
	speed = vel.dot(fwd_car)
	var abs_speed := absf(speed)
	var space := get_world_3d().direct_space_state
	var power := engine_power()
	var hb := handbrake_in and not is_plane   # planes: DRIFT pulls up instead (see _plane_physics)
	wreck_timer = maxf(0.0, wreck_timer - dt)
	_grace = maxf(0.0, _grace - dt)
	morphing = maxf(0.0, morphing - dt)
	# once it has settled on all four wheels the drop is over
	if _grace > 0.25 and not grounded.has(false):
		_grace = 0.25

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
	# a weak engine stumbles
	if power < 0.6 and power > 0.0:
		_misfire -= dt
		if _misfire < -randf_range(0.6, 2.5) * (power + 0.3):
			_misfire = randf_range(0.08, 0.25)
		if _misfire > 0.0:
			drive *= 0.1
	misfiring = _misfire > 0.0 and power < 0.6 and power > 0.0 and throttle_in > 0.3
	drive *= power
	# planes: the propeller or jet pushes the airframe; the wheels only roll and brake. BRAKE at a
	# standstill on the ground backs up slowly (a tow) so a plane can't get stuck nose-in.
	# nitrous: a stronger push and a higher top speed while it burns
	nos_active = nos_on and nos_left > 0.0 and throttle_in > 0.1 and power > 0.0 and not reversing
	if nos_active:
		nos_left = maxf(0.0, nos_left - dt / NOS_SECONDS)
		if nos_left <= 0.0:
			nos_on = false
	elif not nos_on:
		nos_left = minf(1.0, nos_left + dt / NOS_REFILL)
	var boost := 1.6 if nos_active else 1.0
	drive *= boost
	# fuel: a little at idle, most of it with the throttle open (twice the burn on nitrous)
	if power > 0.0:
		var burn := 0.1 + 1.8 * maxf(throttle_in, brake_in if reversing else 0.0)
		fuel = maxf(0.0, fuel - dt / TANK_SECONDS * burn * (2.0 if nos_active else 1.0))
	_fuel_save -= dt
	if _fuel_save <= 0.0:
		_fuel_save = 5.0
		Settings._c().set_value("state", "fuel", fuel)
	if park_brake:
		drive = 0.0
	var thrust := 0.0
	if is_plane:
		thrust = throttle_in * power * boost
		if reversing and abs_speed < 3.0:
			thrust = -0.15 * brake_in
		drive = 0.0
		reversing = false
	# heavy cars take a moment to answer the wheel; less lock at speed
	var steer_rate := 2.4 if absf(steer_in) > absf(_steer_smooth) else 3.6
	_steer_smooth = move_toward(_steer_smooth, steer_in, steer_rate * dt)
	var steer_angle := deg_to_rad(_steer_smooth * max_steer * lerpf(1.0, 0.3, clampf(abs_speed / 40.0, 0.0, 1.0)))
	# shift gaps: the push drops for a moment on each upshift
	if _shift_timer > 0.2 and drive > 0.0:
		drive *= 0.35
	tc_active = maxf(0.0, tc_active - dt)
	_drift_hold = 0.8 if hb else maxf(0.0, _drift_hold - dt)
	var esc_cut := _stability(dt, steer_angle, abs_speed) if traction_control else 0.0
	if esc_cut > 0.0 and drive > 0.0:
		drive *= 1.0 - esc_cut

	# ---------------- wheels
	var down := 0
	var slip_sum := 0.0
	var load_sum := 0.0
	var main_s := main_surface
	var best_load := -1.0
	var quarter := mass * 0.25
	var fz0 := mass * 9.81 * 0.25
	var top := (top_speed * (1.25 if nos_active else 1.0)) if drive >= 0.0 else reverse_top
	var knee := top * 0.33
	var curve := minf(1.0, knee / maxf(abs_speed, 0.5)) * (1.0 - pow(clampf(abs_speed / top, 0.0, 1.0), 6.0))
	if drive < 0.0 and speed > 0.5:
		curve = 0.0
	var gone: Array = damage.wheel_off if damage != null else [false, false, false, false]
	for i in 4:
		var front := i < 2
		var wr: float = radius[i]
		var mount: Vector3 = xf * mounts[i]
		var hit := {}
		if not gone[i]:
			ray.from = mount
			ray.to = mount - up * (rest_length + wr)
			hit = space.intersect_ray(ray)
		if not hit.is_empty():
			grounded[i] = true
			down += 1
			var dist: float = mount.distance_to(hit.position)
			var len := dist - wr
			var comp := rest_length - len
			# compression speed; on the first frame of contact (landing) it is how fast the wheel
			# comes down onto the ground, not the jump from zero compression
			var comp_vel: float = (comp - _last_comp[i]) / dt
			if not _had_contact[i]:
				comp_vel = maxf(0.0, -_point_velocity(mount).dot(hit.normal))
			_had_contact[i] = true
			_last_comp[i] = comp
			_susp_len[i] = len
			compression[i] = comp / rest_length
			# spring, bump/rebound damping and a stiff bump stop near full compression
			var spring_f := comp * spring_k + comp_vel * damper * (0.7 if comp_vel > 0.0 else 1.3)
			var stop := comp - rest_length * 0.85
			if stop > 0.0:
				spring_f += stop * spring_k * 6.0
				if comp_vel > 11.0 and damage != null and _grace <= 0.0:
					damage.wheel_strain(i, comp_vel)
			spring_f = clampf(spring_f, 0.0, mass * 9.81 * 3.0)
			apply_force(up * spring_f, mount - xf.origin)
			var n: Vector3 = hit.normal
			contact[i] = hit.position
			contact_normal[i] = n
			var s := _surface_of(hit)
			surface[i] = s
			if spring_f > best_load:
				best_load = spring_f
				main_s = s
			var toe: float = damage.toe[i] if damage != null else 0.0
			var fwd := fwd_car.rotated(up, -steer_angle * (_steer_front if front else _steer_rear) + toe)
			fwd = (fwd - n * fwd.dot(n)).normalized()
			var side := fwd.cross(n)
			var pv := _point_velocity(hit.position)
			var hit_body = hit.collider
			if hit_body is RigidBody3D:
				pv -= (hit_body as RigidBody3D).linear_velocity
			var vf := pv.dot(fwd)
			var vs := pv.dot(side)
			var loose: bool = LOOSE[s]
			var mu: float = GRIP[s] * (grip_off if loose else grip_road)
			# load sensitivity: a loaded tire grips a little less per kilo
			mu *= clampf(1.08 - 0.08 * spring_f / fz0, 0.82, 1.06)
			# a road car is set up to push wide at the limit rather than swap ends
			var lat_k := 0.96 if front else 1.04
			if not front and hb:
				mu *= 0.6
				lat_k = 0.55
			# slip-angle curve: builds to a peak at ~9 degrees (tarmac), then falls away as it slides
			var alpha := absf(atan2(vs, maxf(absf(vf), 3.0)))
			var shape := sin(1.55 * atan(8.5 * alpha)) if not loose else sin(1.35 * atan(5.0 * alpha))
			var lat_f := -signf(vs) * mu * spring_f * shape * lat_k
			var lat_cap := absf(vs) * quarter / dt * 0.9
			lat_f = clampf(lat_f, -lat_cap, lat_cap)
			var long_f := 0.0
			if absf(drive) > 0.0:
				var share := front_share if front else 1.0 - front_share
				var push := drive * engine_force * (1.0 if drive > 0.0 else 0.7) * curve * share * 0.5
				# open differential: an axle pushes no harder than its weaker wheel can grip (plus a
				# little), so a lifted or icy wheel spins and the axle stalls. Locked: each wheel
				# pushes for itself.
				if not diff_lock and not is_bike:
					var mate: int = i ^ 1
					var lo: float = minf(_trac[i], _trac[mate])
					var hi: float = maxf(_trac[i], _trac[mate])
					var lim := lo * 1.1 + hi * 0.2 + 150.0 * _mass_k
					push = clampf(push, -lim, lim)
				# traction control: never more push than the tire can take next to its cornering
				# load (the GAS button is all or nothing). Holding DRIFT switches it off.
				if traction_control and not hb:
					var room := maxf(sqrt(maxf(0.0, pow(mu * spring_f, 2.0) - lat_f * lat_f)) * 0.97, mu * spring_f * 0.2)
					if absf(push) > room + 1.0 and abs_speed > 0.5:
						tc_active = 0.25
					push = clampf(push, -room, room)
				long_f += push
			if brake > 0.0:
				var bshare := 0.3 if front else 0.2
				if is_plane:
					# planes brake on the main gear only (a braked nose wheel tips the nose in)
					var steers := _steer_front if front else -_steer_rear
					bshare = 0.0 if steers != 0.0 else 0.22
				var bstop := minf(brake_force * bshare * brake, absf(vf) * quarter / dt)
				long_f -= signf(vf) * bstop
			if not front and hb:
				var stop2 := minf(brake_force * 0.3, absf(vf) * quarter / dt)
				long_f -= signf(vf) * stop2
			if park_brake:
				# parking brake: every wheel held, as hard as the tire can grip
				long_f -= vf * quarter / dt
			# rolling resistance + soft ground drag
			long_f -= clampf(vf, -1.0, 1.0) * spring_f * 0.013 + vf * quarter * DRAG[s] * 0.035 / (grip_off * grip_off if loose else 1.0)
			if absf(drive) < 0.01 and brake < 0.01 and absf(thrust) < 0.01:
				# engine braking
				long_f -= clampf(vf, -1.0, 1.0) * quarter * 0.7
				# parked: hold position on slopes
				if absf(vf) < 1.2 and abs_speed < 1.5:
					long_f -= vf * quarter / dt * 0.5
			# friction circle: what is left of the grip is shared between pushing and turning
			var max_f := mu * spring_f + 60.0 * _mass_k
			var f := Vector2(long_f, lat_f)
			var mag := f.length()
			var ws := 0.0
			if mag > max_f:
				ws = clampf((mag - max_f) / (max_f + 1.0), 0.0, 1.0)
				if absf(drive) > 0.0 and absf(long_f) > max_f * 0.6:
					# a driven tire spun past its grip: it slides, giving a bit less push, and the
					# harder it spins the less side grip is left (power oversteer in rear-drive
					# cars, push in front-drive)
					# A sliding tire pushes along its slip: the spin (how much faster the tread runs
					# than the road) against the sideways slide. Just spinning up, most of the grip
					# goes into wheelspin and the tail steps out; once the car is sliding sideways
					# the grip swings round to hold it, so a slide can be held with counter-steer.
					var ratio := mag / max_f
					var kin := max_f * lerpf(1.0, 0.85, ws)
					var w_ex := clampf((ratio - 1.0) * 9.0, 0.8, 14.0)
					var sv := Vector2(w_ex * signf(long_f), -vs).normalized()
					f = sv * kin
					f.x = signf(long_f) * minf(absf(f.x), absf(long_f))
				else:
					f *= max_f / mag
			wheel_slip[i] = maxf(ws, clampf((alpha - 0.14) * 2.2, 0.0, 1.0) * clampf(absf(vs) / 4.0, 0.0, 1.0))
			if not front and hb and abs_speed > 4.0:
				wheel_slip[i] = maxf(wheel_slip[i], 0.7)
			slip_sum += wheel_slip[i]
			_trac[i] = mu * spring_f
			load_sum += spring_f
			var at: Vector3 = hit.position + up * 0.1
			var tire_f := fwd * f.x + side * f.y
			apply_force(tire_f, at - xf.origin)
			# push back on whatever the wheel stands on (rocks and logs roll and shift)
			if hit_body is RigidBody3D:
				var rb := hit_body as RigidBody3D
				if rb.freeze and rb.has_meta("loose"):
					LooseProps.wake(rb)
				elif not rb.freeze:
					rb.apply_force(-(up * spring_f + tire_f), hit.position - rb.global_position)
			var spin_rate := vf / wr
			if absf(drive) > 0.6 and ws > 0.3:
				spin_rate += signf(drive) * 30.0
			if (not front and hb) or (brake > 0.95 and ws > 0.2):
				spin_rate *= 0.1
			_spin[i] += spin_rate * dt
		else:
			grounded[i] = false
			_trac[i] = 0.0
			_last_comp[i] = 0.0
			_had_contact[i] = false
			_susp_len[i] = move_toward(_susp_len[i], rest_length, dt * 3.0)
			compression[i] = 0.0
			wheel_slip[i] = 0.0
			_spin[i] += (drive * 40.0 if absf(drive) > 0.1 else speed / radius[i]) * dt * 0.5
	wheels_down = down
	main_surface = main_s
	slip = clampf(slip_sum / maxf(1, down) * 1.4, 0.0, 1.0) if down > 0 else 0.0
	load_factor = load_sum / (mass * 9.81)

	# a locked differential fights the turn on grippy ground (the inside wheel has to scrub)
	if diff_lock and down >= 3 and abs_speed > 2.0 and not LOOSE[main_surface]:
		var yaw_r := angular_velocity.dot(up)
		angular_velocity -= up * yaw_r * clampf(dt * 0.8, 0.0, 1.0)
	# anti-roll bars (stiffer at the front: a little understeer, like a road car)
	for axle in 2:
		var l := axle * 2
		var r := l + 1
		if not grounded[l] and not grounded[r]:
			continue
		var diff: float = (compression[l] if grounded[l] else 0.0) - (compression[r] if grounded[r] else 0.0)
		var ar := diff * anti_roll * (1.3 if axle == 0 else 0.7)
		if grounded[l]:
			apply_force(up * ar, xf.basis * mounts[l])
		if grounded[r]:
			apply_force(-up * ar, xf.basis * mounts[r])

	if is_plane:
		_plane_physics(dt, xf, thrust, down)
	else:
		# aero drag + a little downforce
		apply_central_force(-vel * vel.length() * 0.42 * _mass_k)
		if down > 0:
			apply_central_force(-up * abs_speed * abs_speed * 0.7 * _mass_k)

	# air control and airtime (angular accelerations in the car's local axes)
	var local_acc := Vector3.ZERO
	if is_plane:
		# flying is the point: no air-time tricks, and a landing is not a jump landing
		air_time = air_time + dt if down == 0 else 0.0
		_was_air = false
	elif down == 0:
		air_time += dt
		apply_central_force(Vector3.DOWN * 0.8 * mass)
		local_acc = Vector3(-(throttle_in - brake_in) * 1.0, -steer_in * 1.0, -steer_in * 0.6)
		_was_air = air_time > 0.35
	else:
		if _was_air:
			landed.emit(air_time)
		_was_air = false
		air_time = 0.0
		# a touch of yaw help so handbrake turns stay catchable
		if hb and abs_speed > 5.0:
			local_acc = Vector3(0, -_steer_smooth * 0.6, 0)
	if local_acc != Vector3.ZERO:
		angular_velocity += xf.basis * local_acc * dt
	if is_bike and wreck_timer <= 0.0:
		# a rider balances the bike: damp roll toward level (the lean you see is cosmetic)
		var roll := asin(clampf(xf.basis.x.y, -1.0, 1.0))
		var w_roll := angular_velocity.dot(fwd_car)
		var k := 40.0 if down > 0 else 8.0
		angular_velocity += fwd_car * (roll * k - w_roll * (8.0 if down > 0 else 2.0)) * dt
	if angular_velocity.length() > 12.0 and not is_plane:
		angular_velocity = angular_velocity.normalized() * 12.0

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

	# gears for sound (and the shift gaps above)
	_shift_timer -= dt
	var gk := top_speed / 45.0
	if reversing:
		gear = -1
	else:
		if gear < 1:
			gear = 1
		if _shift_timer <= 0.0:
			if abs_speed > GEAR_TOP[gear] * gk and gear < 5:
				gear += 1
				_shift_timer = 0.45
			elif gear > 1 and abs_speed < GEAR_TOP[gear - 1] * gk - 3.0:
				gear -= 1
				_shift_timer = 0.35
	var lo: float = 0.0 if gear <= 1 else GEAR_TOP[gear - 1] * gk
	var hi: float = reverse_top if gear < 1 else GEAR_TOP[gear] * gk
	if gear == 5:
		hi = top_speed
	var g01 := clampf((abs_speed - lo) / maxf(1.0, hi - lo), 0.0, 1.0)
	var target_rpm := 900.0 + g01 * 5400.0 + (0.0 if gear <= 1 else 900.0)
	if down == 0 or slip > 0.5:
		target_rpm += absf(throttle_in) * 1800.0
	if abs_speed < 1.0:
		target_rpm = 900.0 + maxf(throttle_in, brake_in) * 2600.0
	if is_plane:
		gear = 1
		target_rpm = 900.0 + absf(thrust) * 2300.0 + clampf(abs_speed / top_speed, 0.0, 1.0) * 500.0
	if power <= 0.0:
		target_rpm = 0.0
	rpm = lerpf(rpm, minf(target_rpm, 7000.0), dt * (6.0 if _shift_timer > 0.2 else 10.0))
	var lv := xf.basis.inverse() * vel
	drift_angle = rad_to_deg(atan2(lv.x, absf(lv.z))) if abs_speed > 4.0 else 0.0

	# body sway: smoothed acceleration in the car's frame (gravity cancels out on the ground)
	var acc := xf.basis.inverse() * ((linear_velocity - _last_vel) / dt)
	_acc_f = _acc_f.lerp(acc.clamp(Vector3(-25, -25, -25), Vector3(25, 25, 25)), clampf(dt * 7.0, 0.0, 1.0))

	# crashes: dents, scrapes and broken parts
	var strongest := 0.0
	if _grace > 0.0:
		_hits.clear()
	if not _hits.is_empty() and damage != null:
		var inv := xf.affine_inverse()
		var local: Array = []
		for h in _hits:
			var s: float = h[2]
			strongest = maxf(strongest, s)
			local.append([inv * (h[0] as Vector3), xf.basis.inverse() * (h[1] as Vector3), s])
		damage.step_hits(local)
		if is_bike and strongest > 7.0:
			wreck_timer = 2.5
	_hits.clear()
	scraping = move_toward(scraping, 0.0, dt * 4.0)
	if not _scrapes.is_empty():
		var inv2 := xf.affine_inverse()
		for sc in _scrapes:
			var v: float = sc[1]
			scraping = maxf(scraping, clampf(v / 12.0, 0.0, 1.0))
			scrape_point = sc[0]
			if damage != null:
				damage.scrape(inv2 * (sc[0] as Vector3), v * dt)
	_scrapes.clear()
	if strongest > 2.5:
		impact.emit(strongest)
	_last_vel = linear_velocity


func _process(dt: float) -> void:
	# wheel visuals
	var steer_deg := _steer_smooth * max_steer * lerpf(1.0, 0.3, clampf(absf(speed) / 40.0, 0.0, 1.0))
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
		var toe: float = damage.toe[ms[0]] if damage != null else 0.0
		var camber: float = damage.camber[ms[0]] if damage != null else 0.0
		pivot.rotation = Vector3(0, (deg_to_rad(-steer_deg) if w.steer else 0.0) + toe, camber)
		var spin: Node3D = w.spin
		if w.flip:
			spin.basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, sp / n)
		else:
			spin.basis = Basis(Vector3.RIGHT, -sp / n)
	if is_bike:
		# lean into turns like a real rider: tan(lean) = lateral acceleration / g
		var yaw_rate := angular_velocity.dot(global_basis.y)
		var want := 0.0
		if wheels_down > 0 and absf(speed) > 2.0 and wreck_timer <= 0.0:
			want = clampf(atan(speed * yaw_rate / 9.81), -0.65, 0.65)
		lean = lerpf(lean, want, clampf(dt * 6.0, 0.0, 1.0))
		model.rotation = Vector3(0, 0, lean)
	else:
		# the sprung body rolls out of corners, squats and dives, and settles with a little wobble
		var want := Vector2(-_acc_f.z * 0.0075, _acc_f.x * 0.0105) if wheels_down > 0 else Vector2.ZERO
		want = want.clamp(Vector2(-0.07, -0.1), Vector2(0.07, 0.1))
		var w0 := 10.0
		var acc2 := (want - _sway) * w0 * w0 - _sway_v * (2.0 * 0.42 * w0)
		_sway_v += acc2 * minf(dt, 0.05)
		_sway += _sway_v * minf(dt, 0.05)
		var b := Basis.from_euler(Vector3(_sway.x, 0, _sway.y))
		body_node.transform = Transform3D(b, _sway_pivot - b * _sway_pivot)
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
	var lamps_ok := damage.headlamps_ok() if damage != null else 2
	head_light.visible = lights_on and lamps_ok > 0
	head_light.light_energy = 3.0 if lamps_ok >= 2 else 1.7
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
	if beams.visible and damage != null:
		for b in beams.get_children():
			b.visible = damage.lamp_ok_side(float(b.get_meta("side", 0.0)))


## Highest a plane may fly: a good way above the highest ground.
static func plane_ceiling() -> float:
	if _ceiling < 0.0:
		var top := 0.0
		for h in WorldData.heights:
			top = maxf(top, h)
		_ceiling = top + 220.0
	return _ceiling


## Arcade flight. Thrust and drag set the top speed. Lift holds the plane up once it is faster
## than its stall speed and fades out below it. In the air the flight path is pulled onto the nose
## (no sideslip, no mushing), steering sets a bank angle and the bank turns the plane, DRIFT pulls
## the nose up and BRAKE pushes it down. Too slow and the nose drops. Near the ceiling the nose is
## held down, and near the world edge an autopilot banks it round toward the middle.
func _plane_physics(dt: float, xf: Transform3D, thrust: float, down: int) -> void:
	var b := xf.basis
	var fwd := -b.z
	var up := b.y
	var right := b.x
	var vel := linear_velocity
	var lv := b.inverse() * vel
	var v := -lv.z
	var stall: float = spec.get("stall", 20.0)
	var acc: float = spec.accel
	var pos := xf.origin
	# thrust and drag: full throttle settles at the top speed
	apply_central_force(fwd * thrust * mass * acc)
	apply_central_force(-vel * vel.length() * (mass * acc / (top_speed * top_speed)))
	# lift, weaker as the air thins under the ceiling
	var ceiling := plane_ceiling()
	var lift := smoothstep(0.55, 1.0, v / stall)
	if pos.y > ceiling:
		lift *= clampf(1.0 - (pos.y - ceiling) / 40.0, 0.0, 1.0)
	var pulling := handbrake_in or pitch_in > 0.1
	if down > 0 and thrust < 0.3 and not pulling:
		lift *= 0.35     # rolling out after touchdown: spoilers up, no bouncing back into the air
	apply_central_force(up * mass * 9.81 * lift)
	var air := clampf(v / stall, 0.0, 1.0)
	if down == 0:
		# the flight path follows the nose
		apply_central_force(b * Vector3(-lv.x * 1.6, -lv.y * 2.2, 0.0) * mass * air)
	elif v > stall * 0.7 and pulling:
		# rotating on the take-off roll: the raised nose lifts the plane off
		apply_central_force(b * Vector3(0.0, -lv.y * 2.2, 0.0) * mass * air)

	var bank := -asin(clampf(right.y, -1.0, 1.0))     # + = right wing down
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))
	var steer := steer_in
	var pitch_cmd := (1.0 if handbrake_in else 0.0) - brake_in
	if absf(pitch_in) > 0.02:
		pitch_cmd = pitch_in
	# world edge: bank round toward the middle and level the nose
	edge_turn = false
	var half := WorldData.half - 260.0
	if down == 0 and (absf(pos.x) > half or absf(pos.z) > half):
		var to_c := Vector3(-pos.x, 0.0, -pos.z).normalized()
		var hd := Vector3(fwd.x, 0.0, fwd.z).normalized()
		if hd.dot(to_c) < 0.75:
			edge_turn = true
			steer = -1.0 if hd.cross(to_c).y > 0.0 else 1.0
			pitch_cmd = clampf(-pitch * 3.0, -1.0, 1.0)
			_edge_msg -= dt
			if _edge_msg <= 0.0 and Game.inst != null and Game.inst.hud != null:
				Game.inst.hud.show_trick("TURNING BACK")
				_edge_msg = 1.0
	if pos.y > ceiling - 25.0 and pitch > 0.0:
		pitch_cmd = minf(pitch_cmd, -0.6)
	if down == 0 and v < stall * 0.7:
		pitch_cmd = minf(pitch_cmd, -0.8)     # stalled: the nose drops until it flies again

	if down == 0:
		var max_bank := deg_to_rad(70.0 if edge_turn else 55.0)
		var roll_err := steer * max_bank - bank
		if up.y < 0.0 and absf(pitch_cmd) < 0.01:
			# upside down with the stick centred: roll back upright (the short way round)
			roll_err = steer * max_bank - atan2(-right.y, up.y)
		var roll_rate := clampf(roll_err * 2.6, -2.2, 2.2)
		var pitch_rate := pitch_cmd * clampf(v / stall, 0.35, 1.0)
		if absf(pitch_cmd) < 0.01 and absf(pitch) < deg_to_rad(60.0) and up.y > 0.0:
			pitch_rate = -pitch * 0.5     # hands off: the nose eases back to level
		var turn := 1.6 * 9.81 * tan(clampf(bank, -1.3, 1.3)) / maxf(v, 12.0) * air
		var want := right * pitch_rate + fwd * roll_rate - Vector3.UP * turn
		angular_velocity = angular_velocity.lerp(want, clampf(dt * 5.0, 0.0, 1.0))
	elif v > stall * 0.75 and pitch_cmd > 0.0 and not park_brake:
		# pull back on the take-off roll to lift the nose
		angular_velocity += right * (0.45 * pitch_cmd - angular_velocity.dot(right)) * clampf(dt * 4.0, 0.0, 1.0)
