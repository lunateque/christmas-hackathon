shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// RGBA8 96x96 dynamic 3-layer snow texture:
// R = snow height (0..1 -> 0..max_height)
// G = melted slush / water puddle (0..1)
// B = frozen mirror ice / crystalline crust (0..1)
// A = density/crust layer (0 = soft powder, 0.5 = packed crust, 1.0 = frozen crystal crust)
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D snow_tex : filter_linear_mipmap, repeat_enable;
uniform bool has_snow_tex = false;
uniform float max_height = 2.3;
uniform float world_size = 32.0;
uniform float grid_res = 96.0;
uniform float blizzard_gold = 0.0; // 0..1 during Golden Blizzard event!

varying vec2 v_uv;
varying float v_cavity;
varying float v_slope;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_uv = UV;
	vec4 d = textureLod(height_tex, UV, 0.0);
	float h = d.r * max_height;

	if (d.r < 0.012 && d.b < 0.05 && d.g < 0.05) {
		VERTEX.y = -0.06;
	} else {
		VERTEX.y = h;
	}

	float step_uv = 1.0 / grid_res;
	float hL = textureLod(height_tex, clamp(UV - vec2(step_uv, 0.0), vec2(0.0), vec2(1.0)), 0.0).r * max_height;
	float hR = textureLod(height_tex, clamp(UV + vec2(step_uv, 0.0), vec2(0.0), vec2(1.0)), 0.0).r * max_height;
	float hD = textureLod(height_tex, clamp(UV - vec2(0.0, step_uv), vec2(0.0), vec2(1.0)), 0.0).r * max_height;
	float hU = textureLod(height_tex, clamp(UV + vec2(0.0, step_uv), vec2(0.0), vec2(1.0)), 0.0).r * max_height;

	float cell_w = world_size / grid_res;
	vec3 n = normalize(vec3(hL - hR, 2.0 * cell_w, hD - hU));
	NORMAL = n;

	float avg_nb = (hL + hR + hD + hU) * 0.25;
	v_cavity = clamp((avg_nb - h) * 2.8, 0.0, 1.0);
	v_slope = clamp(1.0 - n.y, 0.0, 1.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 d = texture(height_tex, v_uv);
	float h = d.r;
	float wet = d.g;
	float ice = d.b;
	float hardness = d.a; // 0 = soft powder, ~0.5 = packed blue drift, ~1.0 = crystalline ice crust

	if (h < 0.012 && ice < 0.05 && wet < 0.05) {
		discard;
	}

	vec3 grain = vec3(1.0);
	if (has_snow_tex) {
		vec3 st = texture(snow_tex, v_uv * 9.0).rgb;
		grain = mix(vec3(0.72), vec3(1.10), st);
	} else {
		float g1 = sin(v_uv.x * 160.0) * cos(v_uv.y * 160.0) * 0.04;
		grain = vec3(0.96 + g1);
	}

	// Visually distinct 3-layer snow strata so players READ snow toughness at a glance!
	vec3 soft_powder  = vec3(0.58, 0.67, 0.80); // Layer 1: fluffy twilight snow
	vec3 packed_drift = vec3(0.36, 0.48, 0.72); // Layer 2: dense sapphire packed snow
	vec3 crystal_crust = vec3(0.32, 0.68, 0.86); // Layer 3: crystalline frozen crust
	vec3 deep_trench  = vec3(0.19, 0.27, 0.48);

	// Blend base by layer hardness (exposed when digging down or on dense drifts!)
	vec3 snow_col = mix(soft_powder, packed_drift, smoothstep(0.15, 0.55, hardness));
	snow_col = mix(snow_col, crystal_crust, smoothstep(0.62, 0.92, hardness));
	snow_col = mix(snow_col, deep_trench, clamp(v_cavity * 0.88 + v_slope * 0.52, 0.0, 0.88));
	snow_col *= grain;

	// Golden Blizzard shimmer tint on snow crests
	snow_col = mix(snow_col, vec3(0.76, 0.68, 0.48), blizzard_gold * 0.25 * smoothstep(0.1, 0.5, h));

	float edge_frost = smoothstep(0.012, 0.065, h);
	snow_col = mix(vec3(0.38, 0.44, 0.56), snow_col, edge_frost);

	vec3 wet_col = vec3(0.14, 0.22, 0.34);
	vec3 ice_col = vec3(0.46, 0.80, 0.94);

	vec3 col = mix(snow_col, wet_col, clamp(wet * 0.88, 0.0, 1.0));
	col = mix(col, ice_col, clamp(ice, 0.0, 1.0));

	// Twinkling crystalline snow sparkles (brighter on frozen crust & during Golden Blizzard!)
	vec2 sp_cell = floor(v_uv * 280.0);
	float sp_rand = hash21(sp_cell);
	float sparkle_thresh = mix(0.985, 0.968, clamp(hardness * 0.6 + blizzard_gold * 0.5, 0.0, 1.0));
	float sparkle = step(sparkle_thresh, sp_rand) * (0.5 + 0.5 * sin(TIME * 2.8 + sp_rand * 40.0 + v_world_pos.x * 3.0));
	float ice_glint = sin((v_uv.x + v_uv.y) * 48.0 - TIME * 2.2) * 0.5 + 0.5;
	vec3 sp_col = mix(vec3(0.95, 0.92, 0.82), vec3(1.0, 0.84, 0.35), blizzard_gold);
	vec3 emit = sp_col * sparkle * (0.38 + blizzard_gold * 0.35) * smoothstep(0.04, 0.22, h) * (1.0 - wet);
	emit += crystal_crust * smoothstep(0.68, 0.98, hardness) * (0.08 + 0.12 * pow(ice_glint, 3.0));
	emit += ice_col * ice * (0.14 + 0.18 * pow(ice_glint, 4.0));

	ALBEDO = col;
	EMISSION = emit;
	ROUGHNESS = mix(0.86, 0.08, clamp(ice + wet * 0.55 + smoothstep(0.7, 1.0, hardness) * 0.45, 0.0, 1.0));
	SPECULAR = mix(0.28, 1.0, clamp(ice + wet * 0.55 + smoothstep(0.7, 1.0, hardness) * 0.45, 0.0, 1.0));
}
