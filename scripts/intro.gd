class_name Intro
extends Node3D
## The intro screen: the SLOCK logo standing on the maze's own blocks in front of the course, with Slock in its O, and
## your controller under it. The letters slam down one by one, Slock jumps into the O, and it waits for you.
## The controller is a model (models/controller.glb), there so people know they can use one: each control is labelled with
## what it does, it lights up when a controller is really connected, and its sticks, buttons and triggers move with
## yours (or with the mouse and keys that do the same). Tilting tilts the view round the logo, as it does the maze.
## dive(): Slock leaps out of the O into the maze and the camera goes after it, through the O, to where the game's
## camera is. Then it says `landed`, and it's done with. main.gd reads the buttons.

signal landed

const STAGE := Vector3(0, 0, 18)  # where it all stands: just in front of the course
const LOGO := 2.15                # the letters' height, world units
const LOGO_MIDDLE := 2.55         # half the word's width, in letter heights (art-work/models.py)
const O_AT := Vector3(2.48, 0.5, 0.0) # the middle of the O, in letter heights
const JELLY := 0.44               # Slock in the O, in letter heights

const CAMERA := Vector3(0, 4.6, 19.5) # from the foot of the logo
const LOOK := Vector3(0, -0.6, 0)
const VIEW := 30.0                # degrees
const CLEAR := 0.0007             # how thick the haze is, here
const LEAN := Vector2(9.0, 6.0)   # degrees the view swings round the logo at full tilt

const FIRST_DROP := 0.3           # seconds until the first letter drops ...
const DROP_GAP := 0.12            # ... between letters ...
const DROP := 0.24                # ... and how long one takes
const JUMP_IN := 0.26             # Slock's jump into the O
const HAT_ON := 0.42              # at Christmas a Santa hat drops onto the O, this long after Slock's in it
const WORDS_AT := 1.35            # when the words and the controller come up

const DIVE := 1.3                 # seconds
const LEAP_AT := 0.1              # Slock goes first ...
const LEAP_LANDS := 1.18          # ... and is down just before the camera is
const DIVE_VIEW := 84.0           # degrees, going through the O

const PAD_AT := Vector3(0, -1.98, -10.5) # the controller, from the camera
const PAD_SIZE := 0.9
const STICK_LEANS := 24.0         # degrees

const EMBER := Color(2.4, 0.75, 0.12)
const RED := Color(2.2, 0.06, 0.06)

var slock: Slock
var rig: TiltRig
var sparks: Sparks
var words: Words
var connected := false
var using := {}                   # control -> how much it's being used, 0..1: "tilt", "brake", "fire", "look"
var shown := 0.0                  # how far the words and the controller are up, 0..1
var clock := 0.0
var _covered := false             # another screen is over it: no words
var _camera: Camera3D
var _letters: Array[Node3D] = []
var _down := 0                    # letters that have landed
var _jelly: Jelly
var _in := false                  # Slock is in the O
var _hat: Christmas.Hat           # on the O, at Christmas
var _in_at := 0.0                 # when Slock got in, by the clock
var _foot := Vector3.ZERO         # the foot of the logo, under its middle
var _air: Environment
var _lean := Vector2.ZERO
var _mouse_moved := -10.0
var _shaking := 0.0
var _swurm: Array[Jelly] = []
var _pad: Node3D
var _parts := {}                  # the controller's moving parts, by name ...
var _homes := {}                  # ... where they are when they're let go ...
var _looks := {}                  # ... and its materials
var _shade: StandardMaterial3D    # the dark behind it
var _lit := 0.0                   # 0..1: a controller is connected
var _diving := -1.0               # seconds into the dive (-1: not yet)
var _path: Curve3D
var _through := 0.0               # how far along the path the O is, 0..1
var _from: Transform3D
var _screen: ColorRect             # its edges smear on the way down (rush.gdshader)
var _smear: ShaderMaterial


