class_name Fuel
extends Node3D
## Fuel around the island: the gas stations the towns already have (stop on the forecourt and
## pay coins to fill up) and red jerry cans along the roads (drive through one for a quarter tank;
## each comes back RESPAWN seconds later). Also the low-fuel warnings. The tank itself is
## Car.fuel; running dry stops the engine, and "Back on the road" tows you with a splash in it.

const FULL_COST := 100      # coins for an empty tank to full
const CAN_FUEL := 0.25
const CANS := 60
const RESPAWN := 600.0
const PICK_R := 3.4
const STATION_R := 14.0
const SEED := 20261207
const STOPS := 7            # roadside fuel stops added to the towns' own gas stations

var game: Game
var car: Car
var stations: Array[Vector3] = []
var can_pos := PackedVector3Array()
var can_back := PackedFloat32Array()
var can_nodes: Array[Node3D] = []
var at_station := -1            # index of the station you are parked at, or -1
var _clock := 0.0
var _check := 0.0
var _warned := 2                # 2 nothing yet, 1 warned at 20 %, 0 warned at 5 %
var _was_empty := false
var _near_station_msg := -1


func setup(g: Game) -> int:
	game = g
	car = g.car
	Car.load_fuel()
	if g.world != null:
		for n in g.world.find_children("gas_station", "MultiMeshInstance3D", true, false):
			var mmi := n as MultiMeshInstance3D
			for i in mmi.multimesh.instance_count:
				stations.append(mmi.global_transform * mmi.multimesh.get_instance_transform(i).origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_build_stops()
	var tries := 0
	while can_pos.size() < CANS and tries < CANS * 20 and not WorldData.roads.is_empty():
		tries += 1
		var r: Dictionary = WorldData.roads[rng.randi() % WorldData.roads.size()]
		var p: PackedVector3Array = r.p
		if p.size() < 3:
			continue
		var i := rng.randi_range(1, p.size() - 2)
		if (r.span as PackedByteArray)[i] != 0:
			continue
		var q := p[i] + Vector3.UP * 0.75
		var ok := true
		for o in can_pos:
			if o.distance_to(q) < 120.0:
				ok = false
				break
		if not ok:
			continue
		can_pos.append(q)
		var node := _make_can()
		node.position = q
		node.rotation.y = rng.randf() * TAU
		add_child(node)
		can_nodes.append(node)
	can_back.resize(can_pos.size())
	return stations.size()


## A jerry can: red body, a handle across the top and a yellow spout.
static var _can_meshes: Array[BoxMesh] = []


static func _make_can() -> Node3D:
	var root := Node3D.new()
	var k := 0
	for part in [
		[Vector3(0, 0, 0), Vector3(0.5, 0.62, 0.22), Color(0.85, 0.12, 0.08)],
		[Vector3(-0.08, 0.36, 0), Vector3(0.26, 0.08, 0.1), Color(0.55, 0.08, 0.05)],
		[Vector3(0.17, 0.38, 0), Vector3(0.08, 0.16, 0.08), Color(1.0, 0.82, 0.2)],
	]:
		if _can_meshes.size() <= k:
			var bm := BoxMesh.new()
			bm.size = part[1]
			var mat := StandardMaterial3D.new()
			mat.albedo_color = part[2]
			mat.emission_enabled = true
			mat.emission = (part[2] as Color) * 0.3
			bm.material = mat
			_can_meshes.append(bm)
		var mi := MeshInstance3D.new()
		mi.mesh = _can_meshes[k]
		mi.position = part[0]
		root.add_child(mi)
		k += 1
	return root


## Small roadside fuel stops (canopy, two pumps, a sign) beside the road near the places that
## have no gas station close by.
func _build_stops() -> void:
	var space := get_world_3d().direct_space_state
	var added := 0
	for pl in WorldData.places:
		if added >= STOPS:
			break
		var c := Vector3(pl.x, pl.ground, pl.z)
		var far := true
		for st in stations:
			if Vector2(st.x - c.x, st.z - c.z).length() < 350.0:
				far = false
				break
		if not far:
			continue
		var nr := WorldData.nearest_road(c)
		if nr.is_empty():
			continue
		var r: Dictionary = nr[0]
		var p: PackedVector3Array = r.p
		# walk along the road from the nearest point for a straight, flat, open bit
		for off in [0, 4, -4, 8, -8, 12, -12, 16, -16]:
			var i: int = clampi(nr[1] + off, 2, p.size() - 3)
			if (r.span as PackedByteArray)[i] != 0:
				continue
			var f := Vector3(p[i + 2].x - p[i - 2].x, 0, p[i + 2].z - p[i - 2].z)
			if f.length() < 2.0:
				continue
			f = f.normalized()
			var side := f.cross(Vector3.UP).normalized()
			var pos := p[i] + side * (float(r.half_width) + 9.0)
			var ok := true
			var ys := []
			for d in [Vector3.ZERO, f * 6.0, -f * 6.0, side * 4.0, -side * 4.0]:
				var q := PhysicsRayQueryParameters3D.create(pos + d + Vector3.UP * 40.0, pos + d + Vector3.DOWN * 40.0, 1)
				var hit := space.intersect_ray(q)
				if hit.is_empty() or (hit.normal as Vector3).y < 0.93:
					ok = false
					break
				ys.append((hit.position as Vector3).y)
			if not ok or ys.max() - ys.min() > 1.2 or absf(float(ys[0]) - p[i].y) > 2.5:
				continue
			pos.y = ys.min()
			_stop_mesh(pos, f)
			stations.append(pos)
			added += 1
			break


func _stop_mesh(pos: Vector3, f: Vector3) -> void:
	var root := StaticBody3D.new()
	root.set_meta("surface", "Concrete")
	add_child(root)
	root.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), pos)
	var white := Color(0.93, 0.93, 0.9)
	var red := Color(0.86, 0.16, 0.12)
	var grey := Color(0.55, 0.56, 0.58)
	var parts := [
		# [centre, size, colour, solid]
		[Vector3(0, 0.05, 0), Vector3(9.0, 0.12, 15.0), grey, false],
		[Vector3(0, 4.9, 0), Vector3(8.0, 0.55, 11.0), white, false],
		[Vector3(0, 4.55, 0), Vector3(8.1, 0.18, 11.1), red, false],
		[Vector3(-3.6, 2.4, -4.8), Vector3(0.35, 4.8, 0.35), white, true],
		[Vector3(3.6, 2.4, -4.8), Vector3(0.35, 4.8, 0.35), white, true],
		[Vector3(-3.6, 2.4, 4.8), Vector3(0.35, 4.8, 0.35), white, true],
		[Vector3(3.6, 2.4, 4.8), Vector3(0.35, 4.8, 0.35), white, true],
		[Vector3(0, 0.25, -2.2), Vector3(1.4, 0.5, 1.0), grey, true],
		[Vector3(0, 1.1, -2.2), Vector3(0.9, 1.3, 0.6), red, true],
		[Vector3(0, 0.25, 2.2), Vector3(1.4, 0.5, 1.0), grey, true],
		[Vector3(0, 1.1, 2.2), Vector3(0.9, 1.3, 0.6), red, true],
		[Vector3(-5.6, 3.0, -7.5), Vector3(0.25, 6.0, 0.25), grey, true],
		[Vector3(-5.6, 6.2, -7.5), Vector3(0.3, 1.6, 2.6), red, false],
	]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[1]
		var m := StandardMaterial3D.new()
		m.albedo_color = pt[2]
		m.roughness = 0.8
		bm.material = m
		mi.mesh = bm
		mi.position = pt[0]
		root.add_child(mi)
		if pt[3]:
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = pt[1]
			cs.shape = b
			cs.position = pt[0]
			root.add_child(cs)
	var lbl := Label3D.new()
	lbl.text = "FUEL"
	lbl.font_size = 96
	lbl.outline_size = 18
	lbl.modulate = Color.WHITE
	lbl.position = Vector3(-5.42, 6.2, -7.5)
	lbl.rotation.y = PI * 0.5
	root.add_child(lbl)
	var lbl2 := lbl.duplicate() as Label3D
	lbl2.position = Vector3(-5.78, 6.2, -7.5)
	lbl2.rotation.y = -PI * 0.5
	root.add_child(lbl2)


