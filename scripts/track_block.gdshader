// A chase's blocks and decks: the maze's own textures (Section._look), on blocks that fly into place and
// tumble away (track_fly). COLOR is the colour of their glowing pipes.
shader_type spatial;
render_mode world_vertex_coords;
#include "res://scripts/track_fly.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(0.8);
uniform float glow = 4.5;

varying flat vec3 pipe;
varying flat float hot;

void vertex() {
	float s = from + INSTANCE_CUSTOM.x + UV2.x;
	float id = INSTANCE_CUSTOM.y + UV2.y;
	vec3 at = UV2.y > 0.0 ? VERTEX : MODEL_MATRIX[3].xyz; // a deck's bits don't turn
	hot = fly(VERTEX, NORMAL, TANGENT, at, s, id, INSTANCE_CUSTOM.z);
	pipe = COLOR.rgb;
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(albedo_map, UV).rgb * tint;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 1.6;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	EMISSION = texture(glow_map, UV).rgb * pipe * glow + pipe * hot * 0.9;
}
