shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, shadows_disabled, fog_disabled;

#include "res://roles/thermal_palette.gdshaderinc"

uniform float exposure = 1.0;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float gain = 6.0;
uniform float ambient = 0.14;
uniform float range = 0.7;
uniform float fire = 0.55;
uniform vec3 cold_low : source_color = vec3(0.015, 0.02, 0.045);
uniform vec3 cold_high : source_color = vec3(0.36, 0.42, 0.52);
uniform float haze = 45.0;
uniform float grain = 0.03;
uniform float vignette = 0.5;
uniform float blur = 1.5;
uniform float forward_gain = 2.5;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

float luma(vec2 uv) {
	return dot(texture(screen, uv).rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 px = blur / VIEWPORT_SIZE;
	float l = luma(SCREEN_UV) * 0.4;
	l += (luma(SCREEN_UV + vec2(px.x, px.y)) + luma(SCREEN_UV - vec2(px.x, px.y))) * 0.15;
	l += (luma(SCREEN_UV + vec2(px.x, -px.y)) + luma(SCREEN_UV - vec2(px.x, -px.y))) * 0.15;
	float hot = smoothstep(0.5, 0.95, l);
	if (CURRENT_RENDERER != RENDERER_COMPATIBILITY) {
		l = pow(max(l, 0.0), 1.0 / 2.2) * forward_gain;
	}
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		ndc.z = depth * 2.0 - 1.0;
	}
	vec4 scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float dist = length(scene.xyz / scene.w);
	float t = ambient + range * (1.0 - exp(-l * gain));
	t = mix(t, ambient * 1.5, smoothstep(0.0, haze, dist));
	t += (thermal_hash(FRAGCOORD.xy + fract(TIME) * 37.0) - 0.5) * grain;
	vec2 d = SCREEN_UV - vec2(0.5);
	t *= 1.0 - smoothstep(0.3, 0.8, length(d)) * vignette;
	vec3 cold = mix(cold_low, cold_high, clamp(t, 0.0, 1.0));
	ALBEDO = thermal_display(mix(cold, thermal_iron(0.4 + 0.5 * hot), hot * fire)) * exposure;
}
