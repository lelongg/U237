shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float strength = 9.0;
uniform float ceiling = 0.7;
uniform vec3 tint : source_color = vec3(0.55, 0.85, 1.0);
uniform float vignette = 0.55;

void fragment() {
	vec3 src = texture(screen, SCREEN_UV).rgb;
	float luma = dot(src, vec3(0.299, 0.587, 0.114));
	float lit = ceiling * (1.0 - exp(-luma * strength));
	vec3 seen = mix(vec3(lit), src, 0.2) * tint;
	vec2 d = SCREEN_UV - vec2(0.5);
	float edge = 1.0 - smoothstep(0.35, 0.75, length(d)) * vignette;
	COLOR = vec4(seen * edge, 1.0);
}
