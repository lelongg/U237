shader_type canvas_item;
render_mode blend_mul, unshaded;

uniform float vignette = 0.22;
uniform float vignette_softness = 0.55;
uniform float grain = 0.035;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 centered = UV - 0.5;
	centered.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x * 0.75;
	float edge = smoothstep(0.75 - vignette_softness, 0.75, length(centered) * 1.2);
	float noise = hash(floor(FRAGCOORD.xy) + fract(TIME * 7.0) * 113.0);
	COLOR = vec4(vec3((1.0 - vignette * edge) * (1.0 - grain * noise)), 1.0);
}
