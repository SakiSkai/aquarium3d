// Bright, small aquarium bubbles. Instance alpha fades each bubble as it
// reaches the waterline; the rim and glint keep it readable through the glass.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 bubble_tint : source_color = vec3(0.78, 0.93, 1.0);
uniform float rim_power = 2.2;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(abs(dot(n, v)), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	vec3 light_dir = normalize(vec3(0.35, 0.72, 0.42));
	float glint = pow(max(dot(reflect(-light_dir, n), v), 0.0), 42.0);
	float opacity = COLOR.a * clamp(0.12 + rim * 0.82 + glint * 0.9, 0.0, 0.92);
	if (opacity < 0.025) {
		discard;
	}
	ALBEDO = bubble_tint * (0.28 + rim * 0.82) + vec3(glint * 0.45);
	ALPHA = opacity;
	EMISSION = bubble_tint * rim * 0.16;
}