func _init(for_slock: Slock, game_camera: TiltRig, with_sparks: Sparks) -> void:
	slock = for_slock
	rig = game_camera
	sparks = with_sparks


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	position = STAGE
	slock.visible = false # it's in the O
	var blocks := Section.new(0, 0)
	var row := func(ends: String, middle: String) -> String: return ends + middle.repeat(39) + ends
	blocks.given_layout.assign([row.call("#", "#"), row.call("#", "#"), row.call("#", "#"), row.call("#", "."),
		row.call("#", "_")])
	add_child(blocks)
	_foot = Vector3(0, 1.0, blocks.row_z(3) + 0.1)
	_make_logo()
	_make_swurm(blocks.row_z(0))
	for lamp in [[Vector3(-8.5, 2.8, -1.6), Color(1.0, 0.5, 0.15), 3.0, 10.0], [Vector3(8.5, 2.8, -1.6), Color(0.25, 0.6, 1.0), 3.0, 10.0]]:
		_lamp(self, _foot + lamp[0], lamp[1], lamp[2], lamp[3])

	_camera = Camera3D.new()
	_camera.fov = VIEW
	_camera.near = 0.08
	_camera.far = 250.0
	var lens := CameraAttributesPractical.new() # what's behind the logo is a little out of focus
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = CAMERA.z + 3.0
	lens.dof_blur_far_transition = 16.0
	lens.dof_blur_amount = 0.05
	_camera.attributes = lens
	_air = Night.environment() # as in the game, but clearer: it's looking a long way, not down
	_air.volumetric_fog_density = CLEAR
	_camera.environment = _air
	add_child(_camera)
	_make_controller()

	var under := CanvasLayer.new()
	under.layer = -1
	add_child(under)
	_screen = ColorRect.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smear = ShaderMaterial.new()
	_smear.shader = load("res://scripts/rush.gdshader")
	_smear.set_shader_parameter("zoom", 1.0)
	_screen.material = _smear
	_screen.visible = false
	under.add_child(_screen)
	var over := CanvasLayer.new()
	add_child(over)
	words = Words.new(self)
	over.add_child(words)

	_aim(0.0)
	_camera.make_current()


## Put another screen over it, or take it off again.
func cover(on: bool) -> void:
	_covered = on


## Have it all standing already, Slock in the O.
func stand() -> void:
	clock = WORDS_AT - 0.15


## Off into the maze.
func dive() -> void:
	if _diving >= 0.0:
		return
	_diving = 0.0
	while _down < _letters.size(): # (in a hurry: it hadn't finished building)
		_letters[_down].position.y = 0.0
		_down += 1
	_from = _camera.global_transform
	var o := _o()
	var to := rig.global_position
	_path = Curve3D.new()
	_path.bake_interval = 0.1
	_path.add_point(_from.origin, Vector3.ZERO, (o - _from.origin) * 0.4)
	_path.add_point(o, Vector3(0, 0, 7), Vector3(0, 1.5, -20)) # straight through, and low over the maze ...
	_path.add_point(to, Vector3(1.0, -5.0, -9.0)) # ... then up and back, to look down on it
	_through = _path.get_closest_offset(o) / _path.get_baked_length()
	_jelly.hit(Vector3.UP, 14.0)


func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 30.0) # (the first frames are slow, and the letters mustn't miss their drop)
	clock += delta
	_shaking = maxf(0.0, _shaking - 2.4 * delta)
	_read_controls(delta)
	_build()
	_drop_hat(delta)
	_crawl()
	var up := 1.0 if clock > WORDS_AT and _diving < 0.0 else 0.0
	shown = move_toward(shown, up, delta * (2.6 if up > shown else 7.0))
	words.visible = not _covered
	_move_controller(delta)
	if _diving < 0.0:
		_aim(delta)
	else:
		_diving += delta
		_fly()


# ------------------------------------------------------------------ the stage

