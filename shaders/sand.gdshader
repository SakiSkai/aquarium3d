// Sand substrate with animated caustic light projection (voronoi-based).
shader_type spatial;
render_mode cull_back;

uniform float sand_events[80]; // 16 * (x, z, t0, strength, radius)
uniform float sand_time = 0.0;
uniform sampler2D pebble_albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D pebble_normal_tex : hint_normal, filter_linear_mipmap;
varying vec3 sand_world_pos;

void vertex() {
	sand_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float displacement = 0.0;
	for (int i = 0; i < 16; i++) {
		float strength = sand_events[i * 5 + 3];
		float age = sand_time - sand_events[i * 5 + 2];
		if (strength <= 0.0 || age < 0.0 || age > 2.2) continue;
		vec2 center = vec2(sand_events[i * 5], sand_events[i * 5 + 1]);
		float radius = sand_events[i * 5 + 4];
		float d = distance(sand_world_pos.xz, center);
		float bowl = exp(-d * d / max(radius * radius, 0.00001));
		float rim = exp(-abs(d - radius * 1.35) * 90.0);
		float settle = exp(-age * 1.35);
		displacement += strength * settle * (-0.00045 * bowl + 0.00022 * rim);
	}
	VERTEX.y += clamp(displacement, -0.0006, 0.0004);
}

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform float uv_scale = 2.0;
uniform float normal_strength = 1.0;
uniform float caustic_strength = 1.0;
uniform float caustic_scale = 14.0;
uniform float caustic_speed = 0.6;
uniform vec3 caustic_color = vec3(0.75, 0.92, 1.0);
uniform float roughness = 0.95;

// Hash + voronoi helpers.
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
	vec2 suv = UV * uv_scale;
	vec3 base = texture(albedo_tex, suv).rgb;
	vec3 pebble_detail = texture(pebble_albedo_tex, suv * 3.2).rgb;
	base = mix(base, base * (0.72 + pebble_detail * 0.55), 0.14);
	float caus = caustic_pattern(suv * caustic_scale, TIME * caustic_speed) * caustic_strength;
	vec3 col = base * (0.85 + caus * caustic_color);
	ALBEDO = col;
	EMISSION = caustic_color * caus * 0.25;
	// Normal-mapped ripple detail folded into the geometry normal.
	vec3 map_n = texture(nrm_tex, suv).xyz * 2.0 - 1.0;
	vec3 pebble_n = texture(pebble_normal_tex, suv * 3.2).xyz * 2.0 - 1.0;
	map_n = mix(map_n, normalize(map_n + pebble_n * 0.35), 0.18);
	vec3 g_n = normalize(NORMAL + vec3(map_n.x, 0.0, map_n.y) * normal_strength);
	NORMAL = g_n;
	ROUGHNESS = clamp(texture(rough_tex, suv).r * roughness + 0.05, 0.05, 1.0);
	METALLIC = 0.0;
}
