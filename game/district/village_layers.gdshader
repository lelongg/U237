shader_type spatial;
render_mode cull_disabled;

#include "res://district/village_layers.gdshaderinc"

global uniform float wetness;

uniform sampler2DArray albedo_layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray detail_fine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray detail_coarse : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 weather[LAYER_COUNT];
uniform float wet_roughness[LAYER_COUNT];
uniform vec3 grime_tint : source_color = vec3(0.32, 0.27, 0.22);

varying flat int layer;
varying vec3 world_position;
varying vec3 world_normal;

float _noise(vec2 uv) {
	return texture(detail_coarse, vec3(uv, NOISE_LAYER)).a;
}

void vertex() {
	layer = int(round(UV2.x));
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float fine = layer < FINE_LAYERS ? 1.0 : 0.0;
	vec4 detail = mix(
		texture(detail_coarse, vec3(UV, float(layer - FINE_LAYERS))),
		texture(detail_fine, vec3(UV, float(layer))),
		fine
	);
	vec3 albedo = texture(albedo_layers, vec3(UV, float(layer))).rgb * COLOR.rgb;
	float roughness = detail.r;
	vec4 w = weather[layer];
	if (w.x + w.z + w.w > 0.0) {
		vec3 n = abs(world_normal);
		float upward = smoothstep(0.55, 0.85, world_normal.y);
		vec2 plane = n.y > 0.7 ? world_position.xz : (n.x > n.z ? world_position.zy : world_position.xy);
		float blotch = _noise(plane * 0.11);
		float grain = _noise(plane * 0.9 + 0.37);
		float above_floor = world_position.y < -0.5 ? world_position.y + 3.0 : world_position.y;
		float contact = 1.0 - smoothstep(0.0, 0.55, above_floor);
		float rise = 1.0 - smoothstep(0.0, w.y, above_floor);
		float base = (contact * 0.7 + rise * 0.3 * (0.4 + blotch)) * (1.0 - upward);
		float dirt = clamp(base * (0.75 + 0.5 * grain), 0.0, 1.0) * w.x;
		float streak = smoothstep(0.45, 0.8, _noise(vec2(plane.x * 1.7, plane.y * 0.06))) * w.z * (1.0 - upward);
		albedo = mix(albedo, albedo * grime_tint * 1.2, dirt);
		albedo *= 1.0 - streak;
		roughness = mix(roughness, 1.0, dirt * 0.5);
		float wet = clamp(wetness * w.w * mix(0.6, 1.0, upward) * (0.6 + 0.8 * blotch), 0.0, 1.0);
		albedo *= mix(1.0, 0.55, wet);
		roughness = mix(roughness, wet_roughness[layer], wet);
		NORMAL_MAP_DEPTH = mix(1.0, 0.6, wet);
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = detail.b;
	NORMAL_MAP = vec3(detail.a, detail.g, 0.0);
}