func _make_logo() -> void:
	var logo := Node3D.new()
	logo.position = _foot - Vector3(LOGO_MIDDLE * LOGO, 0, 0)
	logo.scale = Vector3.ONE * LOGO
	add_child(logo)
	var model: Node3D = load("res://models/logo.glb").instantiate()
	logo.add_child(model)
	var concrete := ShaderMaterial.new()
	concrete.shader = load("res://scripts/concrete.gdshader")
	for c in "SLOCK":
		var letter: MeshInstance3D = model.find_child("letter_" + c, true, false)
		letter.material_override = concrete
		letter.position.y = 50.0
		_letters.append(letter)
	if Christmas.on:
		_hat = Christmas.Hat.new()
		_hat.scale = Vector3.ONE * 1.05
		_hat.rotation.z = -0.2
		_hat.visible = false
		logo.add_child(_hat)
	_jelly = Jelly.new(Vector3.ONE * JELLY * LOGO)
	_jelly.visible = false
	add_child(_jelly)
	_lamp(_jelly, Vector3(0, -0.2, 1.6), Color(1.0, 0.08, 0.05), 0.8, 6.5)


## The middle of the O, in the world.
func _o() -> Vector3:
	return global_position + _foot + (O_AT - Vector3(LOGO_MIDDLE, 0, 0)) * LOGO


## The letters come down, and Slock after them.
func _build() -> void:
	while _down < _letters.size():
		var t := (clock - FIRST_DROP - _down * DROP_GAP) / DROP
		if t < 1.0:
			break
		var letter := _letters[_down]
		letter.position.y = 0.0
		_down += 1
		_shaking = maxf(_shaking, 0.55)
		var at := letter.global_position + Vector3(0, 0.05, 0.25 * LOGO)
		sparks.burst(at, EMBER, 34, 9.0, 1.2, Vector3(0, 0.5, 1.0))
		for side in [-1.0, 1.0]:
			sparks.burst(at + Vector3(side * 0.4 * LOGO, 0, 0), EMBER, 14, 7.0, 1.0, Vector3(side, 0.4, 0.6))
	for i in range(_down, _letters.size()):
		var t := clampf((clock - FIRST_DROP - i * DROP_GAP) / DROP, 0.0, 1.0)
		_letters[i].position.y = 4.5 * (1.0 - t * t)
		_letters[i].visible = t > 0.0
	for i in _down:
		_letters[i].visible = true

	var jump := (clock - FIRST_DROP - _letters.size() * DROP_GAP - DROP) / JUMP_IN
	if _in or (jump < 0.0 and _diving < 0.0):
		return
	_jelly.visible = true
	if jump < 1.0 and _diving < 0.0:
		_jelly.global_position = _o() + Vector3(0, 2.4 * sin(jump * PI) * (1.0 - jump), 12.0 * (1.0 - jump))
		return
	_in = true
	_in_at = clock
	_jelly.global_position = _o() + Vector3(0, 0, 0.16)
	_jelly.hit(Vector3.BACK, 16.0)
	_shaking = 0.9
	sparks.burst(_o() + Vector3(0, 0, 0.5), RED, 70, 13.0, 1.4, Vector3(0, 0.2, 1.0))
	sparks.flash(_o() + Vector3(0, 0.5, 2.0), Color(1.0, 0.25, 0.15), 9.0, 11.0, 0.5)


## The hat comes down on the O, and settles.
func _drop_hat(delta: float) -> void:
	if _hat == null or not _in:
		return
	var t := (clock - _in_at) / HAT_ON
	_hat.visible = t > 0.35
	_hat.position = Vector3(O_AT.x + 0.1, 0.97 + 3.0 * maxf(0.0, 1.0 - t * t), 0)
	_hat.hang(Vector2.ZERO if t < 1.0 else Vector2(0.72 + 0.05 * sin(clock * 1.3), 0.1 * sin(clock * 0.9)), delta)


