class_name Night
extends Node3D
## The game's look: night. A dim warm key light, a cold one from behind, and a dark city of concrete megablocks
## (megablocks.gdshader) going by under and beside the course, so what lights the maze is what's in it: the pipes, the
## pellets, Slock. Bright things bloom. Add one to a scene and call follow() with where Slock is, so the city keeps up.
## The city breathes: long slow swells go through it, the blocks rising and sinking in their turn, for something calm
## under all the rush. It's only for show; the course never moves. Where there's a chase between two floors, make_room() for
## the city that brings with it (track_city.gd).

const PERIOD := 150.0             # the city repeats along the course this often (world units) ...
const BLOCKS := 190               # ... with this many megablocks in each repeat
const GRID := 3.0                 # they stand on this grid
const COURSE := 27.0              # nothing but low blocks this close to x = 0: the course (and its side rooms) is there
const SIDE := 70.0                # how far out the city goes to each side
const UNDER := -20.0              # the low blocks' tops, from the course's floor
const SWING := Vector2(4.0, 9.0)  # how far a block goes from its lowest to its highest: the least and the most
const CLIMB := 1.0 / 24.0         # how steeply the course climbs, roughly: a floor (Section.RISE) every section
const SINK := 1.6                 # seconds for the city to make room

var climb := func(z: float) -> float: return maxf(0.0, -z * CLIMB) # how high the course is at `z`, roughly
var _city: Array[MultiMeshInstance3D] = [] # the repeat Slock is in, and the ones before and after
var _at := 1 << 30                # which repeat that is
var _look: ShaderMaterial         # the blocks'
var _sinking: Tween


func _ready() -> void:
	var world := WorldEnvironment.new()
	world.environment = environment()
	add_child(world)
	var sun := sunlight()
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.95
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, -140, 0)
	rim.light_color = Color(0.45, 0.7, 1.0)
	rim.light_energy = 0.5
	add_child(rim)
	var blocks := _megablocks()
	for i in 3:
		var repeat := MultiMeshInstance3D.new()
		repeat.multimesh = blocks
		repeat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		repeat.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(repeat)
		_city.append(repeat)
	if Christmas.on:
		_look.set_shader_parameter("snow", 1.0)
		add_child(Christmas.new())
	follow(Vector3.ZERO)


## Keep the city round `p`: it's three repeats of the same stretch, and the hindmost moves up in front.
func follow(p: Vector3) -> void:
	var here := floori(-p.z / PERIOD)
	if here == _at:
		return
	_at = here
	for i in 3:
		var k := here - 1 + i
		_city[posmod(k, 3)].position = Vector3(0, climb.call(-k * PERIOD), -k * PERIOD)


## No city between these two `z`s: it sinks out of the way. The same twice, and it's all back.
func make_room(near: float, far: float) -> void:
	if _sinking != null:
		_sinking.kill()
	_look.set_shader_parameter("gap", Vector2(far, near))
	_look.set_shader_parameter("sunk", 0.0)
	if near != far:
		_sinking = create_tween()
		_sinking.tween_method(func(f: float) -> void: _look.set_shader_parameter("sunk", f), 0.0, 1.0, SINK)


## One repeat of the city: low blocks under the course, taller ones the further out they stand.
func _megablocks() -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var swing := RandomNumberGenerator.new() # its own, so the city's the same one as ever
	swing.seed = 24
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	_look = ShaderMaterial.new()
	_look.shader = load("res://scripts/megablocks.gdshader")
	mm.mesh.material = _look
	mm.instance_count = BLOCKS
	for k in BLOCKS:
		var size := Vector3(snappedf(rng.randf_range(3, 11), GRID), 60.0, snappedf(rng.randf_range(3, 11), GRID))
		var x := snappedf(rng.randf_range(-SIDE, SIDE), GRID)
		var z := -snappedf(rng.randf_range(0.0, PERIOD), GRID)
		var top := UNDER - rng.randf_range(0.0, 8.0)
		var above := 0.8 # how much of its swing is above where it stands: there's room under the course ...
		if absf(x) - size.x * 0.5 > COURSE:
			top = rng.randf_range(-15.0, 0.0) if absf(x) < 45.0 else rng.randf_range(-9.0, 14.0)
			above = 0.0 if absf(x) < 45.0 else 0.5 # ... but next to it they mustn't come up in front of it
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(size), Vector3(x, top - size.y * 0.5, z)))
		mm.set_instance_custom_data(k, Color(rng.randf(), above, swing.randf_range(SWING.x, SWING.y)))
	return mm


## The night air and how the camera sees it. Without `effects` it's only the light and the reflections, for the small
## windows the HUD shows models in (hud.gd), which are see-through behind.
static func environment(effects := true) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.005, 0.007)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.62, 0.85)
	env.ambient_light_energy = 0.2 if effects else 0.6
	# What polished things reflect (Slock's wet coat, Slock of Steel, the pickups' chrome): a cold sky, a warm horizon.
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.5, 0.55, 0.62)
	sky.sky_horizon_color = Color(0.9, 0.62, 0.38)
	sky.ground_horizon_color = Color(0.16, 0.14, 0.13)
	sky.ground_bottom_color = Color(0.03, 0.03, 0.04)
	sky.sun_angle_max = 0.0
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	if not effects:
		return env

	env.glow_enabled = true # bloom, for what's brighter than white
	env.glow_intensity = 0.75
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var spread := [0.0, 0.8, 1.0, 0.8, 0.5, 0.3, 0.0]
	for i in spread.size():
		env.set_glow_level(i, spread[i])
	env.ssao_enabled = true # dark corners
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.6
	env.ssil_enabled = true # glowing things light what's next to them
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.4
	env.ssr_enabled = true
	env.fog_enabled = true # the city fades into the dark
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.008, 0.012, 0.02)
	env.fog_depth_begin = 32.0
	env.fog_depth_end = 85.0
	env.fog_density = 0.9
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.003
	env.volumetric_fog_albedo = Color(0.8, 0.85, 1.0)
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 0.1
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.08
	return env


## The key light (without its shadow).
static func sunlight() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 48, 0)
	sun.light_color = Color(1.0, 0.8, 0.6)
	sun.light_energy = 0.75
	sun.light_angular_distance = 1.2
	return sun
