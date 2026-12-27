// Air bubble in water: thin-film look via fresnel rim, transparent core,
// sharp specular highlight. Fragment-only.
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;

uniform vec3 rim_color = vec3(0.75, 0.88, 0.95);
uniform float rim_power = 3.0;
uniform float core_alpha = 0.06;
uniform float rim_alpha = 0.55;
uniform float highlight_strength = 1.2;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, rim_power);

	// Sharp sun glint (matches main light direction).
	vec3 light_dir = normalize(vec3(0.4, 0.8, 0.3));
	vec3 h = normalize(v + light_dir);
	float spec = pow(max(dot(n, h), 0.0), 220.0);

	vec3 col = rim_color * fresnel + vec3(1.0, 0.98, 0.92) * spec * highlight_strength;
	ALBEDO = col;
	ALPHA = clamp(core_alpha + fresnel * rim_alpha + spec, 0.0, 1.0);
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	EMISSION = rim_color * fresnel * 0.25;
}