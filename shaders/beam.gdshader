// Additive light shafts (lighthouse beam, headlight cones) fading along their length.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

uniform vec4 beam_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float intensity = 0.3;
uniform float night_boost = 0.0;
uniform float beam_length = 70.0;

varying float v_t;
varying float v_facing;

void vertex() {
	v_t = clamp(length(VERTEX) / beam_length, 0.0, 1.0);
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 V = normalize(INV_VIEW_MATRIX[3].xyz - wpos);
	v_facing = abs(dot(wn, V));
}

void fragment() {
	float a = 1.0 - v_t;
	a = a * a * (0.3 + 0.7 * v_facing);
	float k = a * (intensity + night_boost * br_night);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 0.45;   // sRGB-space blending makes the shafts read much stronger
#endif
	ALBEDO = glow_out(COLOR.rgb * beam_color.rgb, k);
}
