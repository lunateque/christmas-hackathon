// Cold violet night sky: gradient, blocky pixel stars, a pale moon. No textures.
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.078, 0.102, 0.2);
uniform vec3 horizon_color : source_color = vec3(0.23, 0.22, 0.42);
uniform vec3 ground_color : source_color = vec3(0.12, 0.15, 0.29);
uniform vec3 moon_dir = vec3(0.45, 0.42, -0.79);
uniform vec3 moon_color : source_color = vec3(0.9, 0.9, 1.0);
uniform float star_density = 0.0035;
// the moon itself is a 3D disc in town.tscn (round at any screen position); the sky only draws its halo
uniform bool draw_moon = false;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(0.0, 0.6, h));
	if (h < 0.0) col = mix(horizon_color, ground_color, smoothstep(0.0, -0.2, h));
	// stars on a coarse direction grid: chunky square pixels
	vec3 cell = floor(d * 220.0);
	float s = hash(cell);
	if (h > 0.05 && s > 1.0 - star_density) {
		col += vec3(0.85, 0.85, 1.0) * (0.5 + 0.5 * sin(TIME * 2.0 + s * 60.0)) * smoothstep(0.05, 0.3, h);
	}
	// moon: blocky disc with darker patches
	vec3 md = normalize(moon_dir);
	float a = dot(d, md);
	if (draw_moon && a > 0.9985) {
		vec3 q = floor((d - md) * 600.0);
		float spot = step(0.78, hash(q * 0.37 + 3.0));
		col = moon_color * (0.92 - spot * 0.15);
	} else {
		col += moon_color * (0.07 * smoothstep(0.96, 0.999, a) + 0.05 * smoothstep(0.85, 1.0, a));
	}
	COLOR = col;
}
