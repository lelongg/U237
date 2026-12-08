shader_type spatial;
render_mode unshaded;

global uniform float daylight;
global uniform float interior_flicker;
global uniform float hearth_lit;

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D lightmap : hint_default_black, filter_linear, repeat_disable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 sky_tint : source_color = vec3(0.62, 0.7, 0.85);
uniform float sky_gain = 1.1;
uniform float fire_gain = 1.6;
uniform float floor_light = 0.04;

void fragment() {
	vec3 albedo = (texture(albedo_texture, UV) * albedo_color).rgb;
	vec4 baked = texture(lightmap, UV2);
	vec3 light = baked.rgb * fire_gain * interior_flicker * hearth_lit;
	light += sky_tint * baked.a * daylight * sky_gain;
	light += vec3(floor_light);
	ALBEDO = albedo * light;
}
