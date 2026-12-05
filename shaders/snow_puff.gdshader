shader_type spatial;
// Snow thrown by shovels and blades: camera-facing round lumps of snow with a lit top and a cold
// shadowed underside, so they read as balls of snow instead of flat squares. `softness` turns the
// same shader into powder (soft, ragged, fading) or clumps (firm edged). The particle colour ramp
// fades them out over their life (COLOR.a).
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform float softness = 0.2;
uniform float ragged = 0.15;          // how lumpy the outline is
uniform float opacity = 1.0;
uniform vec3 lit = vec3(0.98, 0.99, 1.0);
uniform vec3 shade = vec3(0.42, 0.49, 0.74);

varying float v_seed;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_seed = hash(float(INSTANCE_ID) + 3.0);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ang = atan(p.y, p.x);
	// a lumpy outline: a few bumps, turned differently for every lump
	float bumps = sin(ang * 3.0 + v_seed * 6.28) * 0.5 + sin(ang * 5.0 - v_seed * 11.0) * 0.5;
	float r = length(p) * (1.0 + bumps * ragged);
	float a = 1.0 - smoothstep(1.0 - softness - 0.05, 1.0, r);
	a *= COLOR.a * opacity;
	if (a < 0.03) {
		discard;
	}
	// light from above: the top of the lump is bright, the bottom takes the night's blue
	float up = clamp(0.5 - p.y * 0.5 + 0.15, 0.0, 1.0);
	float rim = smoothstep(0.4, 1.0, r);
	vec3 col = mix(shade, lit, up);
	col = mix(col, shade, rim * 0.35);
	ALBEDO = col * mix(0.9, 1.05, v_seed);
	ALPHA = a;
}
