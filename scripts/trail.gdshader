// The light Slock leaves behind it at speed (see rush.gd): two bright lines off its corners and a glow between them.
// UV: across the trail, and how old it is there (0 at Slock, 1 gone). COLOR.a: how fast it was going there.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color = vec3(1.0, 0.1, 0.04);

void fragment() {
	float off = abs(UV.x - 0.5) * 2.0;
	float line = smoothstep(0.7, 0.86, off) * smoothstep(1.0, 0.9, off);
	float fade = pow(1.0 - UV.y, 1.6);
	vec3 hot = mix(color, vec3(1.0, 0.75, 0.5), pow(1.0 - UV.y, 6.0) * 0.6); // fresh light is whiter
	ALBEDO = hot * (line * 3.2 + 0.4 * (1.0 - off * 0.5)) * fade;
	ALPHA = COLOR.a;
}
