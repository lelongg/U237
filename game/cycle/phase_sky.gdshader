shader_type sky;

uniform sampler2D from_sky : source_color, filter_linear, repeat_enable;
uniform sampler2D to_sky : source_color, filter_linear, repeat_enable;
uniform vec3 from_tint = vec3(1.0);
uniform vec3 to_tint = vec3(1.0);
uniform float weight : hint_range(0.0, 1.0) = 1.0;

void sky() {
	vec3 a = texture(from_sky, SKY_COORDS).rgb * from_tint;
	vec3 b = texture(to_sky, SKY_COORDS).rgb * to_tint;
	COLOR = mix(a, b, weight);
}
