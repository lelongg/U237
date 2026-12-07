shader_type spatial;

uniform vec4 water_color : source_color = vec4(0.05, 0.075, 0.07, 1.0);
uniform sampler2D ripples_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripples_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float ripple_scale = 0.07;
uniform vec2 flow = vec2(0.0, 0.02);
uniform float ripple_strength = 0.5;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_position.xz * ripple_scale;
	vec3 a = texture(ripples_a, uv + TIME * flow).rgb;
	vec3 b = texture(ripples_b, uv * 1.9 - TIME * flow * 0.7).rgb;
	NORMAL_MAP = normalize(a + b - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = ripple_strength;
	ALBEDO = water_color.rgb;
	ROUGHNESS = 0.12;
	SPECULAR = 0.45;
}
