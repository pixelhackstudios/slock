// Speed, seen on the screen (see rush.gd): towards the edges the picture smears along the way Slock is going and its
// colours pull apart, and the corners darken. Round Slock it's left sharp, so the maze is always readable.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float rush = 0.0;          // 0..1
uniform vec2 way = vec2(1.0, 0.0); // the way it's going, on the screen
uniform float zoom = 0.0;          // 1: it's going straight ahead, so the smear is out from the middle (intro.gd)
uniform vec2 middle = vec2(0.5);   // where Slock is, in UV
uniform float aspect = 1.78;

const int TAPS = 7;

void fragment() {
	vec2 from = (SCREEN_UV - middle) * vec2(aspect, 1.0);
	float edge = smoothstep(0.55, 1.15, length(from)) * rush;
	vec2 along = mix(way, normalize(from + 1e-4), zoom);
	vec2 smear = vec2(along.x / aspect, along.y) * edge * 0.05;
	vec3 sum = vec3(0.0);
	float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	for (int i = 0; i < TAPS; i++) {
		vec2 at = SCREEN_UV + smear * ((float(i) + jitter) / float(TAPS - 1) - 0.5);
		sum.r += texture(screen, at + smear * 0.12).r;
		sum.g += texture(screen, at).g;
		sum.b += texture(screen, at - smear * 0.12).b;
	}
	COLOR = vec4(sum / float(TAPS) * (1.0 - 0.45 * edge), 1.0);
}
