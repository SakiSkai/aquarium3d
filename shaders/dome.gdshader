shader_type spatial;
// HDRI dome: fragment-only equirect lookup using the sphere's native UVs.
// NOTE: intentionally no vertex() — in this engine build, writing POSITION or
// a varying inside vertex() silently kills the whole draw call.
render_mode unshaded, cull_disabled;
uniform sampler2D env_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform float exposure = 1.0;
void fragment() {
	vec3 col = texture(env_tex, UV).rgb * exposure;
	ALBEDO = col;
	EMISSION = col;
}