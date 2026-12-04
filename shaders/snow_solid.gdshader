shader_type spatial;
// Snow on loose objects: the fill of buckets, sled and hoppers, and the chunks thrown by digging.
// Same night-snow look as the ground (see snow_light.gdshaderinc), flat-shaded facets.
render_mode cull_back, specular_disabled;

#include "res://shaders/snow_light.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VERTEX) > 0.0) {
		n = -n;
	}
	NORMAL = n;
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	ALBEDO = snow_albedo * (0.95 + 0.06 * hash(floor(v_world.xz * 12.0 + v_world.y * 5.0)));
	EMISSION = ALBEDO * snow_sky(wn);
	ROUGHNESS = 1.0;
}
