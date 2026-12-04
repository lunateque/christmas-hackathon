shader_type spatial;
// Snow cover overlay for the snow-free art models: everything that faces the sky gets a cap of snow
// with a ragged, pixel-stepped edge. Used as material_overlay on town meshes. Nothing inside the workshop.
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled;

#include "res://shaders/snow_light.gdshaderinc"

uniform float threshold = 0.55;
uniform vec3 box_min = vec3(0.0);
uniform vec3 box_max = vec3(0.0);

varying vec3 v_world;
varying vec3 v_wnormal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 15731.743);
}

void fragment() {
	if (all(greaterThan(v_world, box_min)) && all(lessThan(v_world, box_max))) {
		discard;
	}
	// Faceted normal so each flat face is either covered or not, like the carved toy look.
	vec3 vn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	// The derivative's sign depends on the render target's Y flip: orient it to face the camera.
	if (dot(vn, VERTEX) > 0.0) {
		vn = -vn;
	}
	vec3 fn = normalize((INV_VIEW_MATRIX * vec4(vn, 0.0)).xyz);
	float up = fn.y;
	vec2 px = floor(v_world.xz * 10.0 + v_world.y * 3.0);
	float ragged = (hash(px) - 0.5) * 0.18;
	if (up < threshold + ragged) {
		discard;
	}
	ALBEDO = snow_albedo * (0.93 + 0.07 * hash(px * 0.37));
	EMISSION = ALBEDO * snow_sky(fn);
	ROUGHNESS = 1.0;
}
