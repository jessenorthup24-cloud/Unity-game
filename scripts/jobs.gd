class_name Jobs
extends Node3D
## Paid work around the island, picked from the JOBS board:
##  - HAUL: hitch a particular parked trailer to a tractor cab and deliver it to a place.
##  - DUST: fly a plane low over a patch of forest with the sprayer on until most of it is done.
##  - SALT: fly a plane low along an icy mountain road, spraying salt over every marker.
##  - TOW: find a broken-down car, back a tow truck up to its nose, hitch it and tow it to the
##    garage at Juniper Junction.
## One job at a time. A tall light marks where to go (and a "!" pin on the minimap).

const SPRAY_AGL := 45.0        # sprayer only works this low (m over the ground)
const DUST_R := 110.0
const DUST_CELL := 22.0
const DUST_DONE := 0.8
const SALT_MARKS := 10
const SALT_MIN := 6
const SALT_STEP := 55.0
const SALT_R := 28.0
const DELIVER_R := 25.0
const TOW_CARS := ["hatch", "fifties", "pony", "boxy", "camper", "stainless", "muscle"]
const TREES := ["pine_a", "pine_b", "pine_c", "pine_d", "pine_e", "oak_a", "oak_b", "oak_c", "oak_d", "oak_e",
	"birch", "poplar", "fall_a", "fall_b", "fall_c", "fall_pine_a", "fall_pine_b"]

var game: Game
var car: Car
var offers: Array = []
var active: Dictionary = {}
var spraying := false
var _forests: Array[Vector3] = []
var _icy: Array = []             # [road, start index, end index] runs of road above the snow line
var _beacon: MeshInstance3D
var _markers: Array[MeshInstance3D] = []
var _spray: CPUParticles3D
var _mat_todo: StandardMaterial3D
var _mat_done: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _blink := 0.0


func setup(g: Game) -> int:
	game = g
	car = g.car
	_rng.randomize()
	_find_forests()
	_find_icy_roads()
	_beacon = _light_pillar(Color(1.0, 0.7, 0.2, 0.32), 3.0, 140.0)
	_beacon.visible = false
	add_child(_beacon)
	_mat_todo = _glow(Color(1.0, 0.55, 0.15, 0.55))
	_mat_done = _glow(Color(0.6, 1.0, 0.7, 0.35))
	_spray = CPUParticles3D.new()
	_spray.amount = 90
	_spray.lifetime = 1.6
	_spray.emitting = false
	_spray.local_coords = false
	_spray.direction = Vector3(0, -1, 0)
	_spray.spread = 25.0
	_spray.initial_velocity_min = 4.0
	_spray.initial_velocity_max = 7.0
	_spray.gravity = Vector3(0, -3.0, 0)
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.4
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(3.0, 0.1, 0.3)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_color = Color(1, 1, 1, 0.5)
	qm.material = pm
	_spray.mesh = qm
	add_child(_spray)
	car.vehicle_changed.connect(func() -> void:
		if not car.is_plane:
			spraying = false)
	refresh_offers()
	return _forests.size()


# ------------------------------------------------------------------------------ the board
## One offer of each kind the island allows, with fresh destinations.
func refresh_offers() -> void:
	offers.clear()
	var h := _haul_offer()
	if not h.is_empty():
		offers.append(h)
	if not _forests.is_empty():
		var c: Vector3 = _forests[_rng.randi() % _forests.size()]
		offers.append({"type": "dust", "need": "plane", "pay": 400, "center": c,
			"title": "Crop dusting", "desc": "Spray the forest near %s from low over the trees" % WorldData.area_name(c)})
	if not _icy.is_empty():
		var run: Array = _icy[_rng.randi() % _icy.size()]
		offers.append({"type": "salt", "need": "plane", "pay": 350, "run": run,
			"title": "Salt run", "desc": "Fly low along the icy %s and salt every marker" % String(run[0].name)})
	var t := _tow_offer()
	if not t.is_empty():
		offers.append(t)


func _haul_offer() -> Dictionary:
	var tr: Trailers = game.trailers
	if tr == null or tr.trailers.is_empty():
		return {}
	var semis := tr.trailers.filter(func(x) -> bool: return String(x.spec.get("kind", "semi")) == "semi" and x != tr.hitched)
	if semis.is_empty():
		return {}
	var t: Trailer = semis[_rng.randi() % semis.size()]
	var dests := WorldData.places.filter(func(p) -> bool: return Vector2(p.x - t.global_position.x, p.z - t.global_position.z).length() > 450.0 and not ["Tunnel", "CrystalCave", "IceCave", "Mine"].has(String(p.kind)))
	if dests.is_empty():
		return {}
	var pl: Dictionary = dests[_rng.randi() % dests.size()]
	var dest := _road_spot(Vector3(pl.x, pl.ground, pl.z))
	var dist := t.global_position.distance_to(dest)
	return {"type": "haul", "need": "cab", "pay": int(round((150.0 + dist * 0.4) / 10.0)) * 10, "trailer": t,
		"dest": dest, "dest_name": pl.name, "stage": 0,
		"title": "Haul the " + String(t.spec.name).to_lower(), "desc": "From %s to %s, %.1f km" % [WorldData.area_name(t.global_position), pl.name, dist / 1000.0]}


func _tow_offer() -> Dictionary:
	if WorldData.roads.is_empty():
		return {}
	var garage := _garage()
	for tries in 60:
		var r: Dictionary = WorldData.roads[_rng.randi() % WorldData.roads.size()]
		var p: PackedVector3Array = r.p
		if p.size() < 6:
			continue
		var i := _rng.randi_range(2, p.size() - 3)
		if (r.span as PackedByteArray)[i] != 0:
			continue
		var d := p[i].distance_to(garage)
		if d < 400.0 or d > 1300.0:
			continue
		var models := TOW_CARS.filter(func(id) -> bool: return ResourceLoader.exists("res://vehicles/%s.glb" % id))
		if models.is_empty():
			return {}
		var id: String = models[_rng.randi() % models.size()]
		return {"type": "tow", "need": "tow", "pay": int(round((200.0 + d * 0.35) / 10.0)) * 10, "road": r, "index": i,
			"model": id, "dest": garage, "dest_name": "Juniper Junction", "stage": 0,
			"title": "Tow a broken-down " + String(VehicleCatalog.get_spec(id).name).to_lower(),
			"desc": "Near %s, back to the garage at Juniper Junction (%.1f km)" % [WorldData.area_name(p[i]), d / 1000.0]}
	return {}


func _garage() -> Vector3:
	for pl in WorldData.places:
		if pl.kind == "Village":
			return _road_spot(Vector3(pl.x, pl.ground, pl.z))
	return Vector3.ZERO


func _road_spot(c: Vector3) -> Vector3:
	var nr := WorldData.nearest_road(c)
	if nr.is_empty():
		return c
	return (nr[0].p as PackedVector3Array)[nr[1]]


## What the job needs, in words, if the vehicle you are in can't do it ("" when it can).
func need_text(o: Dictionary) -> String:
	match String(o.need):
		"plane":
			return "" if car.is_plane else "a plane (Bush Plane or Biplane are best)"
		"cab":
			return "" if String(car.spec.get("hitch_kind", "")) == "" and car.spec.has("hitch") else "a tractor cab (Big Rig, Euro Hauler, Log Hauler or Road Tractor)"
		"tow":
			return "" if String(car.spec.get("hitch_kind", "")) == "tow" else "a tow truck (Wrecker or Classic Tow Truck)"
	return ""


## Takes offer i. Returns a message for the HUD.
func accept(i: int) -> String:
	if i < 0 or i >= offers.size():
		return ""
	var o: Dictionary = offers[i]
	if not active.is_empty():
		cancel(false)
	active = o
	match String(active.type):
		"dust":
			var cells := {}
			var n := int(DUST_R / DUST_CELL)
			for x in range(-n, n + 1):
				for z in range(-n, n + 1):
					if Vector2(x, z).length() * DUST_CELL <= DUST_R:
						cells[Vector2i(x, z)] = false
			active.cells = cells
			active.done = 0
			# a ring of glowing posts around the patch
			for k in 16:
				var a := k / 16.0 * TAU
				var c: Vector3 = active.center
				var p := c + Vector3(cos(a), 0, sin(a)) * DUST_R
				p.y = WorldData.ground_height(p.x, p.z)
				_marker(p, 1.2, 40.0, _mat_todo)
		"salt":
			var run: Array = active.run
			var pts: PackedVector3Array = run[0].p
			var marks := []
			var acc := 0.0
			var last := pts[run[1]]
			marks.append(last)
			for j in range(run[1] + 1, run[2] + 1):
				acc += pts[j].distance_to(last)
				last = pts[j]
				if acc >= SALT_STEP:
					marks.append(pts[j])
					acc = 0.0
				if marks.size() >= SALT_MARKS:
					break
			active.marks = marks
			active.salted = []
			for m in marks:
				active.salted.append(false)
				_marker(m, 5.0, 0.4, _mat_todo)
		"tow":
			var spec := {"id": active.model, "name": VehicleCatalog.get_spec(active.model).name, "kind": "tow",
				"mass": 1300.0, "legs": false, "lift_front": true, "hitch_y": 0.7}
			var t := Trailer.new()
			t.setup(spec)
			var r: Dictionary = active.road
			var p: PackedVector3Array = r.p
			var i2: int = active.index
			var f := Vector3(p[i2 + 1].x - p[i2 - 1].x, 0, p[i2 + 1].z - p[i2 - 1].z).normalized()
			var side := f.cross(Vector3.UP).normalized()
			game.trailers.add(t)
			t.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP).rotated(Vector3.UP, 0.15), p[i2] + side * (float(r.half_width) + 1.5) + Vector3.UP * 0.4)
			active.car = t
			_hazards(t)
	spraying = false
	var need := need_text(active)
	return "Job: %s. %s" % [active.title, ("You'll need " + need) if need != "" else String(active.desc)]


