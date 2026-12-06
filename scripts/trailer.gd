class_name Trailer
extends RigidBody3D
## A semi-trailer (or a broken-down car on a tow truck's lift): a rigid body on simple raycast wheels (springs, side grip, rolling drag; no
## drive) that a tractor cab tows from its fifth wheel through a joint at the kingpin. Parked, it
## stands on its landing legs with the brakes on and goes to sleep (frozen) once it is still.
## Model: res://vehicles/<id>.glb, exported by tools/blender/export_rigs.py. Forward is -Z.

const SPRING_PER_KG := 18.0

var spec: Dictionary
var kingpin := Vector3.ZERO      # local
var hitched_to: Car
var mounts: Array[Vector3] = []  # wheel ray starts (local)
var radius := PackedFloat32Array()
var rest := 0.45
var _last_comp := PackedFloat32Array()
var _spin := 0.0
var _wheels: Array[Node3D] = []
var _still := 0.0
var size := Vector3.ONE
var ray := PhysicsRayQueryParameters3D.new()


func setup(s: Dictionary) -> void:
	spec = s
	if s.has("kingpin"):
		kingpin = Vector3(s.kingpin[0], s.kingpin[1], s.kingpin[2])
	mass = s.mass
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | Car.LOOSE_LAYER
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	angular_damp = 0.4
	linear_damp = 0.02
	can_sleep = false
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	physics_material_override = pm
	ray.collision_mask = 1 | Car.LOOSE_LAYER
	ray.exclude = [get_rid()]
	var inst: Node = (load("res://vehicles/%s.glb" % s.id) as PackedScene).instantiate()
	var body := inst.find_child("Body", true, false) as MeshInstance3D
	var aabb := body.mesh.get_aabb()
	size = aabb.size
	if not s.has("kingpin"):
		# a car being towed: the lift grabs it under the front bumper
		kingpin = Vector3(0, float(s.get("hitch_y", 0.7)), aabb.position.z + 0.15)
	var model := body.duplicate() as MeshInstance3D
	model.transform = Transform3D.IDENTITY
	for c in model.get_children():
		model.remove_child(c)
		c.free()
	add_child(model)
	_paint(model)
	for n in inst.find_children("Wheel*", "MeshInstance3D", true, false):
		var w := n as MeshInstance3D
		var pivot := Node3D.new()
		pivot.position = w.position
		add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = w.mesh
		pivot.add_child(mi)
		_paint(mi)
		if not String(w.name).begins_with("WheelFix"):
			var r := w.mesh.get_aabb().size.y * 0.5
			mounts.append(Vector3(w.position.x, r + rest - 9.81 / 4.0 / SPRING_PER_KG, w.position.z))
			radius.append(r)
			_wheels.append(mi)
	_last_comp.resize(mounts.size())
	var cs := CollisionShape3D.new()
	var hull := body.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
	var pts := hull.points
	# nothing below the deck collides (wheels and legs ride on rays), so a cab can back under
	for k in pts.size():
		pts[k].y = maxf(pts[k].y, kingpin.y + 0.1)
	hull.points = pts
	cs.shape = hull
	add_child(cs)
	center_of_mass = Vector3(0, clampf(aabb.size.y * 0.4, 0.8, 1.6), aabb.get_center().z)
	inst.free()


func _paint(mi: MeshInstance3D) -> void:
	# the same cel-shaded vehicle look as Car
	for si in mi.mesh.get_surface_count():
		var src := mi.get_active_material(si)
		if src is BaseMaterial3D:
			var b := src as BaseMaterial3D
			var m := ShaderMaterial.new()
			m.shader = preload("res://shaders/vehicle.gdshader")
			m.set_shader_parameter("albedo_tex", b.albedo_texture)
			var c := b.albedo_color
			m.set_shader_parameter("tint", Vector4(c.r, c.g, c.b, 1.0))
			m.set_shader_parameter("has_orm", 0.0)
			m.set_shader_parameter("is_light", 1.0 if b.emission_enabled else 0.0)
			mi.set_surface_override_material(si, m)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func park() -> void:
	hitched_to = null
	_still = 0.0
	freeze = false


func wake() -> void:
	freeze = false
	_still = 0.0


func _physics_process(dt: float) -> void:
	if freeze:
		return
	var xf := global_transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var space := get_world_3d().direct_space_state
	var parked := hitched_to == null
	var legs: bool = spec.get("legs", true)
	var lifted: bool = spec.get("lift_front", false) and not parked
	var per := mass / float(maxi(1, mounts.size() + (2 if parked and legs else 0)))
	var k := per * 4.0 * SPRING_PER_KG   # sags 9.81 / (4 * SPRING_PER_KG) m under its share
	var c := per * 5.0
	var com := xf * center_of_mass
	var pts: Array = mounts.duplicate()
	if lifted:
		# front wheels up on the tow truck's lift: only the back wheels roll
		for i in pts.size():
			if (pts[i] as Vector3).z < 0.0:
				pts[i] = Vector3(pts[i].x, -50.0, pts[i].z)
	if parked and legs:
		# landing legs down at the front
		# (set so the deck stands level, just above a cab's fifth wheel)
		pts.append(Vector3(-0.9, rest + 0.5 - 9.81 / 4.0 / SPRING_PER_KG + 0.08, kingpin.z + 0.6))
		pts.append(Vector3(0.9, rest + 0.5 - 9.81 / 4.0 / SPRING_PER_KG + 0.08, kingpin.z + 0.6))
	var vf_sum := 0.0
	for i in pts.size():
		var leg := i >= mounts.size()
		var r: float = 0.5 if leg else radius[i]
		if (pts[i] as Vector3).y < -10.0:
			continue
		var mount: Vector3 = xf * (pts[i] as Vector3)
		ray.from = mount
		ray.to = mount - up * (rest + r)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			if i < _last_comp.size():
				_last_comp[i] = 0.0
			continue
		var comp := rest - (mount.distance_to(hit.position) - r)
		var last: float = _last_comp[i] if i < _last_comp.size() else comp
		var cv := (comp - last) / dt
		if i < _last_comp.size():
			_last_comp[i] = comp
		var f := clampf(comp * k + cv * c, 0.0, per * 9.81 * 4.0)
		apply_force(up * f, mount - xf.origin)
		var n: Vector3 = hit.normal
		var pv := linear_velocity + angular_velocity.cross(hit.position - com)
		var wf := (fwd - n * fwd.dot(n)).normalized()
		var side := wf.cross(n)
		var vs := pv.dot(side)
		var vf := pv.dot(wf)
		vf_sum += vf
		var mu := 0.9
		var lat := clampf(-vs * per / dt * 0.5, -mu * f, mu * f)
		var lon := -clampf(vf, -1.0, 1.0) * f * 0.015
		if parked or leg:
			lon = clampf(-vf * per / dt * 0.5, -mu * f, mu * f)   # brakes on / legs dragging
		elif hitched_to.brake_in > 0.05 and absf(vf) > 0.3:
			lon = clampf(-vf * per / dt * 0.5, -mu * f * 0.7, mu * f * 0.7)   # air brakes with the cab's
		apply_force(side * lat + wf * lon, hit.position - xf.origin)
	_spin += (vf_sum / maxf(1.0, pts.size())) / 0.48 * dt
	# a parked trailer that has stopped moving goes to sleep
	if parked and linear_velocity.length() < 0.35 and angular_velocity.length() < 0.08:
		_still += dt
		if _still > 1.5:
			freeze = true
	else:
		_still = 0.0


func _process(_dt: float) -> void:
	for w in _wheels:
		w.basis = Basis(Vector3.RIGHT, -_spin)
