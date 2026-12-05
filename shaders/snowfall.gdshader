shader_type spatial;
// Falling snow moved entirely on the GPU: a MultiMesh of quads whose instance positions are fixed random
// points in a box. The vertex shader drifts each one with the wind over TIME and wraps it around the camera,
// so the snow is always there and costs the CPU nothing (CPU particles cost a browser several ms a frame).
// The same shader draws the blizzard (faster, sideways, `strength` shows only part of the flakes).
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform vec3 cam_pos = vec3(0.0);
uniform vec3 box = vec3(36.0, 14.0, 36.0);
uniform vec3 wind = vec3(0.35, -1.25, 0.12);   // metres per second
uniform float flutter = 1.0;
uniform float strength = 1.0;                   // share of the flakes shown
uniform float rise = 4.0;                       // the box sits this far above the camera's middle
uniform vec3 box_min = vec3(0.0);               // the workshop: no snow falls inside
uniform vec3 box_max = vec3(0.0);

varying vec3 v_world;
varying float v_seed;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	v_seed = hash(id + 1.0);
	float shown = hash(id + 7.0);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 p = base + wind * TIME * (0.7 + v_seed * 0.6);
	float t = TIME * (0.6 + v_seed * 0.8) + v_seed * 40.0;
	p += vec3(sin(t) * 0.18, 0.0, cos(t * 0.7) * 0.14) * flutter;
	vec3 centre = cam_pos + vec3(0.0, rise, 0.0);
	vec3 rel = mod(p - centre + box * 0.5, box) - box * 0.5;
	vec3 w = centre + rel;
	v_world = w;
	float s = (0.6 + v_seed * 0.7) * step(shown, strength);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, vec4(w, 1.0));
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
