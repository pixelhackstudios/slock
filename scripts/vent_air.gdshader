// The air rushing up out of an open vent (vent.gd): streaks up the inside of a tube, fading out at the top.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.45, 0.3);
uniform float strength = 0.5;
uniform float streaks = 13.0;      // round the tube
uniform float speed = 2.6;

float hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

void fragment() {
	float lane = floor(UV.x * streaks);
	float across = abs(fract(UV.x * streaks) - 0.5) * 2.0;
	float up = 1.0 - UV.y;
	float along = fract(up * 0.7 - TIME * speed * (0.6 + 0.7 * hash(lane)) + hash(lane + 7.0));
	float streak = smoothstep(0.0, 0.5, along) * smoothstep(1.0, 0.75, along) * (1.0 - across * across);
	ALBEDO = tint * streak * strength * smoothstep(0.0, 0.25, up) * (1.0 - smoothstep(0.35, 1.0, up));
}
