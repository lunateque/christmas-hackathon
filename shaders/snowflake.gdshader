shader_type spatial;
// Falling snowflake: a camera-facing square, unshaded, hidden inside the workshop box.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 box_min = vec3(0.0);
uniform vec3 box_max = vec3(0.0);

varying vec3 v_world;

void vertex() {
	v_world = MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	if (distance(v_world, CAMERA_POSITION_WORLD) < 1.2) {
		discard;
	}
	if (all(greaterThan(v_world, box_min)) && all(lessThan(v_world, box_max + vec3(0.0, 3.0, 0.0)))) {
		discard;
	}
	ALBEDO = vec3(0.92, 0.94, 1.0);
}
