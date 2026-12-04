shader_type canvas_item;
// Post pass over the low-resolution 3D frame: warm highlights / cold shadows, ordered dither,
// gentle colour quantisation and a vignette. The UI is drawn above this, untouched.

uniform vec2 low_res = vec2(640.0, 360.0);
uniform float levels = 32.0;
uniform float dither = 0.035;
uniform float vignette = 0.28;
uniform float warmth = 0.0;   // 0 outside, 1 inside the workshop

float bayer4(vec2 p) {
	ivec2 c = ivec2(mod(p, 4.0));
	int i = c.y * 4 + c.x;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 cold = vec3(0.92, 0.95, 1.08);
	vec3 warm = vec3(1.08, 1.0, 0.88);
	col *= mix(cold, warm, smoothstep(0.2, 0.8, luma));
	col = mix(col, col * vec3(1.06, 0.98, 0.9), warmth * 0.6);
	col += (bayer4(floor(UV * low_res)) - 0.5) * dither;
	col = floor(clamp(col, 0.0, 1.0) * levels + 0.5) / levels;
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * vignette * 2.0;
	COLOR = vec4(col, 1.0);
}
