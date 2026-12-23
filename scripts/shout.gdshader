// The words that hit the screen (see shout.gd), flat and lit from within: white on top, their own colour below a hard
// cut, a glint that runs across as they land. Drawn over everything. One unit is a capital's height, from the baseline.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 hue : source_color = vec4(1.0);
instance uniform float fade = 1.0;
instance uniform float plain = 0.0;  // 1: one flat colour (the dark edge, the ghosts)
instance uniform float split = 0.46; // how far up its own colour goes, before the white
instance uniform float glint = -9.0; // where the glint is along the word

varying vec2 at;

void vertex() {
	at = VERTEX.xy;
}

void fragment() {
	float cut = smoothstep(-0.012, 0.012, at.y - split);
	vec3 below = hue.rgb * mix(1.9, 1.25, clamp(at.y / split, 0.0, 1.0));
	vec3 above = mix(vec3(1.0), hue.rgb, 0.08) * mix(0.95, 1.25, clamp((at.y - split) / (1.0 - split), 0.0, 1.0));
	vec3 face = mix(below, above, cut);
	face += vec3(1.6) * smoothstep(0.28, 0.0, abs(at.x - at.y * 0.5 - glint));
	ALBEDO = mix(face, hue.rgb, plain);
	ALPHA = fade * hue.a;
}
