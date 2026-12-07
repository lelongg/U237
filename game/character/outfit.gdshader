shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_mask : hint_default_black, filter_linear;
uniform float detail_strength = 1.0;
uniform float rim_amount = 0.35;

vec2 unpack(vec4 tex) {
	return tex.xy * 2.0 - 1.0;
}

void fragment() {
	float mask = texture(detail_mask, UV).r * detail_strength;
	vec4 orm = texture(orm_texture, UV);
	ALBEDO = texture(albedo_texture, UV).rgb * mix(vec3(1.0), texture(detail_albedo, UV2).rgb, mask);
	ROUGHNESS = mix(orm.g, 1.0, mask * 0.3);
	METALLIC = orm.b;
	vec2 base_xy = unpack(texture(normal_texture, UV));
	vec2 weave_xy = unpack(texture(detail_normal, UV2)) * mask;
	NORMAL_MAP = normalize(vec3(base_xy + weave_xy, 1.0)) * 0.5 + 0.5;
	RIM = rim_amount * mask;
	RIM_TINT = 0.6;
}
