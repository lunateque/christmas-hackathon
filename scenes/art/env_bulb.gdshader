// Garland bulbs (MultiMesh, colour per instance): unshaded and brighter than 1 so glow picks them up,
// each bulb twinkles slowly on its own phase.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float energy = 2.6;
uniform float twinkle = 0.3;
varying float v_tw;

void vertex() {
	float id = float(INSTANCE_ID);
	v_tw = 1.0 - twinkle + twinkle * sin(TIME * (0.9 + fract(id * 0.618) * 2.2) + id * 2.399);
}

void fragment() {
	ALBEDO = COLOR.rgb * energy * v_tw;
}
