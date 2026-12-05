// Additive glowing billboard particles (fire, embers, fireflies).
shader_type spatial;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define GLOW_OUT(c, k) ((c) * pow(max(k, 0.0), 1.0 / 2.2))
#else
#define GLOW_OUT(c, k) (pow(c, vec3(2.2)) * (k))
#endif
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float soft = 0.5;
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
	ALBEDO = GLOW_OUT(v_col.rgb, v_col.a * a);
}
