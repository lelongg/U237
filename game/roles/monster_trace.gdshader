shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec4 cell = vec4(0.0, 0.5, 0.25, 0.25);
uniform vec3 blood : source_color = vec3(0.32, 0.02, 0.015);
uniform vec3 ember : source_color = vec3(0.85, 0.12, 0.04);
uniform float glow = 1.0;
uniform float fade = 1.0;

void fragment() {
	vec4 tex = texture(atlas, cell.xy + UV * cell.zw);
	float rim = 1.0 - smoothstep(0.35, 0.95, tex.a);
	float mud = smoothstep(0.1, 0.45, dot(tex.rgb, vec3(0.333)));
	ALBEDO = blood * mix(1.4, 0.8, mud);
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
	EMISSION = ember * glow * (0.18 + 0.5 * rim);
	ALPHA = smoothstep(0.15, 0.6, tex.a) * fade;
}
