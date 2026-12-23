// The logo's concrete on the intro screen (intro.gd): off-white, blotchy, with dark speckles all through it.
shader_type spatial;

varying vec3 at;

float chance(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(chance(i), chance(i + vec3(1, 0, 0)), f.x), mix(chance(i + vec3(0, 1, 0)), chance(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(chance(i + vec3(0, 0, 1)), chance(i + vec3(1, 0, 1)), f.x), mix(chance(i + vec3(0, 1, 1)), chance(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	at = VERTEX + NODE_POSITION_WORLD * 3.1; // (so no two letters are speckled alike)
}

void fragment() {
	float specks = smoothstep(0.755, 0.83, noise(at * 55.0 + 100.0) * 0.7 + noise(at * 120.0 + 40.0) * 0.3);
	float blotches = noise(at * 5.0 + 7.0) * 0.6 + noise(at * 14.0 + 3.0) * 0.4;
	ALBEDO = mix(vec3(0.72, 0.70, 0.66) * (0.8 + 0.3 * blotches), vec3(0.09), specks * 0.8);
	ROUGHNESS = 0.6 + 0.3 * blotches;
}
