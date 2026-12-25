// Snow, round the camera wherever it is (see christmas.gd): each flake has a place of its own in a box that repeats for
// ever, and falls through it. Per flake: INSTANCE_CUSTOM, four random numbers of its own.
shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, shadows_disabled;

const vec3 BOX = vec3(84.0, 46.0, 84.0);
const float COURSE = 15.0;         // over the maze itself (this close to x = 0) there's less, so you can see

varying float strength;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	float drift = TIME * (0.35 + 0.3 * own.y) + own.w * 40.0;
	vec3 at = own.xyz * BOX + vec3(sin(drift) * 0.9 + TIME * 0.35, -TIME * (1.1 + 1.3 * own.w), cos(drift * 0.8) * 0.7);
	vec3 middle = CAMERA_POSITION_WORLD - vec3(0.0, 13.0, 14.0);
	at = mod(at - middle, BOX) - BOX * 0.5 + middle;
	vec3 out_from = abs(at - middle) / (BOX * 0.5);
	float inside = 1.0 - smoothstep(0.75, 1.0, max(out_from.x, max(out_from.y, out_from.z)));
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	strength = inside * smoothstep(5.0, 11.0, -seen.z) * mix(0.3, 1.0, smoothstep(COURSE * 0.7, COURSE * 1.3, abs(at.x)));
	VERTEX = seen + vec3(VERTEX.xy * (0.1 + 0.13 * own.z), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.78, 0.86, 1.0);
	ALPHA = strength * smoothstep(0.5, 0.1, length(UV - 0.5)) * 0.85;
}
