shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_front, blend_add, shadows_disabled, fog_disabled;

#include "res://roles/thermal_palette.gdshaderinc"

uniform float exposure = 1.0;

uniform float temperature : hint_range(0.0, 1.0) = 0.7;
uniform float spread = 0.07;
uniform float strength = 0.45;

void vertex() {
	VERTEX += NORMAL * spread;
}

void fragment() {
	float inner = smoothstep(0.0, 0.6, abs(dot(NORMAL, VIEW)));
	ALBEDO = thermal_display(thermal_iron(temperature * 0.85) * strength * inner) * exposure;
}