func nearest_station(p: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in stations.size():
		var d := Vector2(stations[i].x - p.x, stations[i].z - p.z).length()
		if d < bd:
			bd = d
			best = i
	return best


## "420 m north-east" to the nearest station, or "" when there is none.
func station_hint(p: Vector3) -> String:
	var i := nearest_station(p)
	if i < 0:
		return ""
	var d := Vector2(stations[i].x - p.x, stations[i].z - p.z)
	var dirs := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var ang := fposmod(atan2(d.x, -d.y), TAU)
	return "%d m %s" % [roundi(d.length() / 10.0) * 10, dirs[int(round(ang / (TAU / 8.0))) % 8]]


func fill_cost() -> int:
	return int(ceil((1.0 - Car.fuel) * FULL_COST))


## Pays for as much fuel as your coins cover. Returns a message for the HUD.
func fill() -> String:
	var cost := fill_cost()
	if cost <= 0:
		return "The tank is already full"
	var pay := mini(cost, Wallet.coins())
	if pay <= 0:
		return "No coins for fuel. Pick up coins, or find a jerry can"
	Wallet.add(-pay)
	Car.add_fuel(float(pay) / FULL_COST)
	game.hud.set_coins(Wallet.coins(), true)
	_warned = 2
	return ("Filled up for %d coins" % pay) if pay == cost else ("Put in %d coins' worth (%d%%)" % [pay, roundi(Car.fuel * 100.0)])


func _physics_process(dt: float) -> void:
	if car == null:
		return
	_clock += dt
	_check -= dt
	if _check > 0.0:
		return
	_check = 0.15
	var p := car.global_position
	# jerry cans
	for i in can_pos.size():
		if can_back[i] > 0.0:
			if _clock >= can_back[i]:
				can_back[i] = 0.0
				can_nodes[i].visible = true
			continue
		if p.distance_squared_to(can_pos[i]) < PICK_R * PICK_R and Car.fuel < 0.995:
			Car.add_fuel(CAN_FUEL)
			can_back[i] = _clock + RESPAWN
			can_nodes[i].visible = false
			game.hud.show_toast("Jerry can: fuel %d%%" % roundi(Car.fuel * 100.0), 1.6)
			game.audio.chime()
			_warned = 2
	# stations: parked on the forecourt
	at_station = -1
	var si := nearest_station(p)
	if si >= 0 and Vector2(stations[si].x - p.x, stations[si].z - p.z).length() < STATION_R and absf(stations[si].y - p.y) < 6.0:
		if _near_station_msg != si and Car.fuel < 0.95:
			game.hud.show_toast("Gas station: stop to fill up", 2.0)
		_near_station_msg = si
		if car.speed_kmh() < 4.0:
			at_station = si
	else:
		_near_station_msg = -1
	# warnings
	var f := Car.fuel
	if f <= 0.0 and not _was_empty:
		var hint := station_hint(p)
		game.hud.show_toast("Out of fuel. " + ("Gas station " + hint if hint != "" else "Find a jerry can") + ", or menu > Back on the road for a tow", 4.0)
	_was_empty = f <= 0.0
	if f < 0.05 and _warned > 0:
		_warned = 0
		game.hud.show_toast("Fuel nearly gone! Gas station " + station_hint(p), 3.0)
	elif f < 0.2 and _warned > 1:
		_warned = 1
		game.hud.show_toast("Low fuel. Gas station " + station_hint(p), 3.0)


func _process(dt: float) -> void:
	# spin the nearby cans
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	for i in can_nodes.size():
		var n := can_nodes[i]
		if n.visible and cp.distance_squared_to(n.position) < 140.0 * 140.0:
			n.rotation.y += dt * 1.6
			n.position.y = can_pos[i].y + sin(_clock * 2.0 + i) * 0.12
