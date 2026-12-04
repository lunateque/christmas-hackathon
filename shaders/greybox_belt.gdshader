shader_type spatial;
// Stand-in conveyor belt: dark rubber with brass arrows that scroll along +X.
uniform float scroll_speed = 0.0;
uniform float offset = 0.0;

void fragment() {
	float u = fract(UV.x * 2.0 - offset - TIME * scroll_speed);
	float arrow = step(abs(UV.y - 0.5) * 0.9, 0.35 - abs(u - 0.5) * 0.6) * step(0.2, u);
	ALBEDO = mix(vec3(0.12, 0.1, 0.12), vec3(0.62, 0.45, 0.22), arrow);
	ROUGHNESS = 0.9;
}
