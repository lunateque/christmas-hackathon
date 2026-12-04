// Shared night-snow look for the ground snow and the snow cover on roofs and props.
// Snow reads as snow, not as blue paint: a lavender-white glow from the sky on faces that look up,
// cool violet on walls and hollows, a soft desaturated moonlight on the facets, and lamps keep
// their own warm colour so snow under a lantern turns into an orange pool.

uniform vec3 snow_albedo : source_color = vec3(0.95, 0.94, 1.0);
// Sky glow on faces that look up (sRGB) and in the shade of walls and hollows.
uniform vec3 snow_lit : source_color = vec3(0.80, 0.78, 0.95);
uniform vec3 snow_shade : source_color = vec3(0.60, 0.58, 0.74);
uniform float sky_glow = 0.3;
// The moon only shapes the facets; its colour is replaced by a soft lavender.
uniform vec3 moon_tint : source_color = vec3(0.86, 0.85, 1.0);
uniform float moon_gain = 0.3;
// Lamps light a pool under themselves; their long tails are cut so the town's many lamps
// do not wash the whole square in orange.
uniform float lamp_gain = 0.9;
// Fixed key direction so every flat facet gets its own shade even where no light reaches.
uniform vec3 key_dir = vec3(0.45, 0.8, 0.4);

vec3 snow_sky(vec3 world_normal) {
	float up = clamp(world_normal.y, 0.0, 1.0);
	float key = clamp(dot(world_normal, normalize(key_dir)) * 0.5 + 0.5, 0.0, 1.0);
	float t = clamp(up * 0.6 + key * 0.4, 0.0, 1.0);
	return mix(snow_shade, snow_lit, t * t) * sky_glow;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float wrap = clamp((nl + 0.3) / 1.3, 0.0, 1.0);
		DIFFUSE_LIGHT += moon_tint * wrap * ATTENUATION * moon_gain;
	} else {
		float pool = ATTENUATION * smoothstep(0.08, 0.3, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR * pool * clamp(nl * 0.8 + 0.2, 0.0, 1.0) * lamp_gain / PI;
	}
}
