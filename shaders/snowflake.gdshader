shader_type spatial;
// Falling snowflake: a camera-facing soft round flake, unshaded, hidden inside the workshop box.
// Each flake gets its own size, brightness and a slow sideways flutter from INSTANCE_ID.
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform vec3 box_min = vec3(0.0);
uniform vec3 box_max = vec3(0.0);

varying vec3 v_world;
varying float v_seed;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_seed = hash(float(INSTANCE_ID) + 1.0);
	vec3 pos = MODEL_MATRIX[3].xyz;
	// flutter: a lazy figure of eight around the falling path
	float t = TIME * (0.6 + v_seed * 0.8) + v_seed * 40.0;
	pos += vec3(sin(t) * 0.18, 0.0, cos(t * 0.7) * 0.14);
	v_world = pos;
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, vec4(pos, 1.0));
}

void fragment() {
	float d = distance(v_world, CAMERA_POSITION_WORLD);
	if (d < 1.2) {
		discard;
	}
	if (all(greaterThan(v_world, box_min)) && all(lessThan(v_world, box_max + vec3(0.0, 3.0, 0.0)))) {
		discard;
	}
	// a round flake with a bright core and a soft rim; close flakes are softer, like out of focus
	float r = length(UV - 0.5) * 2.0;
	float soft = mix(0.25, 0.65, smoothstep(6.0, 2.0, d));
	float a = 1.0 - smoothstep(1.0 - soft, 1.0, r);
	a *= mix(0.55, 1.0, v_seed) * smoothstep(1.2, 2.2, d);
	if (a < 0.02) {
		discard;
	}
	ALBEDO = mix(vec3(0.8, 0.85, 0.95), vec3(0.97, 0.98, 1.0), v_seed);
	ALPHA = a;
}
