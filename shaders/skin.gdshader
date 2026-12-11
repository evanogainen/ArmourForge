shader_type spatial;
// Skin with layered makeup. Each makeup layer is a greyscale UV mask painted
// on the base mesh's UV layout (lips, eyeshadow, blush, eyeliner) tinted with
// a colour and blended by intensity. Subsurface scattering gives the soft
// look of real skin.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 skin_tone : source_color = vec4(0.85, 0.66, 0.55, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool use_normal_tex = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.55;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.35;

uniform sampler2D lips_mask : hint_default_black, filter_linear_mipmap;
uniform vec4 lips_color : source_color = vec4(0.7, 0.2, 0.25, 1.0);
uniform float lips_amount : hint_range(0.0, 1.0) = 0.0;
uniform float lips_gloss : hint_range(0.0, 1.0) = 0.3;

uniform sampler2D eyeshadow_mask : hint_default_black, filter_linear_mipmap;
uniform vec4 eyeshadow_color : source_color = vec4(0.4, 0.3, 0.5, 1.0);
uniform float eyeshadow_amount : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D eyeliner_mask : hint_default_black, filter_linear_mipmap;
uniform vec4 eyeliner_color : source_color = vec4(0.05, 0.04, 0.04, 1.0);
uniform float eyeliner_amount : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D blush_mask : hint_default_black, filter_linear_mipmap;
uniform vec4 blush_color : source_color = vec4(0.85, 0.45, 0.45, 1.0);
uniform float blush_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * skin_tone.rgb;
	float rough = roughness;

	float b = texture(blush_mask, UV).r * blush_amount;
	col = mix(col, col * blush_color.rgb * 1.4, b * 0.8);

	float e = texture(eyeshadow_mask, UV).r * eyeshadow_amount;
	col = mix(col, eyeshadow_color.rgb, e);

	float l = texture(eyeliner_mask, UV).r * eyeliner_amount;
	col = mix(col, eyeliner_color.rgb, l);

	float lp = texture(lips_mask, UV).r * lips_amount;
	col = mix(col, lips_color.rgb, lp);
	rough = mix(rough, 1.0 - lips_gloss, lp);

	ALBEDO = col;
	ROUGHNESS = rough;
	if (use_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	SSS_STRENGTH = sss_strength;
}
