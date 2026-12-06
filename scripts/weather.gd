class_name Weather
extends Node3D
## Changing weather: clear, cloudy, overcast, rain, storm and fog, each lasting a few minutes and
## blending into the next over about half a minute. It drives four numbers that the sky, the light
## and the world shaders read (shader global br_weather):
##   x cloud  0 sunny .. 1 fully overcast (dims the sun, greys the sky, softens shadows)
##   y rain   0 .. 1 (rain streaks around the camera, rain sound; snow instead up in the snow)
##   z fog    0 .. 1 (pulls the fog in close)
##   w wet    0 .. 1 (roads and ground go darker and pick up a sheen; dries slowly after rain)
## Setting "weather" off keeps it clear. Storms add lightning flashes.

const STATES := {
	"clear":    {"cloud": 0.0,  "rain": 0.0,  "fog": 0.0,  "w": 38},
	"cloudy":   {"cloud": 0.45, "rain": 0.0,  "fog": 0.0,  "w": 24},
	"overcast": {"cloud": 0.85, "rain": 0.0,  "fog": 0.15, "w": 12},
	"rain":     {"cloud": 0.9,  "rain": 0.6,  "fog": 0.25, "w": 12},
	"storm":    {"cloud": 1.0,  "rain": 1.0,  "fog": 0.35, "w": 6},
	"fog":      {"cloud": 0.6,  "rain": 0.0,  "fog": 1.0,  "w": 8},
}

var car: Car
var cam: Camera3D
var state := "clear"
var cloud := 0.0
var rain := 0.0
var fog := 0.0
var wet := 0.0
var flash := 0.0          # lightning, 0..1, decays fast
var _timer := 0.0
var _bolt_timer := 8.0
var _rain_ps: GPUParticles3D
var _rng := RandomNumberGenerator.new()
var _cloud_mat: ShaderMaterial


func _ready() -> void:
	_rng.randomize()
	_timer = _rng.randf_range(180.0, 300.0)   # the first few minutes are always clear
	_rain_ps = _make_rain()
	_push()


func set_state(s: String, instant := false) -> void:
	if not STATES.has(s):
		return
	state = s
	if instant:
		var t: Dictionary = STATES[s]
		cloud = t.cloud
		rain = t.rain
		fog = t.fog
		wet = 1.0 if rain > 0.0 else 0.0
		_push()


func label() -> String:
	return {"clear": "Clear", "cloudy": "Cloudy", "overcast": "Overcast", "rain": "Rain", "storm": "Storm", "fog": "Fog"}[state]


func _pick_next() -> String:
	var total := 0
	for k in STATES:
		if k != state:
			total += STATES[k].w
	var r := _rng.randi_range(0, total - 1)
	for k in STATES:
		if k == state:
			continue
		r -= STATES[k].w
		if r < 0:
			return k
	return "clear"


func _process(dt: float) -> void:
	if not bool(Settings.get_v("weather")):
		if state != "clear":
			state = "clear"
	else:
		_timer -= dt
		if _timer <= 0.0:
			state = _pick_next()
			# wet and stormy spells are shorter than fair ones
			_timer = _rng.randf_range(150.0, 260.0) if STATES[state].rain > 0.0 else _rng.randf_range(220.0, 420.0)
	var t: Dictionary = STATES[state]
	var k := dt / 30.0   # about half a minute to change over
	cloud = move_toward(cloud, t.cloud, k)
	fog = move_toward(fog, t.fog, k)
	# rain starts once the clouds are in, and stops before they clear
	var rain_target: float = t.rain if cloud > 0.75 else 0.0
	rain = move_toward(rain, rain_target, k * 1.4)
	wet = move_toward(wet, 1.0 if rain > 0.15 else 0.0, dt / (20.0 if rain > 0.15 else 120.0))
	# lightning in storms
	flash = maxf(0.0, flash - dt * 5.0)
	if rain > 0.8:
		_bolt_timer -= dt
		if _bolt_timer <= 0.0:
			_bolt_timer = _rng.randf_range(9.0, 26.0)
			flash = 1.0
			if Game.inst != null and Game.inst.audio != null:
				Game.inst.audio.thunder(_rng.randf_range(0.6, 2.4))
	_push()
	_update_rain()


func _push() -> void:
	RenderingServer.global_shader_parameter_set("br_weather", Vector4(cloud, rain, fog, wet))
	# the drifting clouds go grey and heavy
	if _cloud_mat == null:
		_cloud_mat = load("res://materials/cloud.tres")
	var v := 1.0 - cloud * 0.55 - rain * 0.2
	_cloud_mat.set_shader_parameter("tint", Vector4(v, v, v * 1.04, 1.0))
	_cloud_mat.set_shader_parameter("glow_boost", 0.12 * (1.0 - cloud))


# ------------------------------------------------------------------------------ rain streaks
func _make_rain() -> GPUParticles3D:
	var ps := GPUParticles3D.new()
	ps.amount = 1400
	ps.lifetime = 0.9
	ps.local_coords = false
	ps.amount_ratio = 0.0
	ps.emitting = false
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 60, 80))
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.75)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	q.material = mat
	ps.draw_pass_1 = q
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(22, 1, 22)
	m.direction = Vector3(0.12, -1.0, -0.06)
	m.spread = 3.0
	m.initial_velocity_min = 24.0
	m.initial_velocity_max = 30.0
	m.gravity = Vector3.ZERO
	m.color = Color(0.78, 0.84, 0.95, 0.42)
	m.scale_min = 0.8
	m.scale_max = 1.2
	ps.process_material = m
	add_child(ps)
	return ps


func _update_rain() -> void:
	if car == null:
		return
	var p := car.global_position
	var c := cam.global_position if cam != null else p
	var inside := car.in_tunnel
	# up in the snow it snows instead (the ambient snow particles pick that up from br_weather)
	var sl := WorldData.snow_line(p.z)
	var snowy := maxf(smoothstep(300.0, 420.0, -p.z), smoothstep(sl - 10.0, sl + 10.0, p.y))
	var r := 0.0 if inside or Settings.get_v("safe") else rain * (1.0 - snowy)
	_rain_ps.emitting = r > 0.01
	_rain_ps.amount_ratio = clampf(r, 0.0, 1.0)
	# keep the box over the camera and a little ahead of the car so you drive into it
	var fwd := -car.global_basis.z
	_rain_ps.global_position = c + Vector3(0, 14, 0) + fwd * clampf(car.speed, 0.0, 40.0) * 0.35
