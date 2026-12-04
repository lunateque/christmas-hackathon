shader_type canvas_item;

// Cozy Hoffmann PS1 post-shader + Blizzard Frost/Wind + Freeze Hypothermia + Warm Fireplace Glow + Damage Flash!
uniform bool enabled = true;
uniform vec2 low_res = vec2(640.0, 360.0);
uniform float color_levels = 26.0;
uniform float dither_strength = 0.028;
uniform float chroma_strength = 0.0010;
uniform float storm_fx = 0.0;     // 0..1 Blizzard frost & wind streaks
uniform float freeze_fx = 0.0;    // 0..1 Deep icy border when player is freezing / frozen!
uniform float cozy_warmth = 0.0;  // 0..1 Warm amber fireplace glow when sheltered inside Drosselmeyer's Shop!
uniform float damage_flash = 0.0; // 0..1 Crimson hit pulse

float bayer4(vec2 p) {
	vec2 c = floor(mod(p, 4.0));
	int idx = int(c.y) * 4 + int(c.x);
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void fragment() {
	vec3 col;
	if (!enabled) {
		col = texture(TEXTURE, UV).rgb;
	} else {
		vec2 off = (UV - vec2(0.5)) * (chroma_strength + damage_flash * 0.0045);
		float r = texture(TEXTURE, UV + off).r;
		float g = texture(TEXTURE, UV).g;
		float b = texture(TEXTURE, UV - off).b;
		col = vec3(r, g, b);

		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 warm_hi = vec3(1.03, 0.99, 0.93);
		vec3 cool_sh = vec3(0.95, 0.97, 1.04);
		col *= mix(cool_sh, warm_hi, smoothstep(0.25, 0.85, luma));

		float d = (bayer4(UV * low_res) - 0.5) * dither_strength;
		col = clamp(col + vec3(d), vec3(0.0), vec3(1.0));
		col = floor(col * color_levels + 0.5) / color_levels;

		vec2 v = (UV - vec2(0.5)) * 1.1;
		float vig = clamp(1.0 - dot(v, v) * 0.24, 0.74, 1.0);
		col *= vig;
	}

	// Dynamic Blizzard VFX (muted when sheltered indoors!)
	float eff_storm = storm_fx * (1.0 - cozy_warmth * 0.78);
	if (eff_storm > 0.01) {
		vec2 d_edge = (UV - vec2(0.5)) * 2.0;
		float rim = smoothstep(0.52, 1.32, length(d_edge));
		float ice_grain = hash21(floor(UV * vec2(180.0, 100.0)));
		float frost = rim * eff_storm * (0.38 + 0.24 * ice_grain);
		vec3 frost_col = mix(vec3(0.72, 0.88, 1.0), vec3(1.0, 0.93, 0.72), 0.22);
		col = mix(col, frost_col, clamp(frost, 0.0, 0.68));

		float diag1 = UV.y * 26.0 + UV.x * 9.0 - TIME * 5.5;
		float diag2 = UV.y * 44.0 + UV.x * 13.0 - TIME * 8.2;
		float w1 = pow(0.5 + 0.5 * sin(diag1 + sin(UV.x * 5.0 - TIME * 2.4) * 1.4), 8.0);
		float w2 = pow(0.5 + 0.5 * sin(diag2 - cos(UV.x * 7.0 - TIME * 3.1) * 1.2), 10.0);
		float gust_env = 0.55 + 0.45 * sin(UV.x * 3.5 - TIME * 2.8 + UV.y * 2.0);
		float gust = (w1 * 0.65 + w2 * 0.45) * gust_env * eff_storm * 0.28;
		col = clamp(col + vec3(0.92, 0.96, 1.0) * gust, vec3(0.0), vec3(1.0));
	}

	// Hypothermia / Frozen Ice Rim
	if (freeze_fx > 0.01) {
		float edge = smoothstep(0.28, 1.18, length((UV - vec2(0.5)) * 2.0));
		float crystal = hash21(floor(UV * vec2(140.0, 80.0)));
		vec3 ice_rim = mix(vec3(0.42, 0.80, 1.0), vec3(0.86, 0.96, 1.0), crystal);
		col = mix(col, ice_rim, clamp(edge * freeze_fx * 0.85, 0.0, 0.85));
	}

	// Cozy Fireplace Glow inside Drosselmeyer's Shop!
	if (cozy_warmth > 0.01) {
		float fire_flick = 0.92 + 0.08 * sin(TIME * 11.0 + sin(TIME * 4.3));
		col = mix(col, col * vec3(1.18, 0.96, 0.78) + vec3(0.06, 0.03, 0.01), cozy_warmth * 0.55 * fire_flick);
	}

	// Crimson hit flash
	if (damage_flash > 0.01) {
		float edge = smoothstep(0.32, 1.15, length((UV - vec2(0.5)) * 2.0));
		col = mix(col, vec3(0.95, 0.14, 0.18), clamp(edge * damage_flash * 0.78, 0.0, 0.8));
	}

	COLOR = vec4(col, 1.0);
}
