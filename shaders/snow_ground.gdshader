shader_type spatial;
// Ground snow: a plane displaced by a depth texture (one texel per vertex), flat-shaded facets
// like the carved low-poly snow of the concept art: lavender-white, violet in dug hollows, warm under lamps.
render_mode cull_back, specular_disabled;

#include "res://shaders/snow_light.gdshaderinc"

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D snow_tex : source_color, filter_nearest, repeat_enable;
uniform bool has_tex = false;
uniform float half_size = 20.0;
uniform float cell = 0.3;
uniform int grid = 128;

varying float v_depth;
varying vec3 v_world;

void vertex() {
	ivec2 c = clamp(ivec2(round((VERTEX.xz + vec2(half_size)) / cell)), ivec2(0), ivec2(grid - 1));
	float h = texelFetch(height_tex, c, 0).r;
	v_depth = h;
	VERTEX.y = h > 0.004 ? h : -0.12;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	if (v_depth < 0.025) {
		discard;
	}
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	// The screen-space derivative's sign depends on the render target's Y flip (a SubViewport in
	// the Compatibility renderer flips it): a visible front face always points at the camera.
	if (dot(n, VERTEX) > 0.0) {
		n = -n;
	}
	NORMAL = n;
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	// The floor of a dug hollow sits in the shade of its walls.
	float shallow = 1.0 - smoothstep(0.08, 0.45, v_depth);
	vec2 px = floor(v_world.xz * 8.0);
	vec3 col = snow_albedo * (0.95 + 0.06 * hash(px));
	if (has_tex) {
		col *= mix(vec3(0.9), vec3(1.06), texture(snow_tex, v_world.xz * 0.25).rgb);
	}
	float up = clamp(wn.y, 0.0, 1.0);
	// A few crystals glint.
	float g = step(0.993, hash(px + floor(TIME * 0.7)));
	ALBEDO = col;
	EMISSION = col * snow_sky(wn) * (1.0 - shallow * 0.35) + vec3(0.9, 0.92, 1.0) * g * 0.3 * up;
	ROUGHNESS = 1.0;
}
