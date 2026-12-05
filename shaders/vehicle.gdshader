// Textured vehicles from the vehicle pack, lit like the rest of the island (see lowpoly.gdshader).
// albedo_tex is a palette atlas authored in gamma space; orm_tex holds roughness (G) and metal (B).
// Light surfaces (is_light) glow: headlamps at the front, tail/brake lamps at the back.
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

void vertex() {
	v_rear = VERTEX.z;
}

void fragment() {
	vec3 albedo = texture(albedo_tex, UV).rgb * tint.rgb;
	vec4 orm = texture(orm_tex, UV);
	float rough = mix(0.8, orm.g, has_orm);
	float metal = orm.b * has_orm;
	float expo = exposure_mul;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = wn.y;
	vec3 amb = up > 0.0 ? mix(br_amb_eq.rgb, br_amb_sky.rgb, up) : mix(br_amb_eq.rgb, br_amb_ground.rgb, -up);
	amb *= mix(0.16, 1.0, expo);
	float shine = clamp((1.0 - rough) * 0.9 + metal * 0.25, 0.0, 1.0);
	vec3 V = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(wn, V), 0.0, 1.0), 4.0);
	vec3 extra = br_amb_sky.rgb * fres * shine * 0.45 * expo;
	vec3 emis = vec3(0.0);
	if (is_light > 0.5) {
		float glow = v_rear > 0.0 ? tail_glow : head_glow;
		emis = albedo * (0.25 + glow);
	}
	ALBEDO = to_lin(albedo * (1.0 - metal * 0.35));
	EMISSION = to_lin(albedo * amb + emis + extra);
	v_shine = shine * expo;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ndl * ATTENUATION * exposure_mul);
		if (v_shine > 0.05) {
			vec3 H = normalize(VIEW + LIGHT);
			SPECULAR_LIGHT += LIGHT_COLOR / PI * (pow(clamp(dot(NORMAL, H), 0.0, 1.0), gloss) * v_shine * 0.6 * ATTENUATION);
		}
	} else {
		float ndl = clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ndl * ATTENUATION);
	}
}
