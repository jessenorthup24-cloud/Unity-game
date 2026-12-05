// Batched camera-facing glow sprites around lamps. Vertex = light center, UV = corner,
// UV2 = (size, mode: 0 night only, 1 always, 2 blink, 3 flicker), COLOR.a = phase.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

uniform float intensity = 1.0;
varying vec3 v_col;
varying float v_k;

void vertex() {
	vec3 vc = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = UV2.x;
	float mode = UV2.y;
	float phase = COLOR.a;
	float t = TIME;
	float k = 1.0;
	if (mode < 0.5) k = br_night_glow;
	else if (mode < 1.5) k = mix(0.18, 1.0, br_night_glow);   // always-lit neon: no big bloom in sunshine
	else if (mode < 2.5) k = (fract(t * 0.75 + phase) < 0.18 ? 1.0 : 0.04) * max(br_night_glow, 0.35);
	else k = (0.78 + 0.22 * sin(t * 13.0 + phase * 7.0) * sin(t * 7.3 + phase)) * max(br_night_glow, 0.5);
	float dist = length(vc);
	float grow = 1.0 + clamp(dist / 300.0, 0.0, 1.0) * 1.5;
	vc.xy += UV * size * grow;
	vc += normalize(-vc) * min(size * 0.8, dist * 0.5);
	POSITION = PROJECTION_MATRIX * vec4(vc, 1.0);
	float fade = 1.0 - clamp((dist - br_fog_params.y * 0.9) / 400.0, 0.0, 1.0);
	v_col = COLOR.rgb;
	v_k = k * intensity * fade;
}

void fragment() {
	float r = length(UV);
	float a = clamp(1.0 - r, 0.0, 1.0);
	a = a * a * 0.6 + pow(a, 8.0) * 1.2;
	ALBEDO = glow_out(v_col, v_k * a);
}
