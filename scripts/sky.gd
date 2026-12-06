class_name DayNight
extends Node
## Day/night cycle: sun & moon light, sky gradient, ambient, fog and the global shader inputs.

var sun: DirectionalLight3D
var env: Environment
var car: Node3D
var weather: Weather
var time_of_day := 15.6
var night := 0.0
var sun_elevation := 0.0
var region_fog := 0.0
var _save_timer := 0.0
const FOG_START := 95.0
const FOG_END := 600.0


func _ready() -> void:
	time_of_day = Settings.get_time()
	if time_of_day < 0.0 or time_of_day > 24.0:
		time_of_day = 15.6


func day_minutes() -> float:
	match int(Settings.get_v("dayspeed")):
		0: return 0.0
		2: return 6.0
	return 18.0


func _process(dt: float) -> void:
	var mins := day_minutes()
	if mins > 0.0:
		var rate := 24.0 / (mins * 60.0)
		if time_of_day < 5.5 or time_of_day > 20.5:
			rate *= 1.6   # nights pass a little quicker than days
		time_of_day = fposmod(time_of_day + rate * dt, 24.0)
	_save_timer -= dt
	if _save_timer <= 0.0:
		_save_timer = 5.0
		Settings.set_time(time_of_day)
	apply(dt)


func skip_ahead(hours: float) -> void:
	time_of_day = fposmod(time_of_day + hours, 24.0)
	apply(0.0)


func set_time(h: float) -> void:
	time_of_day = h
	apply(0.0)


func clock_text() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	var h12 := 12 if h % 12 == 0 else h % 12
	return "%d:%02d %s" % [h12, m, "AM" if h < 12 else "PM"]


static func _rot_y_unity(v: Vector3, deg: float) -> Vector3:
	# Unity's Quaternion.Euler(0, deg, 0) * v (left-handed)
	var a := deg_to_rad(deg)
	return Vector3(v.x * cos(a) + v.z * sin(a), v.y, -v.x * sin(a) + v.z * cos(a))


## Sun shadows. Two cascades: a sharp one for the first stretch around the car and a coarser one
## behind it, blended so the seam doesn't show. level 2 = high quality, 1 = normal, 0 = safe mode.
static func shadow_quality(sun: DirectionalLight3D, level: int) -> void:
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if level == 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.3
	sun.directional_shadow_blend_splits = level > 0
	sun.directional_shadow_max_distance = [40.0, 60.0, 85.0][level]
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.6
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][level], true)


static func _gp(name: String, v) -> void:
	RenderingServer.global_shader_parameter_set(name, v)


static func _c4(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)


