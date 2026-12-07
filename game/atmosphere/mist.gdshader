shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.5, 0.52, 0.55, 1.0);
uniform float opacity = 0.2;
uniform float near_fade = 1.5;
uniform float far_fade = 55.0;
uniform float soft_distance = 0.35;

varying float fade;
varying vec2 seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 camera = INV_VIEW_MATRIX[3].xyz;
	vec3 to_camera = camera - origin;
	vec3 flat_to_camera = normalize(vec3(to_camera.x, 0.0, to_camera.z) + vec3(0.0001, 0.0, 0.0));
	vec3 side = vec3(flat_to_camera.z, 0.0, -flat_to_camera.x);
	vec3 world = origin + side * VERTEX.x * length(MODEL_MATRIX[0].xyz)
			+ vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	float dist = length(to_camera);
	fade = smoothstep(near_fade * 0.4, near_fade, dist) * (1.0 - smoothstep(far_fade * 0.7, far_fade, dist));
	seed = origin.xz * 0.137;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(flat_to_camera, 0.0)).xyz);
}

void fragment() {
	float slow = texture(noise, UV * vec2(0.7, 0.4) + seed + vec2(TIME * 0.012, 0.0)).r;
	float fast = texture(noise, UV * vec2(1.3, 0.8) - seed + vec2(-TIME * 0.02, TIME * 0.006)).r;
	float edges = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	float vertical = smoothstep(0.0, 0.75, UV.y) * smoothstep(1.0, 0.9, UV.y);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		ndc.z = depth * 2.0 - 1.0;
	}
	vec4 scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float soft = clamp((VERTEX.z - scene.z / scene.w) / soft_distance, 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = clamp(opacity * fade * edges * vertical * slow * fast * soft * 2.6, 0.0, 1.0);
}