## A swurm goes by in front now and then.
func _make_swurm(z: float) -> void:
	var size := 0.86
	for i in 5:
		var part := Jelly.new(Vector3.ONE * size, Jelly.Look.SWURM)
		part.set_colors(Color(0.12, 0.85, 0.1, 0.72), Color(0.02, 0.35, 0.02))
		part.position = Vector3(1000, size * 0.5, z)
		add_child(part)
		_swurm.append(part)
		size *= 0.86


func _crawl() -> void:
	var x := 24.0 - fposmod(clock * 2.6, 62.0)
	for part in _swurm:
		part.position.x = x
		part.rotation.y = 0.16 * sin(x * 1.7)
		x += part.scale.x * 0.93 + 0.05


func _lamp(to: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = at
	to.add_child(lamp)


# ------------------------------------------------------------------ the camera

## Waiting: the camera drifts, and swings round the logo with the tilt.
func _aim(delta: float) -> void:
	var tilt := _tilt()
	_lean = _lean.lerp(tilt, 1.0 - exp(-delta / 0.14))
	var swing := Basis(Vector3.UP, deg_to_rad(_lean.x * LEAN.x + 1.6 * sin(clock * 0.31))) \
		* Basis(Vector3.RIGHT, deg_to_rad(-_lean.y * LEAN.y + 0.7 * sin(clock * 0.23)))
	var middle := global_position + _foot + LOOK
	var at := middle + swing * (CAMERA - LOOK)
	var roll := deg_to_rad(_lean.x * 3.0)
	_camera.global_transform = Transform3D(Basis(), at).looking_at(middle, Vector3.UP.rotated(Vector3.BACK, roll))
	_jolt()


func _jolt() -> void:
	var jolt := _shaking * _shaking * 0.22
	_camera.h_offset = jolt * sin(clock * 71.0)
	_camera.v_offset = jolt * sin(clock * 59.0 + 1.3)


## The dive: faster and faster to the O, then slower and slower to where the game's camera is.
func _fly() -> void:
	var t := clampf(_diving / DIVE, 0.0, 1.0)
	var way := _through * pow(t / _through, 2.0) if t < _through \
		else 1.0 - (1.0 - _through) * pow((1.0 - t) / (1.0 - _through), 2.0)
	var at := _path.sample_baked(way * _path.get_baked_length(), true)
	var rot := _from.basis.get_rotation_quaternion()
	var before := smoothstep(0.0, _through, t)
	var after := smoothstep(_through, 1.0, t)
	rot = rot.slerp(Quaternion.IDENTITY, before).slerp(rig.global_basis.get_rotation_quaternion(), after)
	_camera.global_transform = Transform3D(Basis(rot), at)
	_camera.fov = lerpf(lerpf(VIEW, DIVE_VIEW, before * before), rig.fov, after)
	(_camera.attributes as CameraAttributesPractical).dof_blur_far_enabled = false
	_air.volumetric_fog_density = lerpf(CLEAR, 0.003, after)
	_jolt()
	var rush := 1.0 - absf(t - _through) / maxf(_through, 1.0 - _through)
	_smear.set_shader_parameter("rush", smoothstep(0.0, 0.8, rush))
	_smear.set_shader_parameter("aspect", _screen.size.x / _screen.size.y)
	_screen.visible = true
	var ahead := -_camera.global_basis.z
	for i in 5: # streaks of light going by
		var out := Vector3.RIGHT.rotated(Vector3.BACK, randf() * TAU) * randf_range(1.6, 7.0)
		sparks.spark(at + ahead * randf_range(5.0, 22.0) + out, -ahead * randf_range(20.0, 45.0),
			(Color(0.5, 0.75, 1.3) if randf() < 0.7 else EMBER * 0.6) * rush, 0.3, 0.02, 0.0, 0.06)

	var leap := clampf((_diving - LEAP_AT) / (LEAP_LANDS - LEAP_AT), 0.0, 1.0)
	if not slock.visible:
		var to := slock.global_position
		_jelly.global_position = _o().bezier_interpolate(_o() + Vector3(0, -0.4, -14), to + Vector3(0, 9, -3), to, leap)
		_jelly.scale = (Vector3.ONE * JELLY * LOGO).lerp(Vector3.ONE * slock.size, leap)
		_jelly.rotation = Vector3(-leap * TAU, 0, 0)
		if leap > 0.0:
			if _hat != null: # it goes with him
				_hat.queue_free()
				_hat = null
				_jelly.wear_hat()
			sparks.spark(_jelly.global_position, Vector3(randf_range(-2, 2), randf_range(0, 2), 4), RED, 0.4, 0.03)
	if leap >= 1.0 and not slock.visible:
		_jelly.visible = false
		slock.visible = true
	if t >= 1.0:
		rig.make_current()
		landed.emit()


# ------------------------------------------------------------------ the controller

func _make_controller() -> void:
	_pad = load("res://models/controller.glb").instantiate()
	_pad.scale = Vector3.ONE * PAD_SIZE
	_camera.add_child(_pad)
	for part: MeshInstance3D in _pad.find_children("*", "MeshInstance3D", true, false):
		_parts[String(part.name)] = part
		_homes[String(part.name)] = part.position
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var look: StandardMaterial3D = part.mesh.surface_get_material(i)
			_looks[look.resource_name] = look
			look.set_meta("color", look.albedo_color)
			look.set_meta("glow", look.emission_energy_multiplier)
	# The lower screen is dimmed behind it, for the words.
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.45])
	fade.fill_to = Vector2(0, 1)
	_shade = StandardMaterial3D.new()
	_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade.disable_fog = true
	_shade.albedo_texture = fade
	var behind := MeshInstance3D.new()
	behind.mesh = QuadMesh.new()
	behind.mesh.size = Vector2(40, 4.0)
	behind.mesh.material = _shade
	behind.position = Vector3(0, -2.0, -12.0)
	behind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_camera.add_child(behind)
	var little := Jelly.new(Vector3.ONE * 0.165) # Slock, where a maker's badge would be
	little.wobbles = false
	little.position = Vector3(0, 0.17, 0.15)
	_pad.add_child(little)
	_lamp(_camera, PAD_AT + Vector3(-1.2, 1.4, 2.6), Color(1.0, 0.9, 0.8), 0.85, 6.0)
	_lamp(_camera, PAD_AT + Vector3(2.0, 0.6, 1.2), Color(0.35, 0.6, 1.0), 1.0, 5.0)


