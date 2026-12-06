class_name GameAudio
extends Node
## Engine, tires, wind and impacts from the vehicle sound pack (res://sfx), mixed from the car's
## state, plus the island's synthesized nature loops (birds, crickets, surf, cave).
## Engines crossfade four recorded RPM layers (idle/low/mid/high) with a decel loop off-throttle.
## If the sound pack is missing, the synthesized engine from the world bake is used instead.

const SFX := "res://sfx/"
const LAYER_RPM := [900.0, 2000.0, 3600.0, 5400.0]
const ENGINES := {
	"wagon": {"set": "car", "horn": "car_horn_short_01", "shift": "car_gear_shift"},
	"van": {"set": "van", "horn": "vintage_horn", "shift": "car_gear_shift"},
	"v8": {"set": "muscle_car", "horn": "car_horn_double", "shift": "car_gear_shift"},
	"small": {"set": "rally_car", "horn": "small_car_horn", "shift": "car_gear_shift", "pops": true},
	"sport": {"set": "sports_car", "horn": "car_horn_high", "shift": "car_gear_shift", "pops": true},
	"diesel": {"set": "truck", "horn": "truck_air_horn_01", "shift": ""},
	"atv": {"single": "atv_loop", "horn": "scooter_horn", "shift": ""},
	"bike": {"set": "dirt_bike", "horn": "motorbike_horn", "shift": "motorbike_gear_shift"},
	"sportbike": {"set": "motorbike", "horn": "motorbike_horn", "shift": "motorbike_gear_shift", "pops": true},
	# the packs have no aircraft engines: a low-pitched quad loop drones like a propeller, and a
	# high engine loop whines like a jet (Car keeps plane rpm low so the pitch stays down)
	"prop": {"single": "atv_loop", "horn": "car_horn_short_01", "shift": ""},
	"jet": {"single": "car_high_loop", "horn": "truck_air_horn_02", "shift": ""},
}
const ROLL := {
	WorldData.S.ASPHALT: "asphalt_roll_loop", WorldData.S.CONCRETE: "asphalt_roll_loop",
	WorldData.S.WOOD: "asphalt_roll_loop", WorldData.S.ICE: "asphalt_roll_loop",
	WorldData.S.GRAVEL: "gravel_roll_loop", WorldData.S.ROCK: "gravel_roll_loop",
	WorldData.S.DIRT: "dirt_roll_loop", WorldData.S.GRASS: "grass_roll_loop",
	WorldData.S.SNOW: "snow_roll_loop", WorldData.S.SAND: "sand_roll_loop",
}

var car: Car
var has_pack := false
var layers: Array[AudioStreamPlayer] = []   # idle, low, mid, high
var _was_misfire := false
var _grind_timer := 0.0
var decel: AudioStreamPlayer
var single: AudioStreamPlayer               # one-loop engines (quad bike)
var squeal: AudioStreamPlayer
var rolls := {}                             # loop name -> player
var wind_lo: AudioStreamPlayer
var wind_hi: AudioStreamPlayer
var birds: AudioStreamPlayer
var crickets: AudioStreamPlayer
var waves: AudioStreamPlayer
var cave: AudioStreamPlayer
var rain_loop: AudioStreamPlayer
# synthesized fallback (no sound pack)
var eng_low: AudioStreamPlayer
var eng_high: AudioStreamPlayer
var tire: AudioStreamPlayer
var rumble: AudioStreamPlayer
var _shots: Array[AudioStreamPlayer] = []
var _horn_hold := 0.0
var _vol := {}
var _profile: Dictionary = {}
var _last_gear := 1
var _was_water := false
var _pop_timer := 0.0


