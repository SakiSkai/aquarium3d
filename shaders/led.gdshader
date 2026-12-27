shader_type spatial;
// Tech-demo RGB LED strip: solid per-bar hue driven by a phase-offset uniform
// (script cycles hue_base, each bar gets its own material + phase => chase).
// HDR values (>1.0) feed Environment glow/bloom.
// NOTE: intentionally no vertex() — vertex writes silently kill the draw in
// this engine build, so the hue is a uniform, not a world-space gradient.
render_mode unshaded, cull_disabled;

uniform float intensity = 12.0;   // HDR emission strength
uniform float hue_base = 0.0;     // animated from script (smooth cycling)
uniform float sat = 0.9;

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 col = hsv2rgb(vec3(fract(hue_base), sat, 1.0)) * intensity;
	ALBEDO = col;
}