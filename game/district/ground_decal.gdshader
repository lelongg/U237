shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, fog_disabled;

global uniform vec4 horizon_color;
uniform float reflection = 1.4;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_texture : hint_roughness_r, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 albedo = texture(albedo_texture, UV);
	ALBEDO = albedo.rgb;
	ALPHA = albedo.a;
	float roughness = texture(roughness_texture, UV).r;
	float water = 1.0 - smoothstep(0.05, 0.3, roughness);
	float fresnel = 0.15 + 0.85 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	SPECULAR = 0.5 * albedo.a;
	EMISSION = horizon_color.rgb * reflection * fresnel * water * albedo.a;
	ROUGHNESS = roughness;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
}
