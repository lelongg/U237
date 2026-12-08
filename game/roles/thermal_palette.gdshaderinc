vec3 thermal_iron(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 c = mix(vec3(0.0, 0.0, 0.03), vec3(0.1, 0.03, 0.32), smoothstep(0.0, 0.18, t));
	c = mix(c, vec3(0.45, 0.04, 0.52), smoothstep(0.15, 0.38, t));
	c = mix(c, vec3(0.86, 0.18, 0.18), smoothstep(0.35, 0.55, t));
	c = mix(c, vec3(1.0, 0.55, 0.04), smoothstep(0.52, 0.72, t));
	c = mix(c, vec3(1.0, 0.86, 0.3), smoothstep(0.7, 0.88, t));
	return mix(c, vec3(1.0, 1.0, 0.92), smoothstep(0.86, 1.0, t));
}

float thermal_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 thermal_display(vec3 c) {
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		return c;
	}
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}
