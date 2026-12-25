// Everything that just glows in a chase: a trick's rails, its hoops, the chevrons and the gold.
// It flies in and out with the rest (track_fly), and flares up just behind Slock as he goes by. COLOR is its colour.
shader_type spatial;
render_mode unshaded, world_vertex_coords;
#include "res://scripts/track_fly.gdshaderinc"

uniform float bright = 1.6;
uniform float tail = 5.0;          // how far behind him the flare reaches ...
uniform float flare = 1.1;         // ... and how much brighter it gets

varying flat float hot;
varying float behind;
varying vec3 color;

void vertex() {
	float s = from + INSTANCE_CUSTOM.x + UV2.x;
	float id = INSTANCE_CUSTOM.y + UV2.y;
	vec3 at = UV2.y > 0.0 ? VERTEX : MODEL_MATRIX[3].xyz;
	behind = me - (UV2.y > 0.0 ? UV.y : s);
	hot = fly(VERTEX, NORMAL, TANGENT, at, s, id, INSTANCE_CUSTOM.z);
	color = COLOR.rgb;
}

void fragment() {
	ALBEDO = color * bright * (1.0 + flare * step(0.0, behind) * exp(-max(behind, 0.0) / tail * 3.0) + hot * 1.2);
}
