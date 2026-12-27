// Animated water surface: fragment-only layered sine ripple normals, fresnel
// transparency and sky reflection tint. Double-sided.
// NOTE: intentionally no vertex() — in this engine build, writing POSITION or
// a varying inside vertex() silently kills the draw call; the ripple normals
// are reconstructed per-fragment from the PlaneMesh's native 0..1 UVs.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform float wave_speed = 1.0;
uniform float wave_amp = 1.0;
uniform vec3 deep_color = vec3(0.02, 0.10, 0.13);
uniform vec3 sky_tint = vec3(0.55, 0.70, 0.80);
uniform float alpha_base = 0.35;
uniform vec2 plane_size = vec2(1.176, 0.476);

float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += sin(p.x * 21.0 + t * 1.9) * 0.35;
	h += sin(p.y * 33.0 - t * 2.4) * 0.25;
	h += sin((p.x + p.y) * 13.0 + t * 1.2) * 0.45;
	h += sin((p.x - p.y * 1.7) * 41.0 - t * 3.1) * 0.12;
	return h * 0.0035 * wave_amp;
}

vec2 wave_gradient(vec2 p, float t) {
	float e = 0.004;
	float hx = wave_height(p + vec2(e, 0.0), t) - wave_height(p - vec2(e, 0.0), t);
	float hy = wave_height(p + vec2(0.0, e), t) - wave_height(p - vec2(0.0, e), t);
	return vec2(hx, hy) / (2.0 * e);
}

void fragment() {
	float t = TIME * wave_speed;
	// Object-space XZ from native PlaneMesh UVs.
	vec2 p = (UV - 0.5) * plane_size;
	vec2 g = wave_gradient(p, t);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 v = normalize(VIEW);
	float facing = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);

	vec3 col = mix(deep_color, sky_tint, fresnel);
	// Specular glint from the ripple normals.
	vec3 light_dir = normalize(vec3(0.4, 0.8, 0.3));
	float spec = pow(max(dot(reflect(-v, n), light_dir), 0.0), 90.0);
	col += vec3(1.0, 0.98, 0.9) * spec * 0.8;

	ALBEDO = col;
	ALPHA = clamp(alpha_base + fresnel * 0.55 + spec * 0.4, 0.0, 1.0);
}