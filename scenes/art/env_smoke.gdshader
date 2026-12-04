// Chimney smoke puffs (CPUParticles3D): camera-facing blocky discs that fade out as they rise.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.58, 0.58, 0.74, 0.5);

void vertex() {
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	bb = bb * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	vec2 q = (floor(UV * 8.0) + 0.5) / 8.0 * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) {
		discard;
	}
	ALBEDO = tint.rgb * (1.08 - 0.25 * r);
	ALPHA = tint.a * COLOR.a * (1.0 - r * r * 0.5);
}
