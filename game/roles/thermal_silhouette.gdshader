shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled, fog_disabled;

#include "res://roles/thermal_palette.gdshaderinc"

uniform float exposure = 1.0;

uniform float temperature : hint_range(0.0, 1.0) = 0.7;
uniform float body_height = 1.75;
uniform float wall_dim = 0.8;
uniform float self_depth = 0.45;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying float height;

void vertex() {
	height = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y) / body_height;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		ndc.z = depth * 2.0 - 1.0;
	}
	vec4 scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float hidden = length(VERTEX) - length(scene.xyz / scene.w);
	if (hidden > 0.08 && hidden < self_depth) {
		discard;
	}
	bool behind = hidden >= self_depth;
	float body = mix(0.78, 1.0, smoothstep(0.05, 0.6, height)) + 0.1 * smoothstep(0.78, 0.9, height);
	float t = temperature * body * (0.72 + 0.28 * sqrt(facing));
	t += (thermal_hash(FRAGCOORD.xy + fract(TIME) * 61.0) - 0.5) * 0.035;
	if (behind) {
		t *= wall_dim;
	}
	ALBEDO = thermal_display(thermal_iron(t)) * exposure;
	ALPHA = behind ? 0.8 : 1.0;
}
