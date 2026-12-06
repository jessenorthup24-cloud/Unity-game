// Flat-shaded vertex-color shader for the whole world (port of the Unity "Backroads/LowPoly" shader).
// COLOR.a = sunlight exposure (dark inside caves), UV.x = wind sway weight, UV.y = glow
// (0..1 glows at night with a warm tint, >1 always glows by UV.y - 1).
// Colors are authored in gamma space; lighting terms are converted to linear before output.
shader_type spatial;
render_mode cull_back, specular_disabled, ambient_light_disabled;

#include "res://shaders/common.gdshaderinc"

uniform vec4 tint = vec4(1.0);
uniform float spec = 0.0;
uniform float gloss = 48.0;
uniform float exposure_mul = 1.0;
uniform float glow_boost = 0.0;

varying float v_expo;
varying float v_shine;
varying vec3 v_wpos;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (UV.x > 0.0) {
		float t = TIME * br_wind.w;
		float ph = wpos.x * 0.071 + wpos.z * 0.053;
		float s = sin(t + ph) * 0.65 + sin(t * 2.31 + ph * 1.7) * 0.35;
		vec3 off = vec3(br_wind.x, 0.0, br_wind.y) * (s * UV.x * br_wind.z);
		VERTEX += off;
		wpos += off;
	}
	v_wpos = wpos;
}

void fragment() {
	vec3 albedo = toon_albedo(COLOR.rgb * tint.rgb);
	float expo = COLOR.a * exposure_mul;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// breaking surf along the shoreline
	float dy = v_wpos.y - br_shore.x;
	if (dy > -0.35 && dy < 0.45 && wn.y > 0.6) {
		float band = 1.0 - abs(dy - 0.05) / 0.4;
		float wave = 0.5 + 0.5 * sin(TIME * 1.7 + v_wpos.x * 0.09 - v_wpos.z * 0.07);
		albedo = mix(albedo, vec3(0.95, 0.97, 1.0), clamp(band * wave, 0.0, 1.0) * br_shore.z);
	}
	float up = wn.y;
	vec3 amb = up > 0.0 ? mix(br_amb_eq.rgb, br_amb_sky.rgb, up) : mix(br_amb_eq.rgb, br_amb_ground.rgb, -up);
	amb = toon_amb(amb) * mix(0.16, 1.0, expo);
	float g = UV.y;
	vec3 emis = g > 1.0 ? albedo * (g - 1.0) : mix(albedo, br_glow_tint.rgb, 0.65) * (g * br_night_glow * 1.7);
	emis += albedo * glow_boost;
	vec3 extra = vec3(0.0);
	vec3 V = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(wn, V), 0.0, 1.0), 4.0);
	if (spec > 0.001) {
		extra = br_amb_sky.rgb * fres * spec * 0.35 * expo;
	}
	// wet weather: level ground darkens and picks up a sky sheen at low angles
	float wetk = br_weather.w * smoothstep(0.55, 0.9, wn.y) * expo;
	albedo *= 1.0 - 0.3 * wetk;
	extra += br_amb_sky.rgb * pow(1.0 - clamp(dot(wn, V), 0.0, 1.0), 3.0) * 0.6 * wetk;
	float hz = haze_amount(VERTEX, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y);
	ALBEDO = to_lin(albedo * (1.0 - hz));
	EMISSION = to_lin((albedo * amb + emis + extra) * (1.0 - hz) + haze_color() * hz);
	v_expo = expo;
	v_shine = spec;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (toon_light(ndl, ATTENUATION) * v_expo);
		if (v_shine > 0.001) {
			vec3 H = normalize(VIEW + LIGHT);
			SPECULAR_LIGHT += LIGHT_COLOR / PI * (pow(clamp(dot(NORMAL, H), 0.0, 1.0), gloss) * v_shine * ATTENUATION * v_expo);
		}
	} else {
		float ndl = clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ndl * ATTENUATION);
	}
}
