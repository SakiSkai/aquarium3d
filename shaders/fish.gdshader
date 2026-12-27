// Procedural fish skin: countershading, procedural scale relief, view-angle
// iridescence, wet sheen, translucent fins — all fragment-stage (no vertex()).
// Vertex color R = dorsal factor, G = fin flag, A = eye flag.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 col_back = vec3(0.10, 0.16, 0.22);
uniform vec3 col_side = vec3(0.55, 0.62, 0.68);
uniform vec3 col_belly = vec3(0.85, 0.88, 0.90);
uniform vec3 col_fin = vec3(0.75, 0.80, 0.85);
uniform float scale_density = 90.0;
uniform float sheen = 0.5;
uniform float fin_alpha = 0.55;
uniform float iridescence = 0.25;

void fragment() {
	float dorsal = COLOR.r;
	float is_fin = COLOR.g;
	float is_eye = COLOR.a;

	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);

	vec3 base;
	float rough;
	float metal;

	if (is_eye > 0.5) {
		// Glossy dark eye with a sharp highlight.
		base = vec3(0.015, 0.015, 0.02);
		rough = 0.05;
		metal = 0.0;
	} else if (is_fin > 0.5) {
		// Translucent fin membrane with ray structure.
		base = col_fin;
		float rays = 0.5 + 0.5 * sin(UV.x * 60.0);
		base *= 0.85 + 0.15 * rays;
		rough = 0.5;
		metal = 0.0;
		ALPHA = fin_alpha;
	} else {
		// Countershading: belly -> side -> back.
		base = mix(col_belly, col_side, smoothstep(0.0, 0.45, dorsal));
		base = mix(base, col_back, smoothstep(0.45, 1.0, dorsal));

		// Procedural scale relief: hex-ish grid, darker groove lines.
		vec2 g = vec2(UV.x * scale_density, UV.y * scale_density * 0.6);
		float sc = 0.5 + 0.5 * sin(g.x * 6.2831) * sin(g.y * 6.2831);
		base *= 0.90 + 0.10 * sc;

		// View-angle iridescence: hue shifts at grazing angles only.
		float iri = sin(fresnel * 6.2831 * 1.5 + UV.y * 3.0);
		base += vec3(iri * 0.5, sin(iri * 3.14159) * 0.3, -iri * 0.4) * iridescence * fresnel;

		// Lateral stripe hint.
		float stripe = smoothstep(0.06, 0.0, abs(dorsal - 0.5));
		base = mix(base, base * 1.25, stripe * 0.4);
		rough = 0.32;
		metal = 0.12;
	}

	vec3 col = base;
	col += vec3(0.9, 0.95, 1.0) * fresnel * sheen * (1.0 - is_fin * 0.7);

	ALBEDO = col;
	if (is_fin < 0.5) {
		ALPHA = 1.0;
	}
	ROUGHNESS = rough;
	METALLIC = metal;
}