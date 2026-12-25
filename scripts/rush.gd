class_name Rush
extends Node3D
## What makes Slock feel as fast as it is. Looks only: the physics, the tilt and the controls don't know it's here.
## The faster Slock goes (speed(), 0..1), the wider the camera's view opens, the hotter Slock burns, the longer its
## trail of light, the more streaks whip past and the more the edges of the screen smear. Smacking into a wall throws
## sparks and shakes the camera, by how fast it was going. The things that happen in a run (a pellet eaten, a gate
## opened...) each have their own burst: main.gd calls them. And the pipes in the maze's walls show the state of the run:
## amber, blue while a power pellet lasts, beating red when time is running out.

const SLOW := 7.0                 # blocks/s: at this speed nothing shows ...
const FAST := 24.0                # ... and at this one, everything
const FOV_OPENS := 8.0            # degrees the view widens at full speed
const TRAIL_LIFE := 0.42          # seconds
const TRAIL_STEP := 0.2           # blocks between its points
const STREAKS := 130.0            # a second, at full speed
const SMACK := 5.0                # blocks/s lost at once that count as smacking into something
const SHAKE := 0.4                # world units the camera moves at the worst
const LOW_TIME := 10.0            # seconds left when the pipes turn red

const PIPES_POWER := Color(0.15, 0.4, 3.4) # (the pipes' own yellow is multiplied by these)
const PIPES_LOW := Color(1.3, 0.15, 0.1)
const EMBER := Color(2.4, 0.75, 0.12)
const JELLY := Color(2.2, 0.06, 0.06)
const PELLET := Color(0.2, 0.7, 2.4)
const GOLD := Color(2.4, 1.1, 0.1)
const SLIME := Color(0.4, 2.0, 0.12)
const TEAL := Color(0.2, 2.0, 1.85)
const POWER := Color(0.22, 0.45, 2.6)
const STEEL := Color(1.8, 2.0, 2.4)

var slock: Slock
var rig: TiltRig
var sparks: Sparks
var _fov := 40.0                  # the camera's own
var _speed := 0.0                 # 0..1, eased
var _kick := 0.0                  # degrees more view, from a launch or a gate, dying away
var _shaking := 0.0               # 0..1, dying away
var _last_v := Vector3.ZERO
var _last_p := Vector3.ZERO
var _was_launching := false
var _streaks_due := 0.0
var _trail: ImmediateMesh
var _trail_look: ShaderMaterial
var _trail_points: Array[Dictionary] = []
var _screen: ColorRect
var _screen_look: ShaderMaterial
var _clock := 0.0
var _powered := false
var _steel := false


func _init(for_slock: Slock, camera: TiltRig) -> void:
	slock = for_slock
	rig = camera


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_fov = rig.fov
	sparks = Sparks.new()
	add_child(sparks)
	_trail = ImmediateMesh.new()
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _trail
	ribbon.top_level = true
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
	_trail_look = ShaderMaterial.new()
	_trail_look.shader = load("res://scripts/trail.gdshader")
	ribbon.material_override = _trail_look
	add_child(ribbon)
	var layer := CanvasLayer.new()
	layer.layer = -1 # over the world, under the HUD
	add_child(layer)
	_screen = ColorRect.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_look = ShaderMaterial.new()
	_screen_look.shader = load("res://scripts/rush.gdshader")
	_screen.material = _screen_look
	layer.add_child(_screen)
	settle()


## Slock has been put somewhere (a new run, back after a fall): nothing carries over.
func settle() -> void:
	_trail_points.clear()
	_last_p = slock.global_position
	_last_v = Vector3.ZERO
	_was_launching = false
	_speed = 0.0
	_kick = 0.0


## How fast it's going, 0 (slow) to 1 (flat out).
func speed() -> float:
	return _speed


## Every frame: what's running and how long is left, for the pipes and the trail.
func show_state(power_left: float, steel_left: float, time_left: float) -> void:
	_powered = power_left > 0.0
	_steel = steel_left > 0.0
	if _powered:
		var ending := 0.5 + 0.5 * sin(_clock * 20.0) if power_left < Main.POWER_FLASH else 1.0
		Section.light_pipes(PIPES_POWER, (0.8 + 0.25 * sin(_clock * 7.0)) * ending + 0.15)
	elif time_left < LOW_TIME:
		var beat := pow(0.5 + 0.5 * cos(_clock * TAU * lerpf(3.0, 1.4, time_left / LOW_TIME)), 3.0)
		Section.light_pipes(PIPES_LOW, 0.35 + 1.5 * beat)
	else:
		Section.light_pipes(Section.PIPE_AMBER, 1.0 + 0.5 * _speed)


