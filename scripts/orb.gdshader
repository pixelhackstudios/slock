// Glowing orbs (pellets), drawn in batches: a hot middle and a glassy rim, bright enough to bloom. Each bobs up and down
// at its own pace, from its batch's custom data: (phase, speed in rad/s, height).
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, shadows_disabled;

uniform vec4 albedo : source_color = vec4(0.25, 0.55, 1.0, 1.0);
uniform float glow = 1.8;

void vertex() {
	VERTEX.y += sin((TIME + INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y) * INSTANCE_CUSTOM.z;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = albedo.rgb;
	EMISSION = albedo.rgb * glow * (0.35 + 1.4 * pow(facing, 4.0) + pow(1.0 - facing, 3.0));
	ROUGHNESS = 0.05;
	ALPHA = 0.95;
}
