// Garland bulbs (MultiMesh, colour per instance): unshaded and brighter than 1 so glow picks them up,
// each bulb twinkles slowly on its own phase.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float energy = 2.6;
uniform float twinkle = 0.3;
uniform vec3 tree_pos = vec3(-9.0, 4.5, -6.0);
uniform float tree_radius = 5.4;
uniform float tree_dim = 0.0;
varying float v_tw;
varying float v_tree_k;

void vertex() {
	float id = float(INSTANCE_ID);
	v_tw = 1.0 - twinkle + twinkle * sin(TIME * (0.9 + fract(id * 0.618) * 2.2) + id * 2.399);
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(wpos.xz - tree_pos.xz);
	float on_tree = 1.0 - smoothstep(tree_radius - 1.2, tree_radius, dist);
	float flick = 0.2 + 0.8 * step(0.45, fract(sin(floor(TIME * 12.0) * 17.3 + id * 3.17) * 43758.5453));
	v_tree_k = mix(1.0, 0.1 + 0.4 * flick, tree_dim * on_tree);
}

void fragment() {
	ALBEDO = COLOR.rgb * energy * v_tw * v_tree_k;
}
