shader_type spatial;
// Pickup coins (models/coin.bin, face along z): spinning about the vertical and bobbing, lit in
// two flat bands with a bright glint, in the same cel look as the world, and slightly glowing so
// they read from far off and at night.
render_mode unshaded, cull_disabled, shadows_disabled;

varying float v_face;

void vertex() {
	vec3 ph = MODEL_MATRIX[3].xyz;
	float a = TIME * 2.6 + ph.x * 0.07 + ph.z * 0.05;
	float c = cos(a), s = sin(a);
	v_face = abs(NORMAL.z);
	VERTEX = vec3(c * VERTEX.x + s * VERTEX.z, VERTEX.y, -s * VERTEX.x + c * VERTEX.z);
	NORMAL = vec3(c * NORMAL.x + s * NORMAL.z, NORMAL.y, -s * NORMAL.x + c * NORMAL.z);
	VERTEX.y += sin(TIME * 2.0 + ph.x * 0.11) * 0.12;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = abs(dot(n, normalize(vec3(0.35, 0.8, 0.45))));
	// the model's own colour, pushed to a rich gold
	vec3 base = COLOR.rgb * vec3(1.25, 1.12, 0.7) + vec3(0.06, 0.04, 0.0);
	vec3 col = base * (l > 0.35 ? 1.08 : 0.74);
	float glint = step(0.93, l) * step(0.85, v_face);
	col = mix(col, vec3(1.0, 0.96, 0.7), glint * 0.7);
	// the rim, seen edge-on, in darker brass
	col = mix(vec3(0.55, 0.34, 0.06), col, smoothstep(0.15, 0.35, v_face));
	ALBEDO = clamp(col, 0.0, 1.0);
}
