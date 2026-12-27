shader_type canvas_item;
render_mode unshaded;

// VHS treatment for the frozen pause frame: scanlines, baked tape grain
// (pause_overlay.gd bakes a tileable noise texture at startup), horizontal
// tracking tears and a head-switching static band at the bottom.
// No DOF / blur / vignette / chromatic aberration (hard project rule).
uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.30;
uniform float grain_amount : hint_range(0.0, 1.0) = 0.10;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.06;
uniform sampler2D tape_noise : source_color, repeat_enable;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 px = UV * screen_size;
	float tq = floor(TIME * 10.0); // quantized clock: grain hops ~10 Hz like tape noise
	vec2 uv = UV;

	// Horizontal tears: random 3px bands slip sideways (tracking errors)
	float row = floor(px.y / 3.0);
	float rr = hash12(vec2(row, tq));
	float tear = 0.0;
	if (rr > 0.985) {
		tear = (hash12(vec2(row, tq + 7.0)) - 0.5) * 0.05;
	}
	// A wide tracking band slowly climbs the frame
	float band = fract(1.0 - TIME * 0.06);
	float bd = abs(UV.y - band);
	tear += (1.0 - smoothstep(0.0, 0.035, bd)) * (hash12(vec2(row, tq + 3.0)) - 0.5) * 0.08;
	uv.x = clamp(uv.x + tear, 0.0, 1.0);

	vec3 col = texture(TEXTURE, uv).rgb;

	// Tape grain from the baked noise texture, scrolled in quantized hops
	vec2 np = px / 220.0 + vec2(tq * 0.317, tq * 0.113);
	float grain = texture(tape_noise, np).r;
	col += (grain - 0.5) * grain_amount * 2.0;

	// Head-switching static band at the very bottom of the frame (colorful)
	float hs = smoothstep(0.982, 0.988, UV.y);
	col = mix(col, texture(tape_noise, np * 1.7 + vec2(0.0, tq * 0.013)).rgb * 0.9, hs);

	// Scanlines (2px period)
	float scan = 0.5 + 0.5 * cos(px.y * 3.14159265);
	col *= 1.0 - scanline_strength * scan;

	// Mild VHS grade: slight desaturation + cool shadow lift
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), 0.15);
	col += vec3(-0.008, 0.012, 0.018) * (1.0 - lum);

	// Whole-frame brightness flicker
	col *= 1.0 + flicker_amount * (hash12(vec2(tq, 5.0)) - 0.5) * 2.0;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}