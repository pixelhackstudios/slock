// Wet jelly (Slock, swurms), bent by the wobble (see jelly_wobble.gdshaderinc): the world behind shows through it, bent
// and tinted, and it glows where it's seen edge-on. Its outline is jelly_outline.gdshader.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

#include "res://scripts/jelly_wobble.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0, 0.03, 0.05, 1.0);
uniform vec3 emission : source_color = vec3(0.45, 0.0, 0.03);
uniform float glow = 1.6;
uniform float heat = 0.0;          // 0..1: going fast, its edges burn (see rush.gd)
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;

void vertex() {
	wobble(VERTEX, NORMAL);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 2.2);
	vec3 behind = textureLod(screen, SCREEN_UV - NORMAL.xy * 0.04, 1.0).rgb;
	vec3 tint = albedo.rgb;
	ALBEDO = tint * 0.28;
	EMISSION = behind * tint * 1.1 + emission * glow * (0.12 + 0.9 * edge) + tint * tint * edge * glow * 0.45;
	EMISSION += heat * (tint * 0.5 + (tint + vec3(0.0, 0.28, 0.02)) * edge * 3.0);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
	ALPHA = 1.0;
}
