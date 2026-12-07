shader_type spatial;
render_mode cull_disabled;

global uniform float wetness;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float normal_scale = 1.0;
uniform float vertex_color_gain = 1.0;
uniform float grime = 0.35;
uniform float grime_height = 1.4;
uniform vec3 grime_tint : source_color = vec3(0.32, 0.27, 0.22);
uniform float streaks = 0.15;
uniform float porosity = 0.5;
uniform float wet_roughness = 0.22;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 albedo = texture(albedo_texture, UV) * albedo_color;
	if (vertex_color_gain > 0.0) {
		albedo.rgb *= min(COLOR.rgb * vertex_color_gain, vec3(1.0));
	}
	float roughness = texture(orm_texture, UV).g;
	vec3 n = abs(world_normal);
	float upward = smoothstep(0.55, 0.85, world_normal.y);
	vec2 plane = n.y > 0.7 ? world_position.xz : (n.x > n.z ? world_position.zy : world_position.xy);
	float blotch = texture(noise, plane * 0.11).r;
	float detail = texture(noise, plane * 0.9 + 0.37).r;
	float above_floor = world_position.y < -0.5 ? world_position.y + 3.0 : world_position.y;
	float contact = 1.0 - smoothstep(0.0, 0.55, above_floor);
	float rise = 1.0 - smoothstep(0.0, grime_height, above_floor);
	float base = (contact * 0.7 + rise * 0.3 * (0.4 + blotch)) * (1.0 - upward);
	float dirt = clamp(base * (0.75 + 0.5 * detail), 0.0, 1.0) * grime;
	float streak = smoothstep(0.45, 0.8, texture(noise, vec2(plane.x * 1.7, plane.y * 0.06)).r) * streaks * (1.0 - upward);
	albedo.rgb = mix(albedo.rgb, albedo.rgb * grime_tint * 1.2, dirt);
	albedo.rgb *= 1.0 - streak;
	roughness = mix(roughness, 1.0, dirt * 0.5);
	float wet = clamp(wetness * porosity * mix(0.6, 1.0, upward) * (0.6 + 0.8 * blotch), 0.0, 1.0);
	albedo.rgb *= mix(1.0, 0.55, wet);
	roughness = mix(roughness, wet_roughness, wet);
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale * mix(1.0, 0.6, wet);
}
