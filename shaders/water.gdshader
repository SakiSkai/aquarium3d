// Physically-based aquarium water surface (fragment-only; no vertex()).
// Schlick fresnel with real water IOR, Beer-Lambert path-length absorption,
// GGX sun specular, layered ripple normals.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform float wave_speed = 1.0;
uniform float wave_amp = 1.0;
uniform vec3 deep_color = vec3(0.02, 0.10, 0.13);
uniform vec3 sky_tint = vec3(0.55, 0.70, 0.80);
uniform float alpha_base = 0.22;
uniform vec2 plane_size = vec2(1.176, 0.476);
uniform float water_ior = 1.333;
uniform float mean_depth = 0.52;          // optical depth of the tank water column
uniform vec3 absorption_sigma = vec3(0.55, 0.16, 0.10); // per-meter extinction (R,G,B): red dies first
uniform float spec_strength = 1.0;
uniform float rough_spec = 0.08;

// LED rig coupling, pushed every frame by scripts/aquarium_lights.gd:
// lamp_color/energy drive the surface reflection tint and the Snell-refracted
// lamp path; lamp_pos is the world-space centroid of the rig's channels.
uniform vec3 lamp_color = vec3(1.0);
uniform float lamp_energy = 0.0;
uniform vec3 lamp_pos = vec3(0.0);

varying vec3 wpos;
void vertex() {
	wpos = (inverse(MODELVIEW_MATRIX) * vec4(VERTEX, 1.0)).xyz;
}

// Leakage/staining brush overlay (preview-only in Blender, applied here).
// leak_fac blends the stain mask into the surface colour; 0 disables.
uniform sampler2D leak_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float leak_fac = 0.0;

// Analytic wake ripples injected by duck drift/quack and bubble pops.
// Packed from scripts/wake.gd as (x, z, t0, amp) per ripple; keep constants
// in sync with wake.gd. wake_t is the shared GDScript timebase (main.gd _t).
uniform float ripples[96];
uniform float wake_t = 0.0;

float wake_height(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < 24; i++) {
		float amp = ripples[i * 4 + 3];
		float age = wake_t - ripples[i * 4 + 2];
		if (amp <= 0.0 || age <= 0.0 || age > 2.4) continue;
		vec2 c = vec2(ripples[i * 4], ripples[i * 4 + 1]);
		float d = distance(p, c);
		float front = age * 0.25;
		float ring = exp(-abs(d - front) * 40.0);
		h += amp * ring * sin(d * 48.0 - age * 12.0) * exp(-age * 1.6) * exp(-d * 6.0);
	}
	return h;
}
float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += sin(p.x * 21.0 + t * 1.9) * 0.35;
	h += sin(p.y * 33.0 - t * 2.4) * 0.25;
	h += sin((p.x + p.y) * 13.0 + t * 1.2) * 0.45;
	h += sin((p.x - p.y * 1.7) * 41.0 - t * 3.1) * 0.12;
	// fine capillary ripple detail
	h += sin(p.x * 137.0 + p.y * 61.0 + t * 4.2) * 0.05;
	h += sin(p.x * 83.0 - p.y * 149.0 - t * 3.7) * 0.04;
	return (h + wake_height(p)) * 0.0035 * wave_amp;
}

vec2 wave_gradient(vec2 p, float t) {
	float e = 0.003;
	float hx = wave_height(p + vec2(e, 0.0), t) - wave_height(p - vec2(e, 0.0), t);
	float hy = wave_height(p + vec2(0.0, e), t) - wave_height(p - vec2(0.0, e), t);
	return vec2(hx, hy) / (2.0 * e);
}

// GGX specular for the sun/key light.
float ggx(vec3 n, vec3 v, vec3 l, float rough) {
	vec3 h = normalize(v + l);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float a = max(rough * rough, 0.001);
	a = a * a;
	float dnh = nh * nh * (a - 1.0) + 1.0;
	float D = a / (PI * dnh * dnh);
	return D;
}

void fragment() {
	float t = wake_t * wave_speed; // shared clock with duck.gd (main._t), not engine TIME
	vec2 p = (UV - 0.5) * plane_size;
	vec2 g = wave_gradient(p, t);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 v = normalize(VIEW);

	// Schlick fresnel with real water IOR -> F0.
	float f0 = pow((water_ior - 1.0) / (water_ior + 1.0), 2.0);
	float cos_t = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = f0 + (1.0 - f0) * pow(1.0 - cos_t, 5.0);

	// Beer-Lambert: grazing view = longer path through the water column.
	float path = mean_depth / max(cos_t, 0.15);
	vec3 transmit = exp(-absorption_sigma * path);

	// Surface reflection tint follows the rig: fresnel-weighted lamp glint +
	// sky tint pulled toward the lamp spectrum as the rig brightens.
	vec3 refl = mix(sky_tint, lamp_color * (0.35 + 0.65 * lamp_energy), clamp(lamp_energy, 0.0, 1.0) * 0.45);
	vec3 col = mix(deep_color * transmit * 2.2, refl, fresnel);

	// --- LED rig coupling: Snell's law at the air -> water interface.
	// The incident lamp ray (-l_dir) refracts toward vertical with
	// eta = n1/n2 = 1.0/water_ior; the refracted direction sets the
	// per-channel path length through the water column, and Beer-Lambert
	// extinction uses the lamp's own spectrum (red dies first), so the lamp
	// glow transmitted through the surface is spectrally correct.
	vec3 to_lamp = lamp_pos - wpos;
	float lamp_dist = max(length(to_lamp), 0.05);
	vec3 l_dir = to_lamp / lamp_dist;                                  // surface -> lamp
	vec3 refr = refract(-l_dir, n, 1.0 / water_ior);                 // lamp ray entering water (ripple-consistent normal)
	float lamp_path = mean_depth / max(abs(refr.y), 0.25);
	vec3 lamp_under = exp(-absorption_sigma * lamp_path) * lamp_color * lamp_energy;
	col += lamp_under * 0.35;

	// GGX glint of the rig channels on the surface (sun glint kept too).
	vec3 light_dir = normalize(vec3(0.4, 0.8, 0.3));
	float spec = ggx(n, v, light_dir, rough_spec) * 0.01;
	col += vec3(1.0, 0.98, 0.9) * spec * spec_strength;
	float lspec = ggx(n, v, l_dir, rough_spec) * 0.01;
	col += lamp_color * lspec * spec_strength * clamp(lamp_energy * 2.0, 0.0, 1.0);

	vec3 col2 = col;
	if (leak_fac > 0.001) {
		vec3 stain = texture(leak_tex, UV).rgb;
		col2 *= mix(vec3(1.0), stain, leak_fac);
	}
	ALBEDO = col2;
	ALPHA = clamp(alpha_base + fresnel * 0.6 + spec * 0.3, 0.0, 1.0);
}