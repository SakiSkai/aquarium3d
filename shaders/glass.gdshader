// Physically-based aquarium glass (fragment-only).
// Dielectric reflectance from real IOR (~1.51), Beer-Lambert thickness
// tint, screen-space refraction bend, subtle scratch roughness.
shader_type spatial;
// Panes are closed thin solids: only the face toward the camera is shaded.
// Drawing both sides amplified refraction and produced doubled texture edges.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D screen_tex : source_color, hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float glass_ior = 1.51;
uniform float pane_thickness = 0.012;
uniform vec3 tint = vec3(0.93, 0.99, 0.98);
uniform vec3 absorption = vec3(0.30, 0.55, 0.48); // extinction coefficients
uniform float bend = 0.35;
uniform float reflect_strength = 1.0;
uniform float scratch = 0.12;

// Optional scratch-brush overlay (front pane only; enabled from GDScript).
uniform sampler2D scratch_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float scratch_fac = 0.0;
// Optional grime overlay (all panes; enabled from GDScript). Leakage-brush
// mask darkens/tints the pane subtly so imperfections read from every side,
// including from inside the water (closed pane meshes shade their visible face).
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap;
uniform float dirt_fac = 0.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float cos_t = clamp(abs(dot(n, v)), 0.0, 1.0);

	// Dielectric Fresnel reflectance at normal incidence from IOR.
	float f0 = pow((glass_ior - 1.0) / (glass_ior + 1.0), 2.0);
	float fresnel = f0 + (1.0 - f0) * pow(1.0 - cos_t, 5.0);

	// Screen-space refraction bend: view refracted through the pane.
	// Per-channel IOR (crown-glass dispersion, R 1.505 / G 1.510 / B 1.518):
	// each channel gets its own refract direction; the per-channel magnitude
	// gains (0.85 / 1.0 / 1.15) keep the fringe subdued so the background
	// remains coherent through the pane instead of splitting into visible bands.
	float ior_r = glass_ior - 0.005;
	float ior_b = glass_ior + 0.008;
	float mag = bend * 0.0045 * (1.0 - cos_t);
	vec2 off_r = refract(-v, n, 1.0 / ior_r).xy * mag * 0.85;
	vec2 off = refract(-v, n, 1.0 / glass_ior).xy * mag;
	vec2 off_b = refract(-v, n, 1.0 / ior_b).xy * mag * 1.15;
	vec3 behind;
	behind.r = texture(screen_tex, SCREEN_UV + off_r).r;
	behind.g = texture(screen_tex, SCREEN_UV + off).g;
	behind.b = texture(screen_tex, SCREEN_UV + off_b).b;

	// Beer-Lambert tint through the pane (grazing = longer path).
	vec3 thick_tint = exp(-absorption * pane_thickness * (1.0 + (1.0 - cos_t) * 6.0) * 30.0);
	vec3 col = behind * tint * mix(thick_tint, vec3(1.0), cos_t);

	// Environment reflection weighted by fresnel.
	col += vec3(0.06, 0.07, 0.08) * fresnel * reflect_strength * 8.0;

	// Very subtle scratch sparkle (procedural) + optional brush texture overlay.
	float s = sin(UV.x * 900.0 + UV.y * 137.0) * sin(UV.y * 620.0 - UV.x * 231.0);
	col *= 1.0 + s * scratch;
	if (scratch_fac > 0.001) {
		vec3 br = texture(scratch_tex, UV).rgb;
		col *= mix(vec3(1.0), br, scratch_fac);
	}
	if (dirt_fac > 0.001) {
		// Grime streaks: darken toward the dark channels of the brush mask.
		vec3 d = texture(dirt_tex, UV * vec2(1.0, 1.7) + vec2(0.11, 0.37)).rgb;
		float lum = dot(d, vec3(0.333));
		col *= mix(vec3(1.0), vec3(0.72, 0.78, 0.70), (1.0 - lum) * dirt_fac);
	}

	ALBEDO = col;
	ALPHA = clamp(0.06 + fresnel * 0.9, 0.0, 1.0);
}