func _ready() -> void:
	has_pack = ResourceLoader.exists(SFX + "car_idle_loop.ogg")
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_shots.append(p)
	if has_pack:
		for i in 4:
			layers.append(_loop_player())
		decel = _loop_player()
		single = _loop_player()
		squeal = _loop(SFX + "tyre_squeal_loop.ogg")
		for n in ROLL.values():
			if not rolls.has(n):
				rolls[n] = _loop(SFX + n + ".ogg")
		wind_lo = _loop(SFX + "wind_slow_loop.ogg")
		wind_hi = _loop(SFX + "wind_fast_loop.ogg")
	else:
		eng_low = _loop("res://world/audio/engine_low.res")
		eng_high = _loop("res://world/audio/engine_high.res")
		tire = _loop("res://world/audio/tires.res")
		wind_lo = _loop("res://world/audio/wind.res")
		rumble = _loop("res://world/audio/rumble.res")
	birds = _loop("res://world/audio/birds.res")
	crickets = _loop("res://world/audio/crickets.res")
	waves = _loop("res://world/audio/waves.res")
	cave = _loop("res://world/audio/cave.res")
	if car != null:
		car.impact.connect(_on_impact)
		car.landed.connect(_on_landed)
		car.vehicle_changed.connect(_on_vehicle)
		_on_vehicle(true)


static func _stream(path: String) -> AudioStream:
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis and path.ends_with("_loop.ogg"):
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamWAV:
		# Godot 4.5 reads the sample at loop_end before wrapping; keep that inside the buffer
		# (one sample past the end crashes the Android audio thread)
		var w := s as AudioStreamWAV
		if w.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			var frames := w.data.size() / ((2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if w.stereo else 1))
			if w.loop_end >= frames:
				w.loop_end = frames - 1
	return s


func _loop_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = -80.0
	add_child(p)
	_vol[p] = 0.0
	return p


func _loop(path: String) -> AudioStreamPlayer:
	var p := _loop_player()
	p.stream = _stream(path)
	p.play()
	p.stream_paused = true
	return p


func _set_loop(p: AudioStreamPlayer, path: String) -> void:
	p.stop()
	p.stream = _stream(path) if path != "" else null
	if p.stream != null:
		p.play()
		p.stream_paused = true
	_vol[p] = 0.0


func _on_vehicle(quiet := false) -> void:
	if not has_pack:
		return
	var spec := car.spec
	_profile = ENGINES.get(spec.get("sound", "wagon"), ENGINES.wagon)
	if _profile.has("set"):
		var names := ["idle", "low", "mid", "high"]
		for i in 4:
			_set_loop(layers[i], SFX + "%s_%s_loop.ogg" % [_profile.set, names[i]])
		_set_loop(decel, SFX + "%s_decel_loop.ogg" % _profile.set)
		_set_loop(single, "")
	else:
		for i in 4:
			_set_loop(layers[i], "")
		_set_loop(decel, "")
		_set_loop(single, SFX + _profile.single + ".ogg")
	if not quiet and car.morphing <= 0.0 and _profile.has("set"):
		play(_profile.set + "_start", 0.8)


func play(name: String, volume: float, pitch := 1.0) -> void:
	if volume <= 0.01:
		return
	var path := (SFX + name + ".ogg") if has_pack else ("res://world/audio/" + name + ".res")
	if not ResourceLoader.exists(path):
		return
	for p in _shots:
		if not p.playing:
			p.stream = load(path)
			p.volume_db = linear_to_db(volume)
			p.pitch_scale = pitch
			p.play()
			return


func chime() -> void:
	var p := _shots[0]
	for s in _shots:
		if not s.playing:
			p = s
			break
	p.stream = load("res://world/audio/chime.res")
	p.volume_db = linear_to_db(0.9)
	p.pitch_scale = 1.0
	p.play()


## Coin pickup: a short bright two-note ding, synthesized once. Pickups close together climb in
## pitch a little, like a string of coins should.
var _coin_wav: AudioStreamWAV
var _coin_last := 0.0
var _coin_step := 0


func coin() -> void:
	if _coin_wav == null:
		var rate := 22050
		var n := int(rate * 0.32)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var t := float(i) / rate
			var f := 1318.5 if t < 0.07 else 1975.5
			var env := exp(-t * (30.0 if t < 0.07 else 11.0)) * minf(1.0, t * 400.0)
			var v := sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.0 * t) * 0.15
			data.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 26000.0))
		_coin_wav = AudioStreamWAV.new()
		_coin_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_coin_wav.mix_rate = rate
		_coin_wav.data = data
	var now := Time.get_ticks_msec() / 1000.0
	_coin_step = mini(_coin_step + 1, 6) if now - _coin_last < 0.5 else 0
	_coin_last = now
	var p := _shots[0]
	for s in _shots:
		if not s.playing:
			p = s
			break
	p.stream = _coin_wav
	p.volume_db = linear_to_db(0.55)
	p.pitch_scale = 1.0 + _coin_step * 0.04
	p.play()


