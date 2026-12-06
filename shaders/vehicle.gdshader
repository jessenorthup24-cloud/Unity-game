// Textured vehicles from the vehicle pack, lit like the rest of the island (see lowpoly.gdshader).
// albedo_tex is a palette atlas authored in gamma space; orm_tex holds roughness (G) and metal (B).
// Light surfaces (is_light) glow: headlamps at the front, tail/brake lamps at the back.
// Crash damage comes in through vertex color (white = pristine, which is also the default for
// meshes without colors): R = 1 - scrape (bare metal streaks), G = 1 - dent (creases darken),
// B < 0.5 = smashed lamp (no glow).
shader_type spatial;
render_mode cull_back, specular_disabled, ambient_light_disabled;

#include "res://shaders/common.gdshaderinc"

uniform sampler2D albedo_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint = vec4(1.0);
uniform float has_orm = 0.0;
uniform float exposure_mul = 1.0;
uniform float is_light = 0.0;
uniform float head_glow = 0.0;
uniform float tail_glow = 0.0;
uniform float gloss = 40.0;

varying float v_shine;
varying float v_rear;
varying vec3 v_obj;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_rear = VERTEX.z;
	v_obj = VERTEX;
}

void fragment() {
	vec3 albedo = toon_albedo(texture(albedo_tex, UV).rgb * tint.rgb);
	vec4 orm = texture(orm_tex, UV);
	float rough = mix(0.8, orm.g, has_orm);
	float metal = orm.b * has_orm;
	float scrape = 1.0 - COLOR.r;
	float dent = 1.0 - COLOR.g;
	bool smashed = COLOR.b < 0.5;
	if (scrape > 0.01) {
		// scratches run mostly lengthwise: stretched noise, more of it the harder the scrape
		float n = vnoise(vec2(v_obj.z * 2.6 + v_obj.x * 1.3, v_obj.y * 34.0 + v_obj.x * 9.0));
		float n2 = vnoise(vec2(v_obj.z * 9.0, v_obj.y * 90.0 + v_obj.x * 30.0));
		float m = smoothstep(0.62, 0.9, n * 0.65 + n2 * 0.35 + scrape * 0.75);
		albedo = mix(albedo, vec3(0.5, 0.51, 0.53) * (0.75 + 0.5 * n2), m * 0.92);
		rough = mix(rough, 0.55, m);
		metal = mix(metal, 0.7, m);
	}
	albedo *= 1.0 - dent * 0.32;
	float expo = exposure_mul;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = wn.y;
	vec3 amb = up > 0.0 ? mix(br_amb_eq.rgb, br_amb_sky.rgb, up) : mix(br_amb_eq.rgb, br_amb_ground.rgb, -up);
	amb = toon_amb(amb) * mix(0.16, 1.0, expo);
	float shine = clamp((1.0 - rough) * 0.9 + metal * 0.25, 0.0, 1.0);
	vec3 V = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(wn, V), 0.0, 1.0), 4.0);
	vec3 extra = br_amb_sky.rgb * fres * shine * 0.45 * expo;
	// cartoon: a crisp bright rim along the body's edges instead of the soft sheen
	float rim = smoothstep(0.62, 0.68, 1.0 - clamp(dot(wn, V), 0.0, 1.0)) * clamp(up + 0.4, 0.0, 1.0);
	extra = mix(extra, albedo * br_amb_sky.rgb * rim * 0.55 * expo, br_toon);
	vec3 emis = vec3(0.0);
	if (is_light > 0.5) {
		if (smashed) {
			albedo *= 0.18;
		} else {
			float glow = v_rear > 0.0 ? tail_glow : head_glow;
			emis = albedo * (0.25 + glow);
		}
	}
	extra += br_amb_sky.rgb * fres * 0.5 * br_weather.w * expo;   // rain-slick paint
	float hz = haze_amount(VERTEX, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y);
	ALBEDO = to_lin(albedo * (1.0 - metal * 0.35) * (1.0 - hz));
	EMISSION = to_lin((albedo * amb + emis + extra) * (1.0 - hz) + haze_color() * hz);
	v_shine = shine * expo;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (toon_light(ndl, ATTENUATION) * exposure_mul);
		if (v_shine > 0.05) {
			vec3 H = normalize(VIEW + LIGHT);
			float sp = pow(clamp(dot(NORMAL, H), 0.0, 1.0), gloss) * ATTENUATION;
			// cel: the highlight becomes a crisp painted spot
			sp = mix(sp, smoothstep(0.45, 0.55, sp) * 1.4, br_toon);
			SPECULAR_LIGHT += LIGHT_COLOR / PI * (sp * v_shine * 0.6);
		}
	} else {
		float ndl = clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ndl * ATTENUATION);
	}
}