# ------------------------------------------------------------------ things that happen

func ate(at: Vector3, gold := false) -> void:
	var way := slock.linear_velocity * 0.5
	for i in 7:
		var out := Vector3(randf_range(-1, 1), randf_range(0.1, 1.2), randf_range(-1, 1)).normalized()
		sparks.spark(at, way + out * randf_range(3.0, 8.0) * slock.size, GOLD if gold else PELLET,
			randf_range(0.18, 0.4), randf_range(0.025, 0.055) * slock.size)
	sparks.ring(_underfoot(at), (GOLD if gold else PELLET) * 0.5, 1.1 * slock.size, 0.28)


## A pickup taken (a key, a clock, a powerup).
func took(at: Vector3, color: Color) -> void:
	sparks.burst(at, color * 2.2, 45, 11.0, 1.1)
	sparks.ring(_over_walls(at), color * 1.2, 3.5, 0.45)
	sparks.flash(at + Vector3.UP, color, 8.0, 7.0, 0.35)
	_kick = maxf(_kick, 2.5)


func power(at: Vector3) -> void:
	sparks.burst(at, POWER, 90, 16.0, 1.3)
	sparks.ring(_over_walls(at), POWER, 14.0, 0.8)
	sparks.ring(_over_walls(at), GOLD * 0.8, 7.0, 0.5)
	sparks.flash(at + Vector3.UP * 2.5, Color(0.4, 0.6, 1.0), 6.0, 14.0, 0.6)
	_kick = maxf(_kick, 6.0)
	shake(0.55)


## A swurm eaten, shot or smashed: it bursts, the more in a row the bigger.
func splat(at: Vector3, scared: bool, in_a_row: int) -> void:
	var color := POWER if scared else SLIME
	var big := 1.0 + 0.25 * mini(in_a_row, 4)
	sparks.burst(at, color, roundi(70 * big), 14.0 * big, 1.7)
	sparks.burst(at, Color(3, 3, 3), 16, 18.0 * big, 0.8)
	sparks.ring(_over_walls(at), color, 5.0 * big, 0.5)
	sparks.flash(at + Vector3.UP * 1.5, color * 0.35, 5.0, 8.0, 0.35)
	_kick = maxf(_kick, 3.0 * big)
	shake(0.5 * big)


## A swurm got Slock.
func stung(at: Vector3) -> void:
	sparks.burst(at, SLIME, 40, 12.0, 1.2)
	sparks.burst(slock.global_position, JELLY, 40, 11.0, 1.3)
	sparks.ring(_over_walls(at), SLIME * 0.8, 4.0, 0.4)
	shake(0.85)


## The gate opens: a pillar of light goes up, wherever it is.
func gate_opened(at: Vector3) -> void:
	for i in 90:
		var round := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.1, 0.55)
		sparks.spark(at + round, round * 3.0 + Vector3.UP * randf_range(8.0, 26.0), TEAL, randf_range(0.5, 1.2),
			randf_range(0.04, 0.09), 9.0, 0.05)
	sparks.ring(_over_walls(at), TEAL, 9.0, 0.9)
	sparks.flash(at + Vector3.UP * 2.0, Color(0.3, 1.0, 0.95), 7.0, 12.0, 0.8)


func through_gate(at: Vector3) -> void:
	sparks.burst(at, TEAL, 80, 18.0, 1.2, slock.linear_velocity.normalized())
	sparks.ring(at, TEAL, 8.0, 0.6)
	sparks.flash(at + Vector3.UP, Color(0.3, 1.0, 0.95), 6.0, 11.0, 0.5)
	_kick = maxf(_kick, 9.0)
	shake(0.4)


func fired(at: Vector3, way: Vector3) -> void:
	sparks.burst(at + way * 0.5 * slock.size, GOLD, 26, 20.0, 0.9, way * 2.0, 0.3)
	sparks.flash(at + way, Color(1.0, 0.7, 0.3), 9.0, 6.0, 0.15)
	_kick = maxf(_kick, 2.0)
	shake(0.35)


