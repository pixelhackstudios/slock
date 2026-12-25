// How the track of a chase (chase.gd) comes together and falls apart. Everything on it knows how far along the track it is:
// it swirls up out of the city into its place as `built` gets there, and is thrown up and drops away once `eaten` has
// passed it. Blocks (a MultiMesh's) keep that in INSTANCE_CUSTOM.x, tricks in UV2.x (UV2.y: which bit of it it is). A mini
// maze comes together sooner than that, so there's time to look at it: INSTANCE_CUSTOM.z is how much.
// Include it in a shader with world_vertex_coords, and call fly() from vertex().

uniform float built = 1e6;         // how far along the track it's coming together ...
uniform float eaten = -1e6;        // ... how much of it is gone ...
uniform float me = -1e6;           // ... and how far along Slock is
instance uniform float from = 0.0; // how far along this lot starts

const float ARRIVE = 9.0;          // a block's on its way in over this much of the track ...
const float RAGGED = 4.0;          // ... give or take

float hash(float n) {
	return fract(sin(n * 12.9898 + 4.137) * 43758.5453);
}

mat3 turn(vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(t * axis.x + vec3(c, axis.z * s, -axis.y * s), t * axis.y + vec3(-axis.z * s, c, axis.x * s),
		t * axis.z + vec3(axis.y * s, -axis.x * s, c));
}

// Moves `p` (and turns `n` and `t`) of something at `at`, `s` along the track, whose own number is `id`. Returns how
// hot it is: 1 as it lands, fading as the track goes on past it.
float fly(inout vec3 p, inout vec3 n, inout vec3 t, vec3 at, float s, float id, float early) {
	vec3 r = vec3(hash(id), hash(id + 7.7), hash(id + 19.3));
	vec3 axis = normalize(r - 0.5 + vec3(0.001, 0.0, 0.0));
	float due = built - s + early - r.x * RAGGED;
	float gone = eaten - s - r.y * 2.0;
	float a = clamp(due / ARRIVE, 0.0, 1.0);
	float left = pow(1.0 - a, 2.4);
	float size = smoothstep(0.0, 0.3, a);
	vec3 off = vec3(0.0);
	float spin = 0.0;
	if (left > 0.0) {
		float swirl = r.z * 6.283 + left * 3.5;
		off = vec3(cos(swirl), 0.0, sin(swirl)) * (5.0 + 9.0 * r.y) * left + vec3(0.0, -24.0 * left * left - 5.0 * left, 0.0);
		spin = left * (5.0 + 6.0 * r.x);
	}
	if (gone > 0.0) {
		vec2 out_ = vec2(cos(r.z * 6.283), sin(r.z * 6.283)) * (0.25 + 0.5 * r.x);
		off += vec3(out_.x * gone, (0.9 + 1.3 * r.y) * gone - 0.13 * gone * gone, out_.y * gone);
		spin += gone * (0.25 + 0.4 * r.z);
		size *= 1.0 - smoothstep(16.0, 26.0, gone);
	}
	mat3 m = turn(axis, spin);
	p = at + m * (p - at) * size + off;
	n = m * n;
	t = m * t;
	return exp(-max(0.0, due - ARRIVE) * 0.55) * step(ARRIVE * 0.75, due);
}
