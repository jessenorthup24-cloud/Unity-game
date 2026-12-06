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
global uniform vec4 br_sky_top;
global uniform vec4 br_fog;           // rgb fog color, a = max amount
global uniform vec4 br_fog_params;    // x start, y end
global uniform vec4 br_weather;       // x cloud, y rain, z fog, w wet ground (scripts/weather.gd)
global uniform float br_toon;         // 1 = cartoon look, 0 = smooth low-poly

// Cartoon look (setting "Cel shading"). Three things make it read as a cartoon rather than lit
// low-poly: direct light (sun term with its shadow) snaps to two hard tones with a thin half-tone
// step between them, the fill light is one flat color instead of a gradient by facing, so a whole
// side of a hill or a car is a single tone, and colors are pushed bolder and more saturated with
// shadows tinted cool. The steps are narrow but soft so band edges don't crawl on a phone screen.
float toon(float x) {
	float b = smoothstep(0.20, 0.25, x) * 0.6 + smoothstep(0.50, 0.55, x) * 0.55;
	return mix(x, b, br_toon);
}

// Direct light for the cartoon look: the facing snaps to bands, but the shadow edge keeps the
// shadow map's own soft filtering, so shadow borders stay smooth instead of turning into stair steps.
float toon_light(float ndl, float att) {
	return mix(ndl * att, toon(ndl) * smoothstep(0.12, 0.88, att), br_toon);
}

// Aerial perspective: things fade gently toward the fog color with distance, starting close, so
// hills and tree lines separate into layers instead of all reading at the same strength. (The
// engine's own fog then closes in much further out.) Returns how much to fade.
// Distance takes on the blue of the sky a little, so far ridges read as far even when they are
// snow white.
vec3 haze_color() {
	return mix(br_fog.rgb, br_sky_top.rgb, 0.32 * (1.0 - br_weather.x * 0.8));
}

// High ground far away (the mountains) gets an extra layer of mist so peaks stand back.
float haze_amount(vec3 view_pos, float world_y) {
	float d = length(view_pos);
	float h = smoothstep(12.0, 420.0, d) * 0.46;
	h += smoothstep(40.0, 190.0, world_y) * smoothstep(70.0, 380.0, d) * 0.28;
	return min(h, 0.7) * (1.0 - br_night * 0.7);
}

// Bolder colors: more saturation and a little more contrast.
vec3 toon_albedo(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 s = mix(vec3(l), c, 1.25);
	s = (s - 0.5) * 1.06 + 0.5;
	return mix(c, clamp(s, 0.0, 1.0), br_toon);
}

// Fill light: one flat, slightly cool and darker tone whatever the facing, so shade reads as a
// solid shadow color.
vec3 toon_amb(vec3 amb) {
	vec3 flat_amb = mix(br_amb_eq.rgb, br_amb_sky.rgb, 0.55) * vec3(0.70, 0.76, 0.98);
	return mix(amb, flat_amb, br_toon);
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
