// Sparks (see sparks.gd): each flies on from where it's thrown, falls, slows, and is drawn out along the way it's going.
// Per spark: COLOR, and CUSTOM (seconds it lives, how hard it falls, how much its speed draws it out, thickness).
shader_type particles;

const float DRAG = 2.2;

void start() {
	USERDATA1 = vec4(0.0);         // its age
	USERDATA2 = COLOR;             // the colour it started
}

void process() {
	USERDATA1.x += DELTA;
	float age = USERDATA1.x / max(CUSTOM.x, 0.01);
	if (age >= 1.0) {
		ACTIVE = false;
	}
	if (CUSTOM.y > 0.0) {
		VELOCITY.y -= CUSTOM.y * DELTA;
		VELOCITY *= exp(-DRAG * DELTA);
	}
	float speed = length(VELOCITY);
	vec3 along = speed > 0.001 ? VELOCITY / speed : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(along, abs(along.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	float thick = CUSTOM.w * (1.0 - age * age);
	TRANSFORM[0].xyz = side * thick;
	TRANSFORM[1].xyz = along * (thick + speed * CUSTOM.z);
	TRANSFORM[2].xyz = cross(side, along) * thick;
	COLOR = vec4(USERDATA2.rgb * (1.0 - age * age), 1.0);
}
