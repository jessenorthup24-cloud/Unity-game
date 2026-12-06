// Ink outlines for the cel look: one full-screen pass over the depth buffer, drawn on a quad that
// rides in front of the camera. Two kinds of line, both from five depth samples:
//  - silhouettes, where the depth jumps (an object against what is behind it), and
//  - creases, where two flat faces meet at an angle. Inverse depth is linear across a flat face in
//    screen space, so its second difference is zero on a face and spikes along a fold.
// Lines thin out and fade with distance so the far hills don't turn into scribble, and nothing is
// drawn for ground below sea level (seen through the water).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ink = vec3(0.06, 0.045, 0.05);
uniform float strength = 0.85;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

vec3 view_pos(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 px = vec2(max(1.0, VIEWPORT_SIZE.y / 1080.0)) / VIEWPORT_SIZE;
	vec3 pc = view_pos(SCREEN_UV, INV_PROJECTION_MATRIX);
	float dc = -pc.z;
	float dl = -view_pos(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX).z;
	float dr = -view_pos(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX).z;
	float dd = -view_pos(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX).z;
	float du = -view_pos(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX).z;
	float dmin = min(dc, min(min(dl, dr), min(du, dd)));
	float dmax = max(dc, max(max(dl, dr), max(du, dd)));
	// silhouettes: a relative depth jump
	float sil = smoothstep(0.06, 0.14, (dmax - dmin) / dmin);
	// creases: second difference of inverse depth, relative to it
	float ic = 1.0 / dc;
	float lap = abs(1.0 / dl + 1.0 / dr - 2.0 * ic) + abs(1.0 / du + 1.0 / dd - 2.0 * ic);
	float crease = smoothstep(0.004, 0.010, lap / ic);
	float far_sil = 1.0 - smoothstep(140.0, 420.0, dmin);
	float far_crease = 1.0 - smoothstep(25.0, 110.0, dmin);
	float e = max(sil * far_sil, crease * far_crease * 0.6);
	// not on ground seen through the sea
	vec3 wp = (INV_VIEW_MATRIX * vec4(pc, 1.0)).xyz;
	e *= step(br_shore.x - 0.15, wp.y);
	ALBEDO = ink;
	ALPHA = clamp(e * strength * br_toon, 0.0, 1.0);
}
