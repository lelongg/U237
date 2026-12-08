shader_type spatial;
render_mode unshaded;

global uniform float hearth_lit;
global uniform float interior_flicker;

uniform vec3 ember_color : source_color = vec3(0.9, 0.3, 0.06);
uniform vec3 ash_color : source_color = vec3(0.06, 0.055, 0.05);
uniform float glow = 2.0;

void fragment() {
	ALBEDO = mix(ash_color, ember_color * glow * interior_flicker, hearth_lit);
}
