class_name Toon
## Cartoon look on/off (setting "toon", on by default, menu "Cel shading"). The world, vehicle and
## coin shaders read the global br_toon: hard light bands, one flat cool shade tone and bolder
## colors (see shaders/common.gdshaderinc). Nothing is drawn as a separate pass.


static func on() -> bool:
	return bool(Settings.get_v("toon"))


static func apply() -> void:
	RenderingServer.global_shader_parameter_set("br_toon", 1.0 if on() else 0.0)
