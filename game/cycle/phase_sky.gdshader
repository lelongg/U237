shader_type sky;

uniform sampler2D from_sky : source_color, filter_linear, repeat_enable;
uniform sampler2D to_sky : source_color, filter_linear, repeat_enable;
uniform vec3 from_tint = vec3(1.0);
uniform vec3 to_tint = vec3(1.0);
uniform float weight : hint_range(0.0, 1.0) = 1.0;
uniform vec3 horizon_color : source_color = vec3(0.5);
uniform float horizon_height = 0.2;
uniform float horizon_strength : hint_range(0.0, 1.0) = 0.9;

void sky() {
	vec3 a = texture(from_sky, SKY_COORDS).rgb * from_tint;
	vec3 b = texture(to_sky, SKY_COORDS).rgb * to_tint;
	float haze = (1.0 - smoothstep(-0.02, horizon_height, EYEDIR.y)) * horizon_strength;
	COLOR = mix(mix(a, b, weight), horizon_color, haze);
}
