// Static snow outside the diggable area (hills and the town edges): same look as the gameplay ground snow
// (lavender-white, flat-shaded facets, a cold sky fill), so the two meet without a seam.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D snow_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 snow_top : source_color = vec3(0.86, 0.88, 1.0);
uniform vec3 snow_deep : source_color = vec3(0.50, 0.55, 0.86);
uniform vec3 sky_fill = vec3(0.16, 0.18, 0.34);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// flat normals come with the mesh (one normal per facet)
	vec3 wn = (INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz;
	float up = clamp(wn.y, 0.0, 1.0);
	vec3 col = mix(snow_deep, snow_top, clamp(up * up, 0.0, 1.0));
	float far = smoothstep(25.0, 60.0, -VERTEX.z);
	vec2 px = floor(v_world.xz * 8.0);
	col *= mix(0.94 + 0.08 * hash(px), 0.98, far);
	col *= mix(vec3(0.85), vec3(1.1), texture(snow_tex, v_world.xz * 0.25).rgb);
	ALBEDO = col;
	EMISSION = col * sky_fill * (0.6 + 0.4 * up);
	ROUGHNESS = 0.92;
}
