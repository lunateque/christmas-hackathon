shader_type spatial;
// Firework sparks: camera-facing points of light instead of little cubes. A hot white core, a coloured glow
// round it and a four-ray glint, turned differently for every spark; added onto the night (blend_add), so
// overlapping sparks burn brighter. The particle colour gives the hue and fades them out (COLOR.a).
// `twinkle` makes a spark flicker on and off, like crackling embers.
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform float twinkle = 0.0;
uniform float glint = 0.6;           // how strong the four rays are
uniform float energy = 1.6;

varying float v_seed;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_seed = hash(float(INSTANCE_ID) + 7.0);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ang = v_seed * 6.2832;
	vec2 q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p;
	float r = length(p);
	float core = 1.0 - smoothstep(0.0, 0.22, r);
	float halo = pow(max(0.0, 1.0 - r), 2.2);
	// four thin rays fading to the edge
	float rays = (max(0.0, 1.0 - abs(q.x) * 14.0) + max(0.0, 1.0 - abs(q.y) * 14.0)) * max(0.0, 1.0 - r);
	float light = core + halo * 0.55 + rays * glint;
	float flick = 1.0;
	if (twinkle > 0.0) {
		flick = mix(1.0, step(0.45, fract(TIME * (5.0 + v_seed * 7.0) + v_seed)), twinkle);
	}
	float a = clamp(light, 0.0, 1.0) * COLOR.a * flick;
	if (a < 0.02) {
		discard;
	}
	// the core burns towards white, the glow keeps the spark's colour
	vec3 col = mix(COLOR.rgb, vec3(1.0, 0.98, 0.92), core * 0.85);
	ALBEDO = col * energy * a;
}
