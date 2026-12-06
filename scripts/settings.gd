class_name Settings
## Player preferences, discovered places and the clock, saved to user://settings.cfg.
## Keys: tilt, metric, hq, haptics, sound, dayspeed (0 frozen, 1 relaxed, 2 fast), cam,
## safe (lighter graphics, no particle weather; switched on automatically after a failed launch),
## tc (traction and stability control), toon (cartoon look: banded light, flat shade, bold colors),
## weather (changing weather; off keeps it clear), tilt_sens (0-3, Low to Max),
## horizon (camera roll with the phone when tilt steering: 0 off, 1 half, 2 full),
## wheel (an on-screen steering wheel, or a yoke in planes, instead of the arrow buttons).

const PATH := "user://settings.cfg"
const DEFAULTS := {"tilt": false, "metric": false, "hq": true, "haptics": true, "sound": true, "dayspeed": 1, "cam": 0, "safe": false, "vehicle": "classic", "tc": true, "toon": true, "weather": true, "tilt_sens": 1, "horizon": 1, "safe_auto": false, "gfx_v2": false, "recent": "", "wheel": false}
static var _cfg: ConfigFile
static var _last_buzz := 0.0


static func _c() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg


static func get_v(key: String):
	return _c().get_value("settings", key, DEFAULTS.get(key))


static func set_v(key: String, v) -> void:
	_c().set_value("settings", key, v)
	_cfg.save(PATH)


static func get_time() -> float:
	return _c().get_value("state", "time", 15.6)


static func set_time(h: float) -> void:
	_c().set_value("state", "time", h)


static func save() -> void:
	_c().save(PATH)


static func discovered(place: String) -> bool:
	return _c().get_value("found", place, false)


static func set_discovered(place: String) -> void:
	_c().set_value("found", place, true)
	_cfg.save(PATH)


## Short vibration on Android, respecting the haptics setting.
static func buzz(ms: int, strength: float = 0.7) -> void:
	if not get_v("haptics"):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_buzz < 0.06:
		return
	_last_buzz = now
	Input.vibrate_handheld(ms, clampf(strength, 0.05, 1.0))
