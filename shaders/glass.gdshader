// Physically-based aquarium glass (fragment-only).
// Dielectric reflectance from real IOR (~1.51), Beer-Lambert thickness
// tint, screen-space refraction bend, subtle scratch roughness.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D screen_tex : source_color, hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float glass_ior = 1.51;
uniform float pane_thickness = 0.012;
uniform vec3 tint = vec3(0.93, 0.99, 0.98);
uniform vec3 absorption = vec3(0.30, 0.55, 0.48); // extinction coefficients
uniform float bend = 0.35;
uniform float reflect_strength = 1.0;
uniform float scratch = 0.06;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float cos_t = clamp(abs(dot(n, v)), 0.0, 1.0);

	// Dielectric Fresnel reflectance at normal incidence from IOR.
	float f0 = pow((glass_ior - 1.0) / (glass_ior + 1.0), 2.0);
	float fresnel = f0 + (1.0 - f0) * pow(1.0 - cos_t, 5.0);

	// Screen-space refraction bend: view refracted through the pane.
	vec3 rd = refract(-v, n, 1.0 / glass_ior);
	vec2 off = rd.xy * bend * 0.02 * (1.0 - cos_t);
	vec3 behind = texture(screen_tex, SCREEN_UV + off).rgb;

	// Beer-Lambert tint through the pane (grazing = longer path).
	vec3 thick_tint = exp(-absorption * pane_thickness * (1.0 + (1.0 - cos_t) * 6.0) * 30.0);
	vec3 col = behind * tint * mix(thick_tint, vec3(1.0), cos_t);

	// Environment reflection weighted by fresnel.
	col += vec3(0.06, 0.07, 0.08) * fresnel * reflect_strength * 8.0;

	// Very subtle scratch sparkle.
	float s = sin(UV.x * 900.0 + UV.y * 137.0) * sin(UV.y * 620.0 - UV.x * 231.0);
	col *= 1.0 + s * scratch;

	ALBEDO = col;
	ALPHA = clamp(0.06 + fresnel * 0.9, 0.0, 1.0);
}