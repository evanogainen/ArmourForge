shader_type spatial;
// Hair cards from MakeHuman's CC0 hair. The strand texture's alpha cuts out
// the strands (kept exactly as exported); its colour is turned into
// brightness only and multiplied by the chosen hair colour, so any colour
// keeps the strand detail of the original texture.
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

uniform vec4 hair_color : source_color = vec4(0.30, 0.18, 0.10, 1.0);
uniform sampler2D strand_tex : source_color, filter_linear_mipmap, hint_default_white;
// Average brightness of strand_tex, so the chosen colour is the average colour.
uniform float strand_mean = 0.35;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.35;
uniform float roughness : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec4 t = texture(strand_tex, UV);
	float lum = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	float detail = clamp(lum / max(strand_mean, 0.01), 0.0, 1.6);
	ALBEDO = clamp(hair_color.rgb * detail, 0.0, 1.0);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = roughness;
	SPECULAR = 0.35;
}
