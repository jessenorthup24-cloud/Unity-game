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

vec3 to_lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}
