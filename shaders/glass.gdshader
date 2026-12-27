// Refractive aquarium glass: samples the screen behind with a normal-based bend,
// adds fresnel-weighted reflection sheen and a depth tint through the pane.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D screen_tex : source_color, hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float bend = 0.35;
uniform vec3 tint = vec3(0.93, 0.99, 0.98);
uniform vec3 absorption = vec3(0.35, 0.62, 0.55);
uniform float reflect_strength = 0.6;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);

	// Screen-space refraction bend, strongest at grazing angles.
	vec2 off = n.xy * bend * 0.02 * (1.0 - facing);
	vec3 behind = texture(screen_tex, SCREEN_UV + off).rgb;

	// Thickness tint: grazing angles look through more glass/water.
	vec3 col = behind * tint * mix(absorption, vec3(1.0), facing);
	col += vec3(0.05, 0.06, 0.07) * fresnel * reflect_strength;
	ALBEDO = col;
	ALPHA = clamp(0.12 + fresnel * 0.55, 0.0, 1.0);
}