func apply(dt: float) -> void:
	# sun travels east -> south -> west; elevation peaks at noon (computed in the generator's axes, then z flipped)
	var t := time_of_day / 24.0
	var ang := (t - 0.25) * TAU
	var elev := sin(ang)
	var su := Vector3(cos(ang) * 0.82, elev * 0.86, -0.42 + elev * 0.1).normalized()
	su = _rot_y_unity(su, -20.0)
	var mu := Vector3(-su.x, -su.y * 0.9 + 0.12, -su.z + 0.2).normalized()
	var sun_dir := Vector3(su.x, su.y, -su.z)
	var moon_dir := Vector3(mu.x, mu.y, -mu.z)
	sun_elevation = sun_dir.y

	var day := smoothstep(-0.08, 0.28, sun_dir.y)
	var golden := clampf(1.0 - absf(sun_dir.y - 0.04) / 0.22, 0.0, 1.0)
	var night_k := smoothstep(0.08, -0.18, sun_dir.y)
	night = night_k

	var top := Color(0.012, 0.02, 0.06).lerp(Color(0.24, 0.5, 0.9), day)
	var hor := Color(0.05, 0.07, 0.14).lerp(Color(0.7, 0.84, 0.97), day)
	top = top.lerp(Color(0.3, 0.36, 0.62), golden * 0.55)
	hor = hor.lerp(Color(1.0, 0.58, 0.34), golden * 0.7)

	# weather: clouds grey the sky and hide the sunset, rain and fog close it in
	var wc := 0.0
	var wr := 0.0
	var wf := 0.0
	var flash := 0.0
	if weather != null:
		wc = weather.cloud
		wr = weather.rain
		wf = weather.fog
		flash = weather.flash
	var grey_lv := lerpf(0.05, 0.62, day) * (1.0 - wr * 0.25)
	top = top.lerp(Color(0.92, 0.95, 1.0) * grey_lv * 0.95, maxf(wc * 0.8, wf * 0.85))
	hor = hor.lerp(Color(0.95, 0.97, 1.0) * grey_lv * 1.15, maxf(wc * 0.7, wf * 0.9))
	golden *= 1.0 - wc * 0.75
	top += Color(0.55, 0.6, 0.75) * flash * 0.5
	hor += Color(0.55, 0.6, 0.75) * flash * 0.5

	# regional mood: warm haze in the desert, cold white in the snow
	var fog := hor.lerp(top, 0.12)
	var target_region := 0.0
	var region_tint := fog
	if car != null and WorldData.loaded:
		var p := car.global_position
		var w := WorldData.weights(p.x, p.z)
		if w[0] > 0.5:
			target_region = (w[0] - 0.5) * 1.2
			region_tint = fog.lerp(Color(0.95, 0.8, 0.62), 0.35 * day)
		elif -p.z > 330.0 or p.y > WorldData.snow_line(p.z):
			target_region = 1.0
			region_tint = fog.lerp(Color(0.88, 0.92, 0.98), 0.45 * day)
		if WorldData.tube_at(p) != null:
			target_region = 0.0
	region_fog = move_toward(region_fog, target_region, dt * 0.3)
	fog = fog.lerp(region_tint, region_fog)

	_gp("br_sky_top", _c4(top))
	_gp("br_sky_horizon", _c4(hor))
	_gp("br_sky_ground", _c4(hor.lerp(Color(0.18, 0.2, 0.22) * day + top, 0.6)))
	_gp("br_sun_dir", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, smoothstep(-0.12, 0.02, sun_dir.y) * (1.0 - wc * 0.9)))
	var sun_col := Color(1.0, 0.55, 0.28).lerp(Color(1.0, 0.95, 0.86), smoothstep(0.05, 0.4, sun_dir.y))
	_gp("br_sun_color", _c4(sun_col))
	_gp("br_moon_dir", Vector4(moon_dir.x, moon_dir.y, moon_dir.z, night_k * (1.0 - wc * 0.9)))
	_gp("br_sunset", Vector4(1.0, 0.45, 0.22, golden * 0.9))
	_gp("br_stars", night_k * (1.0 - wc))

	var amb_sky := Color(0.1, 0.13, 0.24).lerp(Color(0.56, 0.63, 0.76), day)
	var amb_eq := Color(0.07, 0.08, 0.14).lerp(Color(0.46, 0.48, 0.5), day)
	var amb_ground := Color(0.04, 0.04, 0.06).lerp(Color(0.36, 0.32, 0.27), day)
	amb_sky = amb_sky.lerp(Color(0.62, 0.5, 0.46), golden * 0.35)
	amb_eq = amb_eq.lerp(Color(0.6, 0.44, 0.36), golden * 0.35)
	# under cloud the light comes from the whole sky: flatter, a touch brighter fill
	var amb_grey := Color(0.6, 0.63, 0.68) * lerpf(0.12, 1.0, day) * (1.0 - wr * 0.2)
	amb_sky = amb_sky.lerp(amb_grey, wc * 0.6)
	amb_eq = amb_eq.lerp(amb_grey * 0.92, wc * 0.6)
	amb_sky += Color(0.5, 0.55, 0.7) * flash
	amb_eq += Color(0.5, 0.55, 0.7) * flash
	_gp("br_amb_sky", _c4(amb_sky))
	_gp("br_amb_eq", _c4(amb_eq))
	_gp("br_amb_ground", _c4(amb_ground))

	var fs := lerpf(70.0, FOG_START, day)
	var fe := lerpf(520.0, FOG_END, day)
	# up in the mountains (and out in the desert) the air closes in: alpine mist, dusty haze
	fs = lerpf(fs, fs * 0.3, region_fog * 0.8)
	fe = lerpf(fe, fe * 0.5, region_fog * 0.8)
	fs *= 1.0 - clampf(wf * 0.85 + wr * 0.35 + wc * 0.1, 0.0, 0.9)
	fe *= 1.0 - clampf(wf * 0.72 + wr * 0.4 + wc * 0.1, 0.0, 0.8)
	fog = fog.lerp(Color(0.8, 0.83, 0.87) * lerpf(0.08, 0.95, day), maxf(wc * 0.6, wf * 0.8))
	_gp("br_fog", Vector4(fog.r, fog.g, fog.b, 0.92))
	_gp("br_fog_params", Vector4(fs, fe, 0, 0))
	_gp("br_night_glow", smoothstep(0.12, -0.1, sun_dir.y))
	_gp("br_night", night_k)
	if env != null:
		env.fog_light_color = fog
		env.fog_depth_begin = fs
		env.fog_depth_end = fe

	var use_moon := sun_dir.y < -0.02
	var ldir := moon_dir if use_moon else sun_dir
	var light_col: Color
	var intensity: float
	if use_moon:
		light_col = Color(0.5, 0.6, 0.9)
		intensity = 0.32 * smoothstep(-0.02, -0.2, sun_dir.y)
	else:
		light_col = sun_col
		intensity = 1.15 * smoothstep(-0.02, 0.18, sun_dir.y)
	intensity *= 1.0 - maxf(wc, wf * 0.85) * 0.62
	_gp("br_light_dir", Vector4(ldir.x, ldir.y, ldir.z, 0))
	_gp("br_light_col", Vector4(light_col.r * intensity, light_col.g * intensity, light_col.b * intensity, 1))
	if sun != null:
		if ldir.y < 0.12:
			ldir = Vector3(ldir.x, 0.12, ldir.z).normalized()
		sun.basis = Basis.looking_at(-ldir, Vector3.UP)
		sun.light_color = light_col
		# lighting is done in linear space: match the old gamma-space brightness
		sun.light_energy = pow(intensity, 2.2)
		sun.shadow_opacity = (0.45 if use_moon else 0.72) * (1.0 - wc * 0.75)
		sun.visible = intensity > 0.005