## A slug in flight leaves a little fire behind it, each step.
func slug_flies(at: Vector3, way: Vector3) -> void:
	sparks.spark(at, -way * 5.0 + Vector3.UP * randf_range(0.0, 2.0), GOLD, 0.25, 0.09 * slock.size)


func wall_smashed(at: Vector3) -> void:
	sparks.burst(at, EMBER, 45, 15.0, 1.1)
	sparks.ring(_over_walls(at), EMBER * 0.7, 3.2, 0.4)
	sparks.flash(at + Vector3.UP, Color(1.0, 0.6, 0.25), 9.0, 7.0, 0.3)
	shake(0.5)


## Off the edge or down a pit: back at the gate.
func landed_back(at: Vector3) -> void:
	settle()
	sparks.burst(at, JELLY, 60, 10.0, 1.3)
	sparks.ring(_over_walls(at), JELLY, 5.0, 0.6)
	shake(0.7)


## Shake the camera, 0..1 (the worst shake going wins; they don't add up).
func shake(hard: float) -> void:
	_shaking = clampf(maxf(_shaking, hard), 0.0, 1.0)


func _underfoot(at: Vector3) -> Vector3:
	return Vector3(at.x, slock.global_position.y - slock.height * 0.5 + 0.04, at.z)


## Just above the walls, so a big ring rolls out over the maze.
func _over_walls(at: Vector3) -> Vector3:
	return _underfoot(at) + Vector3.UP * 1.06 * slock.size


# ------------------------------------------------------------------ every frame

func _physics_process(_delta: float) -> void:
	var p := slock.global_position
	var v := slock.linear_velocity
	if (p - _last_p).length() > 2.0 * slock.size: # put somewhere else
		settle()
		return
	if slock.launching != _was_launching:
		_was_launching = slock.launching
		if slock.launching:
			_launched(p)
		else:
			_landed(p)
		_last_v = Vector3.ZERO
	elif not slock.launching:
		var flat := Vector3(_last_v.x, 0, _last_v.z)
		var way := flat.normalized()
		var lost := (flat.length() - v.dot(way)) / slock.size
		if lost > SMACK:
			_smacked(p, way, lost)
	_last_p = p
	_last_v = v


## Slock ran into something in front of it, losing `lost` blocks/s.
func _smacked(p: Vector3, way: Vector3, lost: float) -> void:
	var hard := clampf(lost / FAST, 0.0, 1.0)
	var at := p + way * 0.5 * slock.size
	var side := way.cross(Vector3.UP)
	for i in roundi(8.0 + 50.0 * hard * hard): # sparks spray along the wall and back off it
		var out := side * randf_range(-1.0, 1.0) * 1.6 + Vector3.UP * randf_range(0.0, 1.0) - way * randf_range(0.1, 0.9)
		sparks.spark(at + side * randf_range(-0.4, 0.4) * slock.size, out.normalized() * randf_range(3.0, 7.0 + 13.0 * hard)
			* slock.size, STEEL if _steel else (EMBER if randf() < 0.65 else JELLY), randf_range(0.2, 0.55),
			randf_range(0.018, 0.045) * slock.size)
	if hard > 0.45:
		sparks.ring(_underfoot(p), JELLY * 0.7, 2.4 * hard * slock.size, 0.3)
		sparks.flash(at + Vector3.UP * 0.5 - way * 0.3, Color(1.0, 0.45, 0.2), 7.0 * hard, 5.0, 0.18)
	shake(0.55 * hard * hard)


func _launched(p: Vector3) -> void:
	sparks.burst(p, EMBER, 70, 15.0, 1.1, Vector3(_last_v.x, 0, _last_v.z).normalized() * -0.8 + Vector3.UP * 0.4)
	sparks.ring(_underfoot(p), EMBER, 3.5, 0.45)
	_kick = maxf(_kick, 9.0)
	shake(0.3)


func _landed(p: Vector3) -> void:
	sparks.ring(_underfoot(p), JELLY, 3.6 * slock.size, 0.45)
	sparks.burst(_underfoot(p), JELLY, 45, 10.0, 1.1)
	shake(0.55)


