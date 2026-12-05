class_name GameAudio
extends Node
## Mixes the synthesized loops (engine layers, tires, wind, gravel, nature, surf, cave) from the car's state.

var car: Car
var eng_low: AudioStreamPlayer
var eng_high: AudioStreamPlayer
var tire: AudioStreamPlayer
var wind: AudioStreamPlayer
var rumble: AudioStreamPlayer
var birds: AudioStreamPlayer
var crickets: AudioStreamPlayer
var waves: AudioStreamPlayer
var cave: AudioStreamPlayer
var _shots: Array[AudioStreamPlayer] = []
var _horn_hold := 0.0
var _vol := {}


func _ready() -> void:
	eng_low = _loop("engine_low")
	eng_high = _loop("engine_high")
	tire = _loop("tires")
	wind = _loop("wind")
	rumble = _loop("rumble")
	birds = _loop("birds")
	crickets = _loop("crickets")
	waves = _loop("waves")
	cave = _loop("cave")
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_shots.append(p)
	if car != null:
		car.impact.connect(func(i: float) -> void: play("thud", clampf(i / 12.0, 0.0, 1.0)))
		car.landed.connect(func(a: float) -> void:
			if a > 0.4:
				play("thud", clampf(a * 0.5, 0.0, 1.0)))


func _loop(name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://world/audio/" + name + ".res")
	p.volume_db = -80.0
	add_child(p)
	p.play()
	_vol[p] = 0.0
	return p


func play(name: String, volume: float) -> void:
	if volume <= 0.01:
		return
	for p in _shots:
		if not p.playing:
			p.stream = load("res://world/audio/" + name + ".res")
			p.volume_db = linear_to_db(volume)
			p.play()
			return


func chime() -> void:
	play("chime", 0.9)


func horn() -> void:
	if _horn_hold <= 0.0:
		play("horn", 0.9)
		_horn_hold = 0.45


func _mix(p: AudioStreamPlayer, target: float, rate: float) -> void:
	var v: float = lerpf(_vol[p], target, clampf(rate, 0.0, 1.0))
	_vol[p] = v
	p.volume_db = linear_to_db(maxf(v, 0.0001))


func _process(dt: float) -> void:
	AudioServer.set_bus_mute(0, not Settings.get_v("sound"))
	_horn_hold -= dt
	if car == null:
		return
	var rpm := car.rpm
	var thr := maxf(car.throttle_in, car.brake_in * (1.0 if car.reversing else 0.0))
	var hi_mix := clampf(inverse_lerp(2600.0, 4800.0, rpm), 0.0, 1.0)
	eng_low.pitch_scale = clampf(rpm / 1350.0, 0.5, 2.9)
	eng_high.pitch_scale = clampf(rpm / 3100.0, 0.6, 2.6)
	var load := 0.55 + thr * 0.45
	_mix(eng_low, (1.0 - hi_mix * 0.7) * 0.55 * load, dt * 8.0)
	_mix(eng_high, hi_mix * 0.42 * load, dt * 8.0)
	var hard := car.main_surface == WorldData.S.ASPHALT or car.main_surface == WorldData.S.CONCRETE
	var spd := absf(car.speed)
	var squeal := car.slip if car.wheels_down > 0 and hard else 0.0
	_mix(tire, squeal * 0.5, dt * 10.0)
	tire.pitch_scale = 0.9 + clampf(spd / 30.0, 0.0, 1.0) * 0.25
	_mix(wind, clampf(spd / 40.0, 0.0, 1.0) * 0.5 + 0.05, dt * 3.0)
	wind.pitch_scale = 0.8 + clampf(spd / 40.0, 0.0, 1.0) * 0.6
	var rough := clampf(spd / 18.0, 0.0, 1.0) if car.wheels_down > 0 and not hard else 0.0
	_mix(rumble, rough * 0.45 + (0.3 if car.in_water else 0.0), dt * 6.0)
	rumble.pitch_scale = 0.7 + clampf(spd / 25.0, 0.0, 1.0) * 0.6
	# ambience by place and time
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