## The mid-drive vehicle switch: an airy whoosh that sweeps up, with a soft bright shimmer on top.
var _morph_wav: AudioStreamWAV


func morph() -> void:
	if not bool(Settings.get_v("sound")):
		return
	if _morph_wav == null:
		var rate := 22050
		var n := int(rate * 0.6)
		var data := PackedByteArray()
		data.resize(n * 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var lp := 0.0
		var lp2 := 0.0
		var ph := 0.0
		for i in n:
			var t := float(i) / rate
			var u := t / 0.6
			# band of noise whose center sweeps up: a one-pole low-pass minus a slower one
			var k := lerpf(0.04, 0.45, u * u)
			var w := rng.randf() * 2.0 - 1.0
			lp += (w - lp) * k
			lp2 += (lp - lp2) * k * 0.25
			var env := sin(PI * minf(u * 1.3, 1.0)) * (1.0 - u * 0.4)
			ph += TAU * lerpf(700.0, 1900.0, u) / rate
			var shimmer := sin(ph) * 0.18 * exp(-absf(u - 0.45) * 6.0)
			var v := (lp - lp2) * 2.4 + shimmer
			data.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 24000.0))
		_morph_wav = AudioStreamWAV.new()
		_morph_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_morph_wav.mix_rate = rate
		_morph_wav.data = data
	var p := _shots[0]
	for s in _shots:
		if not s.playing:
			p = s
			break
	p.stream = _morph_wav
	p.volume_db = linear_to_db(0.7)
	p.pitch_scale = 1.0
	p.play()


## Rain: two seconds of soft noise (a hiss with a low patter under it) that loops seamlessly.
static func _rain_wav() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lo := 0.0
	var hi := 0.0
	var vals := PackedFloat32Array()
	vals.resize(n)
	for i in n:
		var w := rng.randf() * 2.0 - 1.0
		lo += (w - lo) * 0.05
		hi += (w - hi) * 0.5
		var drop := (rng.randf() * 2.0 - 1.0) * (1.0 if rng.randf() < 0.004 else 0.0)
		vals[i] = hi * 0.35 + lo * 0.9 + drop * 0.5
	# crossfade the ends so the loop has no click
	var fade := 2000
	for i in fade:
		var a := float(i) / fade
		vals[i] = vals[i] * a + vals[n - fade + i] * (1.0 - a)
	for i in n - fade:
		data.encode_s16(i * 2, int(clampf(vals[i], -1.0, 1.0) * 22000.0))
	data.resize((n - fade) * 2)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n - fade
	return w


