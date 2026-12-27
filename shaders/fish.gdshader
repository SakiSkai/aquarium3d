// Procedural fish skin: countershaded scales, fresnel wet-sheen and
// translucent fin rays — all in the fragment stage (no vertex(): vertex
// writes silently kill the draw in this engine build). Body undulation is
// done script-side in fish.gd (speed-tied yaw wiggle).
// Vertex color R = dorsal factor (0 belly .. 1 back), G = fin flag.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 col_back = vec3(0.10, 0.16, 0.22);
uniform vec3 col_side = vec3(0.55, 0.62, 0.68);
uniform vec3 col_belly = vec3(0.85, 0.88, 0.90);
uniform vec3 col_fin = vec3(0.75, 0.80, 0.85);
uniform float scale_density = 90.0;
uniform float sheen = 0.5;
uniform float fin_alpha = 0.55;

void fragment() {
	float dorsal = COLOR.r;
	float is_fin = COLOR.g;

	vec3 base;
	if (is_fin > 0.5) {
		base = col_fin;
	} else {
		// Countershading: belly -> side -> back.
		base = mix(col_belly, col_side, smoothstep(0.0, 0.45, dorsal));
		base = mix(base, col_back, smoothstep(0.45, 1.0, dorsal));
		// Scale pattern: fine interference grid, strongest on the sides.
		vec2 g = vec2(UV.x * scale_density, UV.y * scale_density * 0.6);
		float scales = 0.5 + 0.5 * sin(g.x * 6.2831) * sin(g.y * 6.2831);
		base *= 0.92 + 0.08 * scales;
		// Lateral stripe hint.
		float stripe = smoothstep(0.06, 0.0, abs(dorsal - 0.5));
		base = mix(base, base * 1.25, stripe * 0.4);
	}

	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fresnel = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);

	vec3 col = base;
	col += vec3(0.9, 0.95, 1.0) * fresnel * sheen * (1.0 - is_fin * 0.7);

	if (is_fin > 0.5) {
		// Fin ray structure.
		float rays = 0.5 + 0.5 * sin(UV.x * 60.0);
		col *= 0.85 + 0.15 * rays;
		ALBEDO = col;
		ALPHA = fin_alpha;
	} else {
		ALBEDO = col;
		ALPHA = 1.0;
	}
	ROUGHNESS = 0.35;
	METALLIC = 0.15;
}