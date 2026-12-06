// Globals written by sky.gd every frame (all colors in gamma space).
global uniform vec4 br_wind;          // xy = direction, z = strength, w = speed
global uniform float br_night_glow;   // 0 day .. 1 night (window and lamp glow)
global uniform float br_night;        // 0 day .. 1 night (darkness)
global uniform vec4 br_glow_tint;
global uniform vec4 br_amb_sky;
global uniform vec4 br_amb_eq;
global uniform vec4 br_amb_ground;
global uniform vec4 br_shore;         // x sea level, z foam strength
global uniform vec4 br_light_dir;     // xyz = direction towards the sun/moon
global uniform vec4 br_light_col;     // rgb = sun/moon color * intensity
global uniform vec4 br_sky_horizon;
global uniform vec4 br_fog;           // rgb fog color, a = max amount
global uniform vec4 br_fog_params;    // x start, y end
global uniform float br_toon;         // 1 = cel shading (banded light + ink outlines), 0 = smooth

// Cel shading: direct light (sun term with its shadow) falls into three flat bands, lit / half /
// shade, with narrow soft steps so the band edges don't crawl on a phone screen.
float toon(float x) {
	float b = smoothstep(0.04, 0.10, x) * 0.62 + smoothstep(0.42, 0.48, x) * 0.38;
	return mix(x, b, br_toon);
}

// Colors are authored in gamma space. Forward/Mobile want linear ALBEDO/EMISSION, while the
// Compatibility (OpenGL) renderer treats them as sRGB and linearizes them itself.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_lin(vec3 c) {
	return max(c, vec3(0.0));
}
// Additive glows: Compatibility blends in sRGB space, so encode the strength to keep soft falloffs.
vec3 glow_out(vec3 gamma_col, float k) {
	return max(gamma_col, vec3(0.0)) * pow(max(k, 0.0), 1.0 / 2.2);
}
#else
vec3 glow_out(vec3 gamma_col, float k) {
	return pow(max(gamma_col, vec3(0.0)), vec3(2.2)) * k;
}
vec3 to_lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}
#endif