## Distant thunder: a low rumble that swells and rolls off, a little later the further the bolt.
func thunder(delay: float) -> void:
	if not bool(Settings.get_v("sound")):
		return
	await get_tree().create_timer(delay).timeout
	var rate := 11025
	var n := int(rate * 3.2)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var lo := 0.0
	var lo2 := 0.0
	for i in n:
		var t := float(i) / rate
		lo += ((rng.randf() * 2.0 - 1.0) - lo) * 0.035
		lo2 += (lo - lo2) * 0.08
		var env := minf(1.0, t * 3.0) * exp(-t * 1.1) * (0.75 + 0.25 * sin(t * 7.0 + sin(t * 3.0) * 2.0))
		data.encode_s16(i * 2, int(clampf(lo2 * 9.0 * env, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	var p := _shots[0]
	for s in _shots:
		if not s.playing:
			p = s
			break
	p.stream = w
	p.volume_db = linear_to_db(0.8)
	p.pitch_scale = 1.0
	p.play()


func horn() -> void:
	if _horn_hold <= 0.0:
		var h: String = car.spec.get("horn", _profile.get("horn", "car_horn_short_01")) if has_pack else "horn"
		play(h, 0.9)
		_horn_hold = 0.45


func _on_impact(i: float) -> void:
	if not has_pack:
		play("thud", clampf(i / 12.0, 0.0, 1.0))
		return
	var k := clampf(i / 12.0, 0.0, 1.0)
	if i < 4.5:
		play("body_hit_0%d" % (randi() % 3 + 1), 0.35 + k * 0.5, randf_range(0.9, 1.1))
	elif i < 10.0:
		play("crash_wall_0%d" % (randi() % 2 + 1), 0.5 + k * 0.4, randf_range(0.92, 1.05))
	else:
		play("crash_heavy_01", 0.95)


func _on_landed(a: float) -> void:
	if a <= 0.4:
		return
	if not has_pack:
		play("thud", clampf(a * 0.5, 0.0, 1.0))
		return
	play("jump_land_0%d" % (randi() % 2 + 1), clampf(0.4 + a * 0.35, 0.0, 1.0))
	if a > 1.2:
		play("suspension_bottom_out", clampf(a * 0.4, 0.0, 0.9))


func _mix(p: AudioStreamPlayer, target: float, rate: float) -> void:
	if p == null or p.stream == null:
		return
	var v: float = lerpf(_vol[p], target, clampf(rate, 0.0, 1.0))
	_vol[p] = v
	# quiet loops stop decoding (saves battery)
	var quiet := v < 0.003
	if p.stream_paused != quiet:
		p.stream_paused = quiet
	p.volume_db = linear_to_db(maxf(v, 0.0001))


func _process(dt: float) -> void:
	AudioServer.set_bus_mute(0, not Settings.get_v("sound"))
	_horn_hold -= dt
	if car == null:
		return
	var spd := absf(car.speed)
	var hard := car.main_surface == WorldData.S.ASPHALT or car.main_surface == WorldData.S.CONCRETE
	if has_pack:
		_engine_pack(dt)
		# tires: squeal on hard ground, rolling noise per surface
		var squeal_k := car.slip if car.wheels_down > 0 and hard else 0.0
		_mix(squeal, squeal_k * 0.55, dt * 10.0)
		squeal.pitch_scale = 0.9 + clampf(spd / 30.0, 0.0, 1.0) * 0.2
		var roll_name: String = ROLL.get(car.main_surface, "asphalt_roll_loop")
		var roll_k := clampf(spd / 20.0, 0.0, 1.0) if car.wheels_down > 0 else 0.0
		for n in rolls:
			var target := roll_k * (0.32 if n == "asphalt_roll_loop" else 0.5) if n == roll_name else 0.0
			_mix(rolls[n], target, dt * 5.0)
			rolls[n].pitch_scale = 0.8 + clampf(spd / 35.0, 0.0, 1.0) * 0.5
		var w := clampf(spd / 45.0, 0.0, 1.0)
		_mix(wind_lo, (1.0 - w) * clampf(spd / 10.0, 0.0, 1.0) * 0.22 + 0.03, dt * 3.0)
		_mix(wind_hi, w * 0.42, dt * 3.0)
		if car.in_water and not _was_water and spd > 3.0:
			play("puddle_splash_0%d" % (randi() % 2 + 1), 0.8)
		_was_water = car.in_water
	else:
		_engine_synth(dt, spd, hard)
	_ambience(dt)


func _engine_pack(dt: float) -> void:
	var rpm := car.rpm
	var thr := maxf(car.throttle_in, car.brake_in * (1.0 if car.reversing else 0.0))
	var load := (0.6 + thr * 0.4) * (1.0 if car.engine_power() > 0.0 else 0.0)
	# a sick engine coughs and bangs
	if car.misfiring and not _was_misfire and randf() < 0.6:
		play("backfire_0%d" % (randi() % 2 + 1), 0.55, randf_range(0.85, 1.1))
	_was_misfire = car.misfiring
	# metal grinding along the ground
	_grind_timer -= dt
	if car.scraping > 0.35 and _grind_timer <= 0.0:
		_grind_timer = randf_range(0.12, 0.25)
		play("body_hit_0%d" % (randi() % 3 + 1), 0.12 + car.scraping * 0.2, randf_range(1.3, 1.7))
	var off := (1.0 - thr) * smoothstep(1700.0, 2600.0, rpm) if car.wheels_down > 0 else 0.0
	if _profile.has("set"):
		# crossfade the RPM layers (equal power between neighbours)
		var w := [0.0, 0.0, 0.0, 0.0]
		if rpm <= LAYER_RPM[0]:
			w[0] = 1.0
		elif rpm >= LAYER_RPM[3]:
			w[3] = 1.0
		else:
			for i in 3:
				if rpm >= LAYER_RPM[i] and rpm <= LAYER_RPM[i + 1]:
					var t: float = (rpm - LAYER_RPM[i]) / (LAYER_RPM[i + 1] - LAYER_RPM[i])
					w[i] = cos(t * PI * 0.5)
					w[i + 1] = sin(t * PI * 0.5)
		for i in 4:
			var p := layers[i]
			p.pitch_scale = clampf(rpm / LAYER_RPM[i], 0.65, 1.7)
			_mix(p, w[i] * load * 0.62 * (1.0 - off * 0.75), dt * 12.0)
		decel.pitch_scale = clampf(rpm / 3400.0, 0.6, 1.6)
		_mix(decel, off * 0.5, dt * 8.0)
	else:
		single.pitch_scale = clampf(0.75 + (rpm - 900.0) / 5200.0, 0.7, 1.9)
		_mix(single, load * 0.6, dt * 10.0)
	# gear changes and the odd pop off-throttle
	if car.gear > _last_gear and car.gear > 1 and _profile.get("shift", "") != "":
		play(_profile.shift, 0.45)
	_last_gear = car.gear
	_pop_timer -= dt
	if _profile.get("pops", false) and off > 0.6 and rpm > 3800.0 and _pop_timer <= 0.0 and randf() < dt * 1.5:
		play("backfire_0%d" % (randi() % 2 + 1), 0.4)
		_pop_timer = 1.2


func _engine_synth(dt: float, spd: float, hard: bool) -> void:
	var rpm := car.rpm
	var thr := maxf(car.throttle_in, car.brake_in * (1.0 if car.reversing else 0.0))
	var hi_mix := clampf(inverse_lerp(2600.0, 4800.0, rpm), 0.0, 1.0)
	eng_low.pitch_scale = clampf(rpm / 1350.0, 0.5, 2.9)
	eng_high.pitch_scale = clampf(rpm / 3100.0, 0.6, 2.6)
	var load := (0.55 + thr * 0.45) * (1.0 if car.engine_power() > 0.0 else 0.0)
	_mix(eng_low, (1.0 - hi_mix * 0.7) * 0.55 * load, dt * 8.0)
	_mix(eng_high, hi_mix * 0.42 * load, dt * 8.0)
	var squeal_k := car.slip if car.wheels_down > 0 and hard else 0.0
	_mix(tire, squeal_k * 0.5, dt * 10.0)
	tire.pitch_scale = 0.9 + clampf(spd / 30.0, 0.0, 1.0) * 0.25
	_mix(wind_lo, clampf(spd / 40.0, 0.0, 1.0) * 0.5 + 0.05, dt * 3.0)
	wind_lo.pitch_scale = 0.8 + clampf(spd / 40.0, 0.0, 1.0) * 0.6
	var rough := clampf(spd / 18.0, 0.0, 1.0) if car.wheels_down > 0 and not hard else 0.0
	_mix(rumble, rough * 0.45 + (0.3 if car.in_water else 0.0), dt * 6.0)
	rumble.pitch_scale = 0.7 + clampf(spd / 25.0, 0.0, 1.0) * 0.6


func _ambience(dt: float) -> void:
	var night := Game.inst.sky.night if Game.inst != null and Game.inst.sky != null else 0.0
	var p := car.global_position
	var w := WorldData.weights(p.x, p.z)
	var inside := car.in_tunnel
	var green := clampf(w[3] + w[1] + w[2] + w[4] * 0.6, 0.0, 1.0)
	_mix(birds, 0.0 if inside else (1.0 - night) * green * 0.32, dt)
	_mix(crickets, 0.0 if inside else night * clampf(green + w[0] * 0.5, 0.0, 1.0) * 0.28, dt)
	var coast := clampf(1.0 - WorldData.coast_dist(p.x, p.z) / 120.0, 0.0, 1.0)
	_mix(waves, 0.0 if inside else coast * 0.5, dt)
	_mix(cave, 0.35 if inside else 0.0, dt * 2.0)
	var wr: float = Game.inst.weather.rain if Game.inst != null and Game.inst.weather != null else 0.0
	if wr > 0.01 and rain_loop == null:
		rain_loop = _loop_player()
		rain_loop.stream = _rain_wav()
		rain_loop.play()
	if rain_loop != null:
		_mix(rain_loop, (0.12 if inside else 0.5) * wr, dt)
