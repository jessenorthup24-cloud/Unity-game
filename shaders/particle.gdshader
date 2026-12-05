// Soft round billboard particles (dust, smoke, snow, splashes). Mixed and lit by the ambient sky.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/common.gdshaderinc"

uniform float soft = 0.6;
varying vec4 v_col;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_col = COLOR;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = clamp((1.0 - r) / soft, 0.0, 1.0);
	vec3 lit = v_col.rgb * clamp(br_amb_sky.rgb * 0.7 + br_amb_eq.rgb * 0.6 + 0.12, 0.0, 1.0);
	ALBEDO = to_lin(lit);
	ALPHA = v_col.a * a;
}
