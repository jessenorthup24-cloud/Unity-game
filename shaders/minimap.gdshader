// Heading-up circular minimap: samples the island map around the car, rotated so travel points up.
shader_type canvas_item;

uniform sampler2D map : filter_linear_mipmap, repeat_disable;
uniform vec2 center = vec2(0.5);
uniform float span = 0.16;
uniform float angle = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = vec2(cos(angle) * p.x - sin(angle) * p.y, sin(angle) * p.x + cos(angle) * p.y);
	vec2 uv = center + q * span * 0.5;
	vec4 c = texture(map, uv);
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) c = vec4(0.16, 0.42, 0.55, 1.0);
	float edge = 1.0 - smoothstep(0.97, 1.0, r);
	COLOR = vec4(c.rgb, edge);
}
