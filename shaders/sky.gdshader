// Gradient sky with sun disc, sunset glow, moon with a phase and twinkling stars.
shader_type sky;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define GAMMA_TO_LIN(c) (c)
#else
#define GAMMA_TO_LIN(c) pow(c, vec3(2.2))
#endif

global uniform vec4 br_sky_top;
global uniform vec4 br_sky_horizon;
global uniform vec4 br_sky_ground;
global uniform vec4 br_sun_dir;      // xyz dir, w visibility
global uniform vec4 br_sun_color;
global uniform vec4 br_moon_dir;     // xyz dir, w visibility
global uniform vec4 br_sunset;       // rgb, a strength
global uniform float br_stars;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col;
	if (h > 0.0) col = mix(br_sky_horizon.rgb, br_sky_top.rgb, pow(clamp(h, 0.0, 1.0), 0.5));
	else col = mix(br_sky_horizon.rgb, br_sky_ground.rgb, clamp(-h * 5.0, 0.0, 1.0));
	if (!AT_CUBEMAP_PASS) {
		vec3 sd3 = normalize(br_sun_dir.xyz);
		float sd = dot(d, sd3);
		float hz = clamp(1.0 - abs(h) * 3.0, 0.0, 1.0);
		col += br_sunset.rgb * (pow(clamp(sd * 0.5 + 0.5, 0.0, 1.0), 5.0) * hz * br_sunset.a);
		float above = smoothstep(-0.08, 0.02, h);
		float disc = smoothstep(0.99930, 0.99965, sd);
		col += br_sun_color.rgb * (disc * 2.2 + pow(clamp(sd, 0.0, 1.0), 600.0) * 0.8 + pow(clamp(sd, 0.0, 1.0), 24.0) * 0.12) * br_sun_dir.w * above;
		vec3 md3 = normalize(br_moon_dir.xyz);
		float md = dot(d, md3);
		float moon = smoothstep(0.99905, 0.99935, md);
		float phase = smoothstep(0.99905, 0.99935, dot(d, normalize(md3 + vec3(0.012, 0.006, 0.0))));
		col += vec3(0.92, 0.94, 1.0) * (moon * (1.0 - phase * 0.65) * 1.2 + pow(clamp(md, 0.0, 1.0), 300.0) * 0.12) * br_moon_dir.w * above;
		if (br_stars > 0.01 && h > -0.02) {
			vec3 p = d * 260.0;
			vec3 c = floor(p);
			float r = hash3(c);
			vec3 f = fract(p) - 0.5;
			float star = step(0.978, r) * smoothstep(0.16, 0.0, length(f));
			float tw = 0.65 + 0.35 * sin(TIME * (2.0 + r * 5.0) + r * 40.0);
			float milky = pow(clamp(1.0 - abs(dot(d, normalize(vec3(0.4, 0.15, -0.9)))), 0.0, 1.0), 6.0);
			col += vec3(0.9, 0.93, 1.0) * star * tw * br_stars * clamp(h * 6.0 + 0.2, 0.0, 1.0);
			col += vec3(0.18, 0.2, 0.32) * milky * br_stars * 0.35 * clamp(h * 3.0, 0.0, 1.0);
		}
	}
	COLOR = GAMMA_TO_LIN(max(col, vec3(0.0)));
}