## Which way the world's being tilted: the left stick, or where the mouse is. Each axis -1..1.
func _tilt() -> Vector2:
	var stick := Pad.left()
	if stick.length() > TiltRig.STICK_TAKEOVER:
		return stick.limit_length(1.0)
	if _mouse_moved < 0.0:
		return Vector2.ZERO
	var half := get_viewport().get_visible_rect().size * 0.5
	var at := (get_viewport().get_mouse_position() - half) / half
	return Vector2(at.x, -at.y).clamp(-Vector2.ONE, Vector2.ONE) * 0.7


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_moved = clock


func _read_controls(delta: float) -> void:
	connected = Pad.connected()
	var now := {
		"tilt": Pad.left().length() > TiltRig.STICK_TAKEOVER or clock - _mouse_moved < 0.25,
		"brake": Pad.axis(JOY_AXIS_TRIGGER_RIGHT) > TiltRig.BRAKE_DEAD or Input.is_key_pressed(KEY_W),
		"fire": Pad.held(JOY_BUTTON_A),
		"look": Pad.right().length() > TiltRig.PEEK_DEAD,
	}
	for control in now:
		using[control] = move_toward(using.get(control, 0.0), 1.0 if now[control] else 0.0, delta * (12.0 if now[control] else 3.0))


## The model does what the real one's doing.
func _move_controller(delta: float) -> void:
	_lit = move_toward(_lit, 1.0 if connected else 0.0, delta * 3.0)
	var up := 1.0 - pow(1.0 - shown, 3.0)
	_pad.visible = up > 0.0 and not _covered
	_shade.albedo_color = Color(0.004, 0.005, 0.01, 0.86 * up)
	_pad.position = PAD_AT + Vector3(0, -2.2 * (1.0 - up) + 0.025 * sin(clock * 1.3), 0)
	_pad.rotation_degrees = Vector3(14.0 - _lean.y * 7.0, _lean.x * 9.0, -_lean.x * 3.0)

	var left := _tilt()
	var right := Pad.right()
	for stick in [["stick_l", left, JOY_BUTTON_LEFT_STICK], ["stick_r", right, JOY_BUTTON_RIGHT_STICK]]:
		var push: Vector2 = stick[1]
		_parts[stick[0]].rotation_degrees = Vector3(-push.y, push.x, 0) * STICK_LEANS
		_sink(stick[0], Vector3(0, 0, -0.02), _held(stick[2]))
	for button in [["button_a", JOY_BUTTON_A], ["button_b", JOY_BUTTON_B], ["button_x", JOY_BUTTON_X], ["button_y", JOY_BUTTON_Y]]:
		_sink(button[0], Vector3(0, 0, -0.022), _held(button[1]))
	_sink("bumper_l", Vector3(0, -0.02, 0), _held(JOY_BUTTON_LEFT_SHOULDER))
	_sink("bumper_r", Vector3(0, -0.02, 0), _held(JOY_BUTTON_RIGHT_SHOULDER))
	_parts["trigger_l"].rotation.x = -0.6 * Pad.axis(JOY_AXIS_TRIGGER_LEFT)
	_parts["trigger_r"].rotation.x = -0.6 * maxf(Pad.axis(JOY_AXIS_TRIGGER_RIGHT),
		1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	_parts["dpad"].rotation = Vector3(_held(JOY_BUTTON_DPAD_DOWN) - _held(JOY_BUTTON_DPAD_UP),
		_held(JOY_BUTTON_DPAD_RIGHT) - _held(JOY_BUTTON_DPAD_LEFT), 0) * 0.16

	# Dark until there's a real one; then it's lit, and A beats: that's the one to press.
	for name in _looks:
		var look: StandardMaterial3D = _looks[name]
		var color: Color = look.get_meta("color")
		look.albedo_color = Color(color * lerpf(0.42, 1.0, _lit), color.a)
		if look.emission_enabled:
			look.emission_energy_multiplier = look.get_meta("glow") * _lit
	_looks["pad_seam"].emission_energy_multiplier = _looks["pad_seam"].get_meta("glow") * _lit * (1.0 + 0.25 * sin(clock * 2.1))
	_looks["pad_A"].emission_energy_multiplier = _lit * (0.5 + 2.2 * beat())


func _sink(part: String, way: Vector3, held: float) -> void:
	_parts[part].position = _homes[part] + way * held


func _held(button: JoyButton) -> float:
	return 1.0 if Pad.held(button) else 0.0


## The prompt's heartbeat, 0..1.
func beat() -> float:
	return pow(0.5 + 0.5 * cos(clock * TAU * 0.9), 3.0)


## Where a part of the controller is on the screen.
func on_screen(part: String, off := Vector3.ZERO) -> Vector2:
	return _camera.unproject_position(_parts[part].to_global(off))


# ------------------------------------------------------------------ the words

## What the screen says, drawn over it all: sized for a screen 900 px tall, and scaled to this one.
class Words extends Control:
	const AMBER := Color(1.0, 0.7, 0.28)
	const GREEN := Color(0.36, 0.95, 0.35)

	var intro: Intro
	var _bold: Font = load("res://fonts/slock.ttf")
	var _plain: Font
	var _size := Vector2.ZERO     # the screen, in those pixels
	var _best := {}

	func _init(of: Intro) -> void:
		intro = of
		_plain = ThemeDB.fallback_font
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var board := Leaderboard.entries()
		if not board.is_empty():
			_best = board[0]

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var k := size.y / 900.0
		_size = size / k
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * k)
		var up := 1.0 - pow(1.0 - intro.shown, 3.0)
		if up <= 0.0:
			return
		var mid := _size.x * 0.5
		_say(_plain, "A PIXELHACK STUDIOS PRODUCTION  ·  IN ASSOCIATION WITH SCOTT O'NANSKI", Vector2(mid, 48), 15,
			Color(1, 1, 1, 0.6 * up), 0.5)
		if not _best.is_empty():
			_say(_bold, "BEST", Vector2(28, 40), 16, Color(Hud.RED, up))
			_say(_bold, Hud._thousands(int(_best.score)), Vector2(28, 76), 34, Color(Hud.RED, up))

		_prompt(Vector2(mid, 574), up)
		var out := 40.0 * (1.0 - up)
		_label("tilt", intro.on_screen("stick_l") / k, Vector2(mid - 250 - out, 728), "TILT THE WORLD", "Left stick or mouse", 30, up)
		_label("brake", intro.on_screen("trigger_r", Vector3(0.1, 0.16, 0)) / k, Vector2(mid + 250 + out, 664), "BRAKE", "Right trigger or W", 22, up)
		_label("fire", intro.on_screen("button_a", Vector3(0.075, -0.045, 0)) / k, Vector2(mid + 250 + out, 736), "AIM AND FIRE A SLUG", "A or left click", 22, up)
		_label("look", intro.on_screen("stick_r") / k, Vector2(mid + 250 + out, 808), "LOOK AROUND", "Right stick or hold Space", 22, up)

		draw_circle(Vector2(34, 863), 5, GREEN if intro.connected else Color(1, 1, 1, 0.3 * up), true, -1, true)
		_say(_plain, "Controller connected" if intro.connected else "No controller found. Plug one in any time.", Vector2(50, 869), 17,
			Color(1, 1, 1, 0.8 * up))
		var x := _size.x - 28
		for item in [["Quit", "Q", "B", Hud.RED], ["How to play", "H", "Y", AMBER], ["Tutorial", "T", "X", Hud.CYAN]]: # from the right
			x = _choice(item[0], item[1], item[2], item[3], Vector2(x, 869), up) - 14
		_say(_bold, "GOT A RUN CODE?", Vector2(_size.x - 28, 40), 16, Color(Hud.CYAN, up), 1.0)
		_choice("Race the same maze", "C", "LB", Hud.CYAN, Vector2(_size.x - 28, 72), up)

	## Something else you can do from here, its right end at `at`: what, and the key and the controller's button for it.
	## Returns where its left end is.
	func _choice(what: String, key: String, button: String, color: Color, at: Vector2, up: float) -> float:
		var x := at.x
		_say(_plain, what, at, 17, Color(1, 1, 1, 0.8 * up), 1.0)
		x -= _wide(_plain, what, 17) + 22
		_key(key, Vector2(x, at.y - 6), 15, 0.0, up)
		x -= 26
		if intro.connected and button.length() > 1: # a bumper
			x -= 8
			_key(button, Vector2(x, at.y - 6), 15, 0.0, up)
			x -= 26
		elif intro.connected:
			_button(button, Vector2(x, at.y - 6), 13, color, up)
			x -= 26
		return x

	## Press A to play.
	func _prompt(at: Vector2, up: float) -> void:
		var beat := intro.beat()
		var tall := 40.0 * (1.0 + 0.04 * beat)
		var pad := intro.connected
		var before := "PRESS"
		var after := "TO PLAY"
		var gap := 16.0
		var button := 58.0 if pad else _wide(_bold, "ENTER", tall * 0.8) + tall * 0.8
		var wide := _wide(_bold, before, tall) + _wide(_bold, after, tall) + button + gap * 2.0
		var x := at.x - wide * 0.5 - 60.0 * (1.0 - up)
		var base := at.y + 14.0
		_say(_bold, before, Vector2(x, base), tall, Color(1, 1, 1, up))
		x += _wide(_bold, before, tall) + gap
		var middle := Vector2(x + button * 0.5, at.y)
		if pad:
			draw_circle(middle, 29.0 + 7.0 * beat, Color(GREEN, 0.22 * beat * up), true, -1, true)
			_button("A", middle, 27.0, GREEN, up)
		else:
			_key("ENTER", middle, tall * 0.8, beat, up)
		x += button + gap
		_say(_bold, after, Vector2(x, base), tall, Color(1, 1, 1, up))
		_say(_plain, "or press Enter" if pad else "or click", Vector2(at.x, at.y + 50), 17, Color(1, 1, 1, 0.65 * up), 0.5)

	## A controller's button.
	func _button(letter: String, at: Vector2, radius: float, color: Color, up: float) -> void:
		draw_circle(at, radius, Color(color.darkened(0.45), up), true, -1, true)
		draw_arc(at, radius, 0, TAU, 48, Color(color, up), maxf(1.5, radius * 0.09), true)
		_say(_bold, letter, at + Vector2(-0.03, 0.49) * radius, radius * 1.4, Color(1, 1, 1, up), 0.5)

	## A key on the keyboard, its letters `tall`.
	func _key(what: String, at: Vector2, tall: float, bright: float, up: float) -> void:
		var wide := maxf(_wide(_bold, what, tall) + tall, tall * 1.6)
		var cap := StyleBoxFlat.new()
		cap.bg_color = Color(0.1, 0.11, 0.13, up)
		cap.border_color = Color(1, 1, 1, (0.55 + 0.45 * bright) * up)
		cap.set_border_width_all(maxi(1, roundi(tall * 0.06)))
		cap.border_width_bottom = roundi(tall * 0.15)
		cap.set_corner_radius_all(roundi(tall * 0.27))
		draw_style_box(cap, Rect2(at.x - wide * 0.5, at.y - tall * 0.82, wide, tall * 1.7))
		_say(_bold, what, at + Vector2(0, tall * 0.33), tall, Color(1, 1, 1, up), 0.5)

	## A control's label, and the line from it to the part on the model. It lights up while you use it.
	func _label(control: String, from: Vector2, to: Vector2, does: String, how: String, tall: float, up: float) -> void:
		var used: float = intro.using.get(control, 0.0)
		var left := to.x < from.x
		var line := Color(AMBER, up) * Color(1, 1, 1, 0.75 + 0.25 * used)
		var knee := Vector2(to.x + (34 if left else -34), to.y)
		draw_polyline(PackedVector2Array([from, knee, to]), Color(0, 0, 0, 0.55 * up), 4.5 + 1.6 * used, true)
		draw_circle(from, 6.0 + 3.0 * used, Color(0, 0, 0, 0.55 * up), true, -1, true)
		draw_polyline(PackedVector2Array([from, knee, to]), line, 1.8 + 1.6 * used, true)
		draw_circle(from, 4.5 + 3.0 * used, line, true, -1, true)
		var x := to.x + (-12.0 if left else 12.0)
		var side := 1.0 if left else 0.0
		_say(_bold, does, Vector2(x, to.y + tall * 0.26), tall, Color(Color.WHITE.lerp(AMBER, used), up), side)
		_say(_plain, how, Vector2(x, to.y + tall * 0.26 + 23), 16, Color(1, 1, 1, 0.7 * up), side)

	## Text on the baseline at `at`, which is `side` of the way along it (0 its left end, 1 its right).
	func _say(font: Font, what: String, at: Vector2, tall: float, color: Color, side := 0.0) -> void:
		var x := at.x - _wide(font, what, tall) * side
		draw_string(font, Vector2(x + 1.5, at.y + 1.5), what, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall), Color(0, 0, 0, color.a * 0.6))
		draw_string(font, Vector2(x, at.y), what, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall), color)

	func _wide(font: Font, what: String, tall: float) -> float:
		return font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(tall)).x
