// Procedural fish skin: countershading, procedural scale relief, view-angle
// iridescence, wet sheen, translucent fins, projected caustics — all
// fragment-stage only.
// IMPORTANT (engine quirk): any use of the POSITION built-in inside a user
// vertex() silently kills the draw call in this build, so caustics are driven
// by the UV attribute (available fragment-stage) instead of object position.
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
uniform float caustic_strength = 1.0;
uniform float caustic_scale = 6.0;
uniform float caustic_speed = 0.6;
uniform vec3 caustic_color = vec3(0.75, 0.92, 1.0);

// Hash + voronoi helpers (same pattern as sand.gdshader).
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return -1.0 + 2.0 * fract(sin(p) * 43758.5453);
}

float caustic_pattern(vec2 p, float t) {
	// Two scrolling voronoi layers; bright cell borders = caustic lines.
	float c = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (1.0 + float(i) * 0.35) + vec2(t * (0.7 + float(i) * 0.4), -t * (0.5 + float(i) * 0.3));
		vec2 ip = floor(q);
		vec2 fp = fract(q);
		float d = 1.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 g = vec2(float(x), float(y));
				vec2 o = 0.5 + 0.45 * sin(t * 0.8 + 6.2831 * hash2(ip + g));
				vec2 r = g + o - fp;
				d = min(d, dot(r, r));
			}
		}
		c += pow(clamp(1.0 - sqrt(d) * 1.6, 0.0, 1.0), 3.0);
	}
	return c * 0.5;
}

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
	float caus = 0.0;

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

		// Projected caustics (UV-driven; caustic light arrives from above,
		// so weight by the dorsal factor: 0 = belly, 1 = back).
		caus = caustic_pattern(UV * caustic_scale, TIME * caustic_speed) * caustic_strength;
		caus *= 0.3 + 0.7 * dorsal;
		base += caustic_color * caus * 0.30;
		rough = 0.32;
		metal = 0.12;
	}

	vec3 col = base;
	col += vec3(0.9, 0.95, 1.0) * fresnel * sheen * (1.0 - is_fin * 0.7);

	ALBEDO = col;
	EMISSION = caustic_color * caus * 0.12;
	if (is_fin < 0.5) {
		ALPHA = 1.0;
	}
	ROUGHNESS = rough;
	METALLIC = metal;
}