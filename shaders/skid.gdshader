// Tire marks: flat quads laid on the ground, colored per instance.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

varying vec4 v_col;
void vertex() { v_col = COLOR; }
void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = pow(v_col.rgb, vec3(2.2));
	ALPHA = v_col.a * clamp(edge * 3.0, 0.0, 1.0);
}
