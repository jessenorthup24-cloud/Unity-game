class_name Train
extends Node3D
## The island railway: a steam locomotive with a tender and two coaches running the loop
## (WorldData.rail). It slows into Juniper Junction station, waits, whistles and pulls out.
## Each car is a kinematic body on two bogie points, so it follows curves and grades and pushes
## anything in its way.

const CRUISE := 13.0          # m/s (about 47 km/h)
const DWELL := 9.0
const CARS := [["locomotive", 0.0], ["coal_car", 0.6], ["passenger_car", 0.8], ["passenger_car", 0.8]]

var pts := PackedVector3Array()
var cum := PackedFloat32Array()
var total := 0.0
var s := 0.0                  # distance of the locomotive center along the loop
var speed := 0.0
var station_s := -1.0
var dwell := 0.0
var cars: Array = []          # [body, length, offset]
var engine: AudioStreamPlayer3D
var rumble: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var lamp: SpotLight3D
var smoke: GPUParticles3D
var _horn_timer := 20.0
var _left_station := true


func setup() -> bool:
	var r: Dictionary = WorldData.rail
	if r.is_empty() or not ResourceLoader.exists("res://world/pack/locomotive.res"):
		return false
	var a: Array = r.pts
	for i in range(0, a.size(), 3):
		pts.append(Vector3(a[i], a[i + 1], a[i + 2]))
	cum.resize(pts.size() + 1)
	cum[0] = 0.0
	for i in pts.size():
		cum[i + 1] = cum[i] + pts[i].distance_to(pts[(i + 1) % pts.size()])
	total = cum[pts.size()]
	var st: int = r.get("station", -1)
	if st >= 0:
		station_s = cum[st]
	var mat: Material = load("res://materials/world.tres")
	var offset := 0.0
	var prev_len := 0.0
	for c in CARS:
		var mesh: Mesh = load("res://world/pack/%s.res" % c[0])
		var ab := mesh.get_aabb()
		var length := ab.size.z
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		body.set_meta("surface", "Concrete")
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(ab.size.x * 0.92, ab.size.y * 0.9, length * 0.97)
		cs.shape = box
		cs.position = Vector3(0, ab.size.y * 0.5, ab.get_center().z)
		body.add_child(cs)
		add_child(body)
		if cars.size() > 0:
			offset += prev_len * 0.5 + c[1] + length * 0.5
		cars.append([body, length, offset])
		prev_len = length
	var loco: Node3D = cars[0][0]
	var lab: AABB = (load("res://world/pack/locomotive.res") as Mesh).get_aabb()
	# chimney smoke, headlamp and sounds ride on the locomotive
	smoke = WorldRuntime.Emitters.make("Smoke", 0.8)
	smoke.position = Vector3(0, lab.end.y + 0.2, lab.end.z - 2.6)
	loco.add_child(smoke)
	lamp = SpotLight3D.new()
	lamp.position = Vector3(0, lab.size.y * 0.55, lab.end.z + 0.2)
	lamp.spot_range = 60.0
	lamp.spot_angle = 24.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.92, 0.75)
	lamp.shadow_enabled = false
	lamp.visible = false
	loco.add_child(lamp)
	engine = _sound(loco, "res://sfx/truck_low_loop.ogg", -4.0, 0.55)
	rumble = _sound(cars[cars.size() - 1][0], "res://sfx/gravel_roll_loop.ogg", -6.0, 0.7)
	horn = _sound(loco, "res://sfx/truck_air_horn_02.ogg", 2.0, 1.25, false)
	# start somewhere away from the station so the first meeting is a surprise
	s = fposmod(station_s + total * 0.5, total)
	speed = CRUISE
	_place()
	return true


func _sound(parent: Node3D, path: String, db: float, pitch: float, loop := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var st: AudioStream = load(path)
	if loop and st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 14.0
	p.max_distance = 320.0
	parent.add_child(p)
	if loop:
		p.autoplay = true
	return p


func at(dist: float) -> Vector3:
	var d := fposmod(dist, total)
	var lo := 0
	var hi := pts.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var t := (d - cum[lo]) / maxf(cum[lo + 1] - cum[lo], 0.001)
	return pts[lo].lerp(pts[(lo + 1) % pts.size()], t)


func _physics_process(dt: float) -> void:
	if total <= 0.0:
		return
	# speed profile: brake into the station, wait, whistle, pull away
	var target := CRUISE
	if station_s >= 0.0:
		var stop := fposmod(station_s + 18.0, total)
		var ahead := fposmod(stop - s, total)
		if dwell > 0.0:
			dwell -= dt
			target = 0.0
			if dwell <= 0.0:
				horn.play()
				_left_station = true
		elif ahead < 90.0 and _left_station == false:
			target = clampf(ahead * 0.16, 0.0, CRUISE)
			if ahead < 0.6:
				target = 0.0
				speed = 0.0
				dwell = DWELL
		elif ahead > 120.0:
			_left_station = false
	var accel := 1.2 if target > speed else 2.2
	speed = move_toward(speed, target, accel * dt)
	s = fposmod(s + speed * dt, total)
	_place()


func _process(dt: float) -> void:
	if total <= 0.0:
		return
	var k := speed / CRUISE
	engine.pitch_scale = 0.45 + k * 0.25
	engine.volume_db = -10.0 + k * 6.0
	rumble.pitch_scale = 0.5 + k * 0.5
	rumble.volume_db = -30.0 if speed < 0.5 else -8.0 + k * 3.0
	smoke.amount_ratio = 0.35 + k * 0.65
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	lamp.visible = night > 0.3
	# whistle now and then when the player is close
	_horn_timer -= dt
	if _horn_timer <= 0.0 and Game.inst != null and Game.inst.car != null:
		_horn_timer = randf_range(14.0, 30.0)
		if Game.inst.car.global_position.distance_to(cars[0][0].global_position) < 160.0 and speed > 4.0:
			horn.play()


func _place() -> void:
	for c in cars:
		var center: float = s - c[2]
		var half: float = c[1] * 0.36
		var pf := at(center + half)
		var pr := at(center - half)
		var fwd := (pf - pr)
		if fwd.length() < 0.01:
			continue
		fwd = fwd.normalized()
		var x := Vector3.UP.cross(fwd).normalized()
		var y := fwd.cross(x)
		var body: AnimatableBody3D = c[0]
		body.global_transform = Transform3D(Basis(x, y, fwd), (pf + pr) * 0.5 - Vector3(0, 0.08, 0))
