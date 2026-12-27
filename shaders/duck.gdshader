// Rubber-duck PVC skin: matte-to-satin dielectric with a wet grazing sheen
// and projected voronoi caustics (UV-driven, same function as fish.gdshader).
// IMPORTANT (engine quirk): any use of the POSITION built-in inside a user
// vertex() silently kills the draw call in this build, so caustics use the UV
// attribute instead of object position. Caustic light arrives from above, so
// the pattern is weighted toward upward-facing surfaces.
shader_type spatial;
render_mode cull_back;

uniform vec3 albedo : source_color = vec3(1.0, 0.82, 0.10);
uniform float roughness = 0.25;
uniform float sheen = 0.35;
uniform float caustic_strength = 0.5;
uniform float caustic_scale = 8.0;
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
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);

	vec3 base = albedo;
	// Caustics on upward-facing surfaces (fixed light-from-above approx).
	float up = clamp(n.y * 0.5 + 0.5, 0.0, 1.0);
	float caus = caustic_pattern(UV * caustic_scale, TIME * caustic_speed) * caustic_strength;
	caus *= 0.25 + 0.75 * up * up;
	base += caustic_color * caus * 0.25;

	// Dielectric wet sheen at grazing angles (clearcoat approximation).
	float fresnel = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	base += vec3(0.9, 0.95, 1.0) * fresnel * sheen * 0.5;

	ALBEDO = base;
	EMISSION = caustic_color * caus * 0.10;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}