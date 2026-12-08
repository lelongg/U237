shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.5, 0.52, 0.55, 1.0);
uniform float opacity = 0.2;
uniform float layer_opacity = 1.0;
uniform float density = 0.5;
uniform vec4 mask_rect = vec4(-40.0, -40.0, 80.0, 80.0);
uniform float near_fade = 1.5;
uniform float far_fade = 60.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		ndc.z = depth * 2.0 - 1.0;
	}
	vec4 scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float dist = length(VERTEX);
	float thickness = max(length(scene.xyz / scene.w) - dist, 0.0);
	float fade = smoothstep(near_fade * 0.4, near_fade, dist) * (1.0 - smoothstep(far_fade * 0.7, far_fade, dist));
	float streets = texture(mask, (world.xz - mask_rect.xy) / mask_rect.zw).r;
	float slow = texture(noise, world.xz * 0.035 + vec2(TIME * 0.006, 0.0)).r;
	float fast = texture(noise, world.xz * 0.09 - vec2(TIME * 0.011, -TIME * 0.004)).r;
	float drift = smoothstep(0.1, 0.7, slow * fast * 2.2);
	ALBEDO = tint.rgb;
	ALPHA = clamp(opacity * layer_opacity * (1.0 - exp(-thickness * density)) * streets * fade * (0.3 + drift), 0.0, 1.0);
}
