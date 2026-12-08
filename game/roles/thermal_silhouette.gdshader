shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_back, blend_mix, shadows_disabled;

uniform vec4 heat : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float rim = 0.6;

void fragment() {
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = heat.rgb * (0.85 + rim * edge);
	ALPHA = heat.a * (0.7 + 0.3 * edge);
}
