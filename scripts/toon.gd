class_name Toon
## Cel shading on/off (setting "toon", on by default). The world, vehicle and coin shaders band
## their lighting by the global br_toon, and Toon.attach() puts the ink-outline pass
## (shaders/outline.gdshader) in front of a camera.

static var _quads: Array[MeshInstance3D] = []


static func attach(cam: Camera3D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/outline.gdshader")
	mat.render_priority = 100
	q.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "InkOutlines"
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0   # always drawn: the vertex shader covers the whole screen
	mi.position = Vector3(0, 0, -1.0)
	cam.add_child(mi)
	_quads.append(mi)
	apply()
	return mi


static func on() -> bool:
	return bool(Settings.get_v("toon"))


static func apply() -> void:
	var t := on()
	RenderingServer.global_shader_parameter_set("br_toon", 1.0 if t else 0.0)
	for q in _quads:
		if is_instance_valid(q):
			q.visible = t