func cancel(say := true) -> void:
	if active.has("car") and is_instance_valid(active.car):
		game.trailers.remove(active.car)
	active = {}
	_clear_markers()
	_beacon.visible = false
	spraying = false
	if say and game.hud != null:
		game.hud.show_toast("Job cancelled", 1.4)
	refresh_offers()


func _finish() -> void:
	var pay: int = active.pay
	var title: String = active.title
	if active.type == "tow" and is_instance_valid(active.car):
		var t: Trailer = active.car
		active.erase("car")
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			if is_instance_valid(t):
				game.trailers.remove(t))
	active = {}
	_clear_markers()
	_beacon.visible = false
	spraying = false
	Wallet.add(pay)
	game.hud.set_coins(Wallet.coins(), true)
	game.hud.show_reward("JOB DONE  +%d" % pay, true)
	game.hud.show_toast(title + ": done! Pick another from JOBS", 3.0)
	game.audio.chime()
	refresh_offers()


# ------------------------------------------------------------------------------ progress
## Where the light points now (or null), and a line for the HUD.
func target() -> Variant:
	if active.is_empty():
		return null
	match String(active.type):
		"haul":
			return (active.trailer as Trailer).global_position if active.stage == 0 else active.dest
		"tow":
			if not is_instance_valid(active.get("car")):
				return null
			return (active.car as Trailer).global_position if active.stage == 0 else active.dest
		"dust":
			return active.center
		"salt":
			for k in active.marks.size():
				if not active.salted[k]:
					return active.marks[k]
	return null


func status() -> String:
	if active.is_empty():
		return ""
	var p := car.global_position
	var tp = target()
	var dist := "" if tp == null else "  ·  %s" % _km(p.distance_to(tp))
	var need := need_text(active)
	if need != "":
		return "%s  ·  needs %s" % [active.title.to_upper(), need]
	match String(active.type):
		"haul":
			return ("Hitch the %s" % String(active.trailer.spec.name).to_lower() if active.stage == 0 else "Deliver to %s" % active.dest_name) + dist
		"tow":
			return ("Back up to the broken-down car and HITCH" if active.stage == 0 else "Tow it to the garage at Juniper Junction") + dist
		"dust":
			var pc := 100.0 * float(active.done) / maxf(1.0, float(active.cells.size()) * DUST_DONE)
			var inside := Vector2(p.x - active.center.x, p.z - active.center.z).length() < DUST_R
			return "Crop dusting %d%%" % mini(99, roundi(pc)) + ("  ·  fly low with SPRAY on" if inside else dist)
		"salt":
			var n: int = active.salted.count(true)
			return "Salted %d / %d  ·  fly low along the road with SPRAY on" % [n, active.marks.size()] + dist
	return ""


func _km(d: float) -> String:
	return "%d m" % (roundi(d / 10.0) * 10) if d < 1000.0 else "%.1f km" % (d / 1000.0)


