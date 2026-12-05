// Ocean and lakes: gentle waves, flat-shaded facets, fresnel sky reflection and a sun glint.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded, shadows_disabled;

#include "res://shaders/common.gdshaderinc"

uniform vec4 shallow = vec4(0.25, 0.62, 0.68, 1.0);
uniform vec4 deep = vec4(0.08, 0.32, 0.48, 1.0);
uniform float wave_amp = 0.45;
uniform float wave_scale = 0.045;
uniform float alpha = 0.86;

varying float v_crest;
varying vec3 v_wpos;

float wave(vec2 p, float t) {
	float w = sin(p.x * wave_scale + t * 1.10) * 0.55;
	w += sin((p.x * 0.6 + p.y * 0.8) * wave_scale * 1.7 + t * 1.55) * 0.35;
	w += sin((p.y * 0.9 - p.x * 0.4) * wave_scale * 2.9 + t * 2.10) * 0.18;
	return w;
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = wave(wpos.xz, TIME);
	VERTEX.y += w * wave_amp;
	v_crest = w;
	v_wpos = wpos + vec3(0.0, w * wave_amp, 0.0);
}

void fragment() {
	vec3 n = normalize(cross(dFdy(v_wpos), dFdx(v_wpos)));
	if (n.y < 0.0) n = -n;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 V = normalize(cam - v_wpos);
	vec3 L = normalize(br_light_dir.xyz);
	float fres = pow(1.0 - clamp(dot(n, V), 0.0, 1.0), 3.0);
	vec3 base = mix(deep.rgb, shallow.rgb, clamp(0.5 + v_crest * 0.5, 0.0, 1.0));
	vec3 lc = br_amb_eq.rgb + br_light_col.rgb * clamp(dot(n, L), 0.0, 1.0) * 0.6;
	vec3 col = base * lc;
	col = mix(col, br_sky_horizon.rgb, fres * 0.75);
	vec3 R = reflect(-V, n);
	col += br_light_col.rgb * pow(clamp(dot(R, L), 0.0, 1.0), 90.0) * 1.4;
	float foam = smoothstep(0.62, 0.95, v_crest);
	col = mix(col, lc * 1.1 + 0.05, foam * 0.55);
	float d = distance(cam, v_wpos);
	float f = clamp((d - br_fog_params.x) / max(1.0, br_fog_params.y - br_fog_params.x), 0.0, 1.0);
	f = f * f * (3.0 - 2.0 * f) * br_fog.a;
	col = mix(col, br_fog.rgb, f);
	ALBEDO = to_lin(col);
	ALPHA = mix(alpha, 1.0, max(fres, f));
}
