// The dark city round the course (see night.gd): concrete megablocks with panel seams, and here and there a lit channel
// with pulses of light running along it. Per block: INSTANCE_CUSTOM.x, a random number of its own.
shader_type spatial;

const float PANEL = 3.0;           // world units

varying vec3 at;                   // world space
varying vec3 facing;
varying flat float id;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	id = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 a = abs(facing);
	bool top = a.y > 0.5;
	vec2 uv = (top ? at.xz : (a.x > 0.5 ? at.zy : at.xy)) / PANEL;
	vec2 off = abs(fract(uv) - 0.5);
	float seam = smoothstep(0.485, 0.495, max(off.x, off.y));
	float shade = hash(floor(uv) + id * 17.0);
	ALBEDO = vec3(0.03, 0.032, 0.037) * (0.75 + 0.5 * shade) * (1.0 - 0.7 * seam);
	ROUGHNESS = 0.55 + 0.3 * shade;
	// The lit channels, on the sides only: a thin line along the middle of a row of panels.
	float row = floor(uv.y);
	float lit = hash(vec2(row, id * 91.0));
	float channel = top ? 0.0 : step(0.86, lit) * smoothstep(0.045, 0.02, abs(fract(uv.y) - 0.5));
	float way = lit > 0.93 ? 1.0 : -1.0;
	float pulse = pow(fract(uv.x * 0.18 + way * TIME * 1.3 + id * 7.0), 7.0);
	vec3 hue = id > 0.72 ? vec3(0.15, 0.6, 1.0) : vec3(1.0, 0.46, 0.1);
	EMISSION = hue * channel * (1.3 + 5.0 * pulse);
}
