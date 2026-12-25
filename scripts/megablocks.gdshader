// The dark city round the course (see night.gd): concrete megablocks with panel seams, and here and there a lit channel
// with pulses of light running along it. They breathe: slow swells go through the city, and each block rises and sinks as
// they pass, the edges of its top glowing as it comes up.
// Per block: INSTANCE_CUSTOM.x, a random number of its own; .z, how far it goes up and down; .y, how much of that is
// above where it was put, 0..1.
shader_type spatial;

const float PANEL = 3.0;           // world units
const float EDGE = 0.16;           // how wide the light along its top edges is

uniform float snow = 0.0;          // 0..1: how much lies on the roofs
uniform vec2 gap = vec2(0.0);      // a stretch of the world's z (from its far end to its near one) with no blocks ...
uniform float sunk = 0.0;          // ... once this gets to 1: until then they're on their way down

varying vec3 at;                   // world space, as it is standing still
varying vec3 facing;
varying vec2 across;               // where on the block, from its middle, world units ...
varying flat vec2 half_size;       // ... and how far its sides are from there
varying flat float id;
varying flat float up;             // how far up it is, 0..1

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Soft lumps, 0..1.
float drifts(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - cell);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// How far up a block standing at `p` is, 0..1: a long swell (8 seconds), a longer one crossing it, and each block a little
// out of step with the next.
float swell(vec2 p, float own) {
	float a = sin(TIME * 0.785 + dot(p, vec2(0.052, 0.034)) + own * 1.4);
	float b = sin(TIME * 0.47 + dot(p, vec2(-0.03, 0.06)) + own * 4.0);
	return 0.5 + 0.5 * (a * 0.72 + b * 0.28);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	id = INSTANCE_CUSTOM.x;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	across = VERTEX.xz * size.xz;
	half_size = size.xz * 0.5;
	up = swell(MODEL_MATRIX[3].xz, id);
	VERTEX.y += (up - 1.0 + INSTANCE_CUSTOM.y) * INSTANCE_CUSTOM.z / size.y;
	if (MODEL_MATRIX[3].z > gap.x && MODEL_MATRIX[3].z < gap.y) {
		VERTEX = sunk < 1.0 ? VERTEX - vec3(0.0, sunk * 70.0 / size.y, 0.0) : vec3(0.0);
	}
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
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)); // each layer of it at another angle, so no grid shows
	vec2 lie = turn * at.xz;
	float depth = drifts(lie * 0.22) * 0.5 + drifts(turn * lie * 0.6) * 0.3 + drifts(turn * turn * lie * 1.5) * 0.2;
	float lies = top ? snow * smoothstep(0.12, 0.5, depth) : 0.0;
	ALBEDO = mix(ALBEDO, vec3(0.115, 0.15, 0.225) * (0.7 + 0.6 * depth), lies);
	ROUGHNESS = mix(ROUGHNESS, 0.95, lies);
	// The lit channels, on the sides only: a thin line along the middle of a row of panels.
	float row = floor(uv.y);
	float lit = hash(vec2(row, id * 91.0));
	float channel = top ? 0.0 : step(0.86, lit) * smoothstep(0.045, 0.02, abs(fract(uv.y) - 0.5));
	float way = lit > 0.93 ? 1.0 : -1.0;
	float pulse = pow(fract(uv.x * 0.18 + way * TIME * 1.3 + id * 7.0), 7.0);
	vec3 hue = id > 0.72 ? vec3(0.15, 0.6, 1.0) : vec3(1.0, 0.46, 0.1);
	// The edges of its top glow as it comes up, and go dark on the way down.
	vec2 in_from = half_size - abs(across);
	float edge = top ? smoothstep(EDGE, EDGE * 0.4, min(in_from.x, in_from.y)) : 0.0;
	float warmth = smoothstep(0.45, 1.0, up);
	EMISSION = hue * (channel * (1.3 + 5.0 * pulse) + edge * warmth * 1.1);
}
