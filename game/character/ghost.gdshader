shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_back, unshaded;

uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float opacity = 0.35;
uniform float rim_power = 2.5;

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb * albedo.rgb;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = mix(base, tint.rgb, 0.4) + tint.rgb * rim * 0.6;
	ALPHA = clamp(opacity + rim * 0.5, 0.0, 1.0);
}
