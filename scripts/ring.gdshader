// A shockwave (see sparks.gd): a ring of light racing outwards, thinning as it goes. On a flat square it just fits.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 color = vec4(1.0);
instance uniform float t = 0.0;    // 0..1 through its life

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float r = 1.0 - pow(1.0 - t, 3.0);
	float width = mix(0.16, 0.03, t);
	ALPHA = smoothstep(r - width, r, d) * smoothstep(r + 0.012, r, d) * (1.0 - t);
	ALBEDO = color.rgb * 0.55;
}
