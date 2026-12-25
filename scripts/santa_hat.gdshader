// The Santa hat's felt and fur (see christmas.gd). The model stands straight up; this folds it over, the band staying put
// and the cloth bending more and more towards its bobble.
shader_type spatial;

uniform vec4 color : source_color = vec4(1.0);
uniform float fur = 0.0;           // 1: fur, 0: felt
uniform vec2 lean;                 // which way it's folded over, x and z, and how far: 0 upright, 1 right over

const float BAND = 0.13;           // nothing bends below this ...
const float CLOTH = 0.86;          // ... and it's this much further to the bobble
const float FOLD = 2.5;            // how far round the bobble has turned at 1, radians
const int STEPS = 10;

void vertex() {
	float far = length(lean);
	if (far > 0.001) {
		vec3 way = vec3(lean.x, 0.0, lean.y) / far;
		// Follow the cloth's middle up to this height: how far it's gone `way`, and up.
		float up = clamp((VERTEX.y - BAND) / CLOTH, 0.0, 1.0);
		vec2 middle = vec2(0.0, min(VERTEX.y, BAND));
		for (int i = 0; i < STEPS; i++) {
			float turn = FOLD * far * pow(up * (float(i) + 0.5) / float(STEPS), 1.4);
			middle += vec2(sin(turn), cos(turn)) * up * CLOTH / float(STEPS);
		}
		float turned = FOLD * far * pow(up, 1.4);
		float s = sin(turned);
		float c = cos(turned);
		middle += vec2(s, c) * max(VERTEX.y - BAND - CLOTH, 0.0);
		// Everything round the middle turns with it.
		float side = dot(VERTEX, way);
		vec3 across = VERTEX - way * side - vec3(0.0, VERTEX.y, 0.0);
		VERTEX = across + way * (middle.x + side * c) + vec3(0.0, middle.y - side * s, 0.0);
		float n = dot(NORMAL, way);
		NORMAL += way * (n * (c - 1.0) + NORMAL.y * s) + vec3(0.0, NORMAL.y * (c - 1.0) - n * s, 0.0);
	}
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = color.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
	// Slock's own light is under it: the fur picks some up, and the felt's nap catches it at the edges.
	EMISSION = color.rgb * mix(0.05 + 0.35 * edge, 0.16, fur);
}
