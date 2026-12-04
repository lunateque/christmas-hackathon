// Conveyor belt: the texture scrolls along the belt (UV v). Gameplay sets scroll_speed (texture tiles per second,
// one tile = 2.2 m of belt; positive moves the arrows towards the furnace).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D belt_texture : source_color, filter_nearest, repeat_enable;
uniform float scroll_speed = 0.0;
uniform float offset = 0.0;
void fragment() {
	vec2 uv = UV;
	uv.y += offset + TIME * scroll_speed;   // v falls towards the furnace, the way the arrows point
	ALBEDO = texture(belt_texture, uv).rgb;
	ROUGHNESS = 1.0;
}
