// The moon: a camera-facing disc far away (stays perfectly round anywhere on screen, unlike a disc
// drawn in sky directions), chunky pixels, a few darker maria, no fog.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform vec3 moon_color : source_color = vec3(0.93, 0.93, 1.0);
uniform vec3 maria_color : source_color = vec3(0.68, 0.70, 0.86);
uniform float pixels = 26.0;
uniform float energy = 1.35;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 cell = floor(UV * pixels);
	vec2 q = (cell + 0.5) / pixels * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) {
		discard;
	}
	// maria: a few soft blobs, quantised to the pixel grid
	float m = 0.0;
	m += smoothstep(0.42, 0.18, length(q - vec2(-0.25, 0.2)));
	m += smoothstep(0.3, 0.1, length(q - vec2(0.3, -0.15)));
	m += smoothstep(0.22, 0.06, length(q - vec2(0.05, -0.45)));
	m += step(0.93, hash(cell)) * 0.6;
	vec3 col = mix(moon_color, maria_color, clamp(m, 0.0, 1.0));
	col *= 1.0 - 0.18 * smoothstep(0.55, 1.0, r);
	ALBEDO = col * energy;
}
