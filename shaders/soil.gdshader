// Dark, fine-grained planted substrate under the Monte Carlo carpet.
shader_type spatial;
render_mode cull_back;

uniform float caustic_strength = 0.32;
uniform vec3 caustic_color = vec3(0.55, 0.75, 0.44);
uniform float caustic_speed = 0.42;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * vec2(82.0, 34.0);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float n = hash21(cell);
	float grain = hash21(cell + floor(f * 4.0));
	float caustic = pow(max(0.0, sin(p.x * 0.31 + sin(p.y * 0.23 + TIME * caustic_speed) * 1.4 + TIME * 0.3)), 16.0);
	vec3 soil = vec3(0.045, 0.058, 0.026) * (0.78 + n * 0.28 + grain * 0.10);
	ALBEDO = soil + caustic_color * caustic * caustic_strength * 0.22;
	ROUGHNESS = 0.97;
	EMISSION = caustic_color * caustic * caustic_strength * 0.08;
}