func _physics_process(dt: float) -> void:
	if car == null:
		return
	# the sprayer
	var agl := car.global_position.y - maxf(WorldData.ground_height(car.global_position.x, car.global_position.z), WorldData.water_level_at(car.global_position.x, car.global_position.z))
	var spray_on := spraying and car.is_plane and car.wheels_down == 0
	_spray.emitting = spray_on
	if spray_on:
		_spray.global_position = car.global_transform * Vector3(0, 0.4, car.rear_z * 0.35)
		_spray.color = Color(0.95, 0.97, 1.0, 0.7) if String(active.get("type", "")) == "salt" else Color(0.75, 0.95, 0.6, 0.6)
	var working := spray_on and agl < SPRAY_AGL
	_blink += dt
	if active.is_empty():
		return
	var p := car.global_position
	match String(active.type):
		"haul":
			var t: Trailer = active.trailer
			if not is_instance_valid(t):
				cancel()
				return
			active.stage = 1 if game.trailers.hitched == t else 0
			if active.stage == 1 and t.global_position.distance_to(active.dest) < DELIVER_R and car.speed_kmh() < 5.0:
				_finish()
		"tow":
			var t: Trailer = active.get("car")
			if not is_instance_valid(t):
				cancel()
				return
			active.stage = 1 if game.trailers.hitched == t else 0
			if active.stage == 1 and t.global_position.distance_to(active.dest) < DELIVER_R and car.speed_kmh() < 5.0:
				game.trailers.unhitch()
				_finish()
		"dust":
			if working:
				var rel := Vector2(p.x - active.center.x, p.z - active.center.z) / DUST_CELL
				var key := Vector2i(roundi(rel.x), roundi(rel.y))
				# the spray swath covers the cell under the plane and its neighbours across the track
				for dx in [-1, 0, 1]:
					for dz in [-1, 0, 1]:
						var k2 := key + Vector2i(dx, dz)
						if active.cells.has(k2) and not active.cells[k2] and (dx == 0 or dz == 0):
							active.cells[k2] = true
							active.done += 1
				if float(active.done) >= float(active.cells.size()) * DUST_DONE:
					_finish()
		"salt":
			if working:
				for k in active.marks.size():
					if not active.salted[k] and Vector2(p.x - active.marks[k].x, p.z - active.marks[k].z).length() < SALT_R:
						active.salted[k] = true
						_markers[k].material_override = _mat_done
				if not active.salted.has(false):
					_finish()


func _process(_dt: float) -> void:
	var tp = target()
	_beacon.visible = tp != null
	# no need for the pillar once you are over the patch you're dusting
	if tp != null and String(active.get("type", "")) == "dust" and Vector2(car.global_position.x - (tp as Vector3).x, car.global_position.z - (tp as Vector3).z).length() < DUST_R:
		_beacon.visible = false
	if tp != null:
		var v: Vector3 = tp
		_beacon.global_position = Vector3(v.x, v.y + 65.0, v.z)   # the 140 m pillar is centred
	# hazard lights on a broken-down car
	if active.has("car") and is_instance_valid(active.car):
		for n in (active.car as Node).get_children():
			if n.has_meta("hazard"):
				(n as Node3D).visible = fmod(_blink, 1.0) < 0.5


# ------------------------------------------------------------------------------ places
## Patches of island with the most trees (from the world's tree MultiMeshes), well apart.
func _find_forests() -> void:
	var counts := {}
	if game.world == null:
		return
	for id in TREES:
		for p in PackLib.positions(game.world, id):
			var k := Vector2i(floori(p.x / 120.0), floori(p.z / 120.0))
			counts[k] = int(counts.get(k, 0)) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a, b) -> bool: return counts[a] > counts[b])
	for k in keys:
		if counts[k] < 40 or _forests.size() >= 8:
			break
		var c := Vector3((k.x + 0.5) * 120.0, 0, (k.y + 0.5) * 120.0)
		if not WorldData.in_world(c.x, c.z, 150.0):
			continue
		var ok := true
		for f in _forests:
			if Vector2(f.x - c.x, f.z - c.z).length() < 250.0:
				ok = false
		if ok:
			c.y = WorldData.ground_height(c.x, c.z)
			_forests.append(c)


## Runs of road at least SALT_MARKS markers long above the snow line.
func _find_icy_roads() -> void:
	for r in WorldData.roads:
		var p: PackedVector3Array = r.p
		var start := -1
		for i in p.size():
			var icy := p[i].y > WorldData.snow_line(p[i].z) and (r.span as PackedByteArray)[i] == 0
			if icy and start < 0:
				start = i
			if (not icy or i == p.size() - 1) and start >= 0:
				var length := 0.0
				for j in range(start + 1, i + 1):
					length += p[j].distance_to(p[j - 1])
				if length > SALT_STEP * (SALT_MIN - 1):
					_icy.append([r, start, i])
				start = -1


# ------------------------------------------------------------------------------ looks
func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m


func _light_pillar(c: Color, r: float, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.6
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.material_override = _glow(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


func _marker(p: Vector3, r: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p + Vector3.UP * (h * 0.5 + 0.15)
	_markers.append(mi)


func _clear_markers() -> void:
	for m in _markers:
		m.queue_free()
	_markers.clear()


## Two blinking orange lamps on a broken-down car.
func _hazards(t: Trailer) -> void:
	var m := _glow(Color(1.0, 0.6, 0.1, 0.95))
	for x in [-1.0, 1.0]:
		for z in [t.size.z * -0.48, t.size.z * 0.48]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.14
			sm.height = 0.28
			mi.mesh = sm
			mi.material_override = m
			mi.position = Vector3(x * t.size.x * 0.42, t.size.y * 0.45, z)
			mi.set_meta("hazard", true)
			t.add_child(mi)