func _process(delta: float) -> void:
	_clock += delta
	var p := slock.get_global_transform_interpolated().origin
	var v := slock.linear_velocity
	var target := clampf((v.length() / slock.size - SLOW) / (FAST - SLOW), 0.0, 1.0)
	_speed = lerpf(_speed, target, 1.0 - exp(-delta * (9.0 if target > _speed else 5.0)))
	_kick = move_toward(lerpf(_kick, 0.0, 1.0 - exp(-4.0 * delta)), 0.0, delta)
	_shaking = maxf(0.0, _shaking - 2.6 * delta)
	rig.fov = _fov + FOV_OPENS * _speed * _speed + _kick
	var jolt := _shaking * _shaking * SHAKE # the lens shifts, never the tilt: downhill always looks downhill
	rig.h_offset = jolt * sin(_clock * 71.0)
	rig.v_offset = jolt * sin(_clock * 59.0 + 1.3)
	slock.set_heat(_speed)
	_streak(p, v, delta)
	_draw_trail(p)
	_smear(p, v)


## Streaks of light, whipping past the other way.
func _streak(p: Vector3, v: Vector3, delta: float) -> void:
	if _speed < 0.25:
		return
	var way := v.normalized()
	var side := way.cross(Vector3.UP).normalized()
	_streaks_due += STREAKS * _speed * delta
	while _streaks_due >= 1.0:
		_streaks_due -= 1.0
		var across := randf_range(1.2, 9.0) * (1.0 if randf() < 0.5 else -1.0) # not over Slock itself
		var at := p + way * randf_range(0.0, 12.0) + side * across + Vector3.UP * randf_range(0.8, 4.5)
		sparks.spark(at, -way * v.length() * 0.7, Color(0.5, 0.75, 1.1) * randf_range(0.25, 0.8) * _speed, 0.3, 0.018,
			0.0, 0.07)


## Which way the top of him points.
func _up() -> Vector3:
	return Vector3.UP


func _draw_trail(p: Vector3) -> void:
	var up := _up()
	var feet := p - up * (slock.height * 0.5 - 0.05)
	if _trail_points.is_empty() or (feet - _trail_points[-1].at).length() > TRAIL_STEP * slock.size:
		_trail_points.append({"at": feet, "born": _clock, "bright": _speed, "wide": slock.size * 0.46, "up": up})
	while not _trail_points.is_empty() and _clock - _trail_points[0].born > TRAIL_LIFE:
		_trail_points.pop_front()
	_trail.clear_surfaces()
	var n := _trail_points.size()
	if n < 2:
		return
	_trail_look.set_shader_parameter("color", Color(0.15, 0.4, 1.4) if _powered else (Color(0.7, 0.85, 1.1) if _steel
		else Color(1.0, 0.1, 0.04)))
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1: # the last one is Slock itself
		var point: Dictionary = _trail_points[mini(i, n - 1)]
		var at: Vector3 = feet if i == n else point.at
		var before: Vector3 = _trail_points[maxi(0, i - 1)].at
		var after: Vector3 = feet if i >= n - 1 else _trail_points[i + 1].at
		var side: Vector3 = (after - before).cross(up if i == n else point.up).normalized() * point.wide
		var age: float = 0.0 if i == n else clampf((_clock - point.born) / TRAIL_LIFE, 0.0, 1.0)
		for s in [0.0, 1.0]:
			_trail.surface_set_color(Color(1, 1, 1, point.bright))
			_trail.surface_set_uv(Vector2(s, age))
			_trail.surface_add_vertex(at + side * (s * 2.0 - 1.0))
	_trail.surface_end()


## The edges of the screen (rush.gdshader), smearing along the way Slock is going.
func _smear(p: Vector3, v: Vector3) -> void:
	var hard := _speed * _speed + _kick * 0.05
	_screen.visible = hard > 0.02
	if not _screen.visible:
		return
	var size := get_viewport().get_visible_rect().size
	var way := rig.unproject_position(p + v.normalized()) - rig.unproject_position(p)
	_screen_look.set_shader_parameter("rush", minf(hard, 1.0))
	_screen_look.set_shader_parameter("way", way.normalized())
	_screen_look.set_shader_parameter("middle", rig.unproject_position(p) / size)
	_screen_look.set_shader_parameter("aspect", size.x / size.y)
