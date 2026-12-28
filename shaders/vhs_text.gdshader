shader_type canvas_item;
render_mode unshaded;

// Screen-space VHS treatment for the PAUSED logo (transparent mode):
// chrome gradient tint, scanline cuts through the glyphs, random tape
// dropouts. No DOF / blur / vignette / chromatic aberration (hard rule).
uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.45;
uniform float dropout_amount : hint_range(0.0, 1.0) = 0.6;
uniform float chrome_amount : hint_range(0.0, 1.0) = 0.6;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec4 c = COLOR;
	vec2 px = SCREEN_UV * screen_size;
	float scan = 0.5 + 0.5 * cos(px.y * 3.14159265);
	float a = c.a * (1.0 - scanline_strength * scan);
	// Occasional dropout rows slice through the logo like damaged tape
	float tq = floor(TIME * 24.0); // quantized clock: cinematic 24 fps
	float row = floor(px.y / 4.0);
	float drop = step(0.97, hash12(vec2(row, tq)));
	a *= 1.0 - drop * dropout_amount;
	// Chrome VHS gradient: bright cool top -> deep blue bottom
	float band = smoothstep(0.32, 0.68, SCREEN_UV.y);
	vec3 tint = mix(vec3(1.05, 1.05, 1.08), vec3(0.60, 0.72, 0.95), band);
	COLOR = vec4(c.rgb * mix(vec3(1.0), tint, chrome_amount), a);
}