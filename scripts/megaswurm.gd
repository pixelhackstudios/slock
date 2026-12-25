class_name Megaswurm
extends Node3D
## The giant swurm that chases Slock along the track (chase.gd), eating it. The same jelly blocks as the little
## ones, three tiles across, with eyes and a great many teeth. It goes wherever the track goes, round the loops and all:
## place() puts it with its mouth so far along.

const SIZE := 3.3                 # its head's, and its first segment's a bit less ...
const SEGMENTS := 15
const TAPER := 0.945              # ... and so on down its length
const GAP := 0.12
const JAW := 0.36                 # how much of its head is the bottom jaw
const TEETH := 6
const STRETCH := 5.0              # how many segments a lunge pulls after it
const EYE := Color(2.6, 2.0, 0.25)
const MOUTH := Color(0.22, 0.0, 0.03)

var scared := false
var reach := Vector3.ZERO         # how far off the track it's stretching, to get him
var _reached := Vector3.ZERO
var _head: Node3D
var _jaw: Node3D                  # hinged at the back
var _skin: Array[Jelly] = []
var _body: Array[Node3D] = []
var _back: Array[float] = []      # how far behind its mouth each segment is
var _brows: Array[Node3D] = []
var _eyes: StandardMaterial3D
var _lamp: OmniLight3D
var _gape := 0.0
var _shown := [Color.BLACK]


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_head = Node3D.new()
	add_child(_head)
	var top := SIZE * (1.0 - JAW)
	_block(_head, Vector3(SIZE, top, SIZE), Vector3(0, SIZE * JAW + top * 0.5, 0))
	_box(_head, Vector3(SIZE * 0.84, 0.3, SIZE * 0.9), Vector3(0, SIZE * JAW + 0.1, -0.05), TrackLook.plain(MOUTH))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, SIZE * JAW, SIZE * 0.5)
	_head.add_child(_jaw)
	_block(_jaw, Vector3(SIZE * 0.96, SIZE * JAW, SIZE * 0.96), Vector3(0, -SIZE * JAW * 0.5, -SIZE * 0.5))
	_box(_jaw, Vector3(SIZE * 0.8, 0.2, SIZE * 0.86), Vector3(0, -0.02, -SIZE * 0.52), TrackLook.plain(MOUTH * 1.6))
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.93, 0.85)
	white.emission_enabled = true
	white.emission = Color(0.4, 0.4, 0.36)
	for i in TEETH:
		var across := (float(i) / (TEETH - 1) - 0.5) * SIZE * 0.84
		_tooth(_head, Vector3(across, SIZE * JAW - 0.1, -SIZE * 0.47), 0.62 if i % 2 == 0 else 0.46, true, white)
		_tooth(_jaw, Vector3(across + 0.16 if i < TEETH - 1 else across - 0.1, 0.1, -SIZE * 0.93), 0.5 if i % 2 == 1 else 0.38, false, white)
	for side: float in [-1.0, 1.0]:
		for k in 3: # and down the sides
			_tooth(_head, Vector3(SIZE * 0.45 * side, SIZE * JAW - 0.08, -SIZE * (0.3 - k * 0.22)), 0.42, true, white)
	_eyes = TrackLook.plain(EYE)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.09, 0.01)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(SIZE * 0.24 * side, SIZE * 0.8, -SIZE * 0.5)
		_box(_head, Vector3(0.86, 0.74, 0.3), at, _eyes)
		_box(_head, Vector3(0.26, 0.42, 0.1), at + Vector3(-0.12 * side, -0.08, -0.18), TrackLook.plain(Color.BLACK))
		var brow := _box(_head, Vector3(1.15, 0.3, 0.5), at + Vector3(0, 0.44, -0.1), dark)
		_brows.append(brow)
	var size := SIZE
	var behind := SIZE * 0.5
	for i in SEGMENTS:
		size *= TAPER
		behind += size * 0.5 + GAP
		_back.append(behind + SIZE * 0.5)
		behind += size * 0.5
		var holder := Node3D.new()
		add_child(holder)
		_block(holder, Vector3.ONE * size, Vector3(0, size * 0.5, 0))
		_body.append(holder)
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 15.0
	_lamp.light_energy = 5.0
	_lamp.position = Vector3(0, SIZE * 0.8, -SIZE * 0.9)
	_head.add_child(_lamp)


func _block(on: Node3D, size: Vector3, at: Vector3) -> void:
	var jelly := Jelly.new(size, Jelly.Look.SWURM)
	jelly.position = at
	on.add_child(jelly)
	_skin.append(jelly)


func _box(on: Node3D, size: Vector3, at: Vector3, look: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.mesh.size = size
	mi.material_override = look
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(mi)
	return mi


func _tooth(on: Node3D, at: Vector3, long: float, down: bool, look: Material) -> void:
	var mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.24
	cone.bottom_radius = 0.02
	cone.height = long
	cone.radial_segments = 4
	cone.rings = 1
	mi.mesh = cone
	mi.material_override = look
	mi.position = at + Vector3.UP * long * (-0.5 if down else 0.5)
	if not down:
		mi.rotation.x = PI
	on.add_child(mi)


## Its mouth `s` along: `route` says where on the track that is (the floor there, facing on along it). `hungry` is 0..1:
## how near it is to getting him, and `now` keeps it moving.
func place(route: Callable, s: float, hungry: float, now: float) -> void:
	var look: Array = Swurm.SCARED if scared else Swurm.GREEN
	if look != _shown:
		_shown = look
		for block in _skin:
			block.set_colors(look[0], look[1])
		_lamp.light_color = Color(0.3, 0.45, 1.0) if scared else Color(0.45, 1.0, 0.25)
		_eyes.albedo_color = Color(1.6, 1.7, 2.0) if scared else EYE
	for i in 2: # cross; or, seeing blue, not so sure
		_brows[i].rotation.z = (0.42 if i == 0 else -0.42) * (-0.8 if scared else 1.0)
	var chew := absf(sin(now * (5.0 if scared else 7.5)))
	_gape = lerpf(_gape, 0.12 if scared else lerpf(0.1 + 0.5 * chew, 0.95 + 0.12 * chew, hungry), 0.3)
	_jaw.rotation.x = -_gape * 0.75
	_head.transform = _on(route.call(s - SIZE * 0.5), now, 0.0)
	_head.rotate_object_local(Vector3.RIGHT, _gape * 0.28)
	_reached = _reached.lerp(reach, 0.35)
	_head.position += _reached
	for i in SEGMENTS:
		_body[i].transform = _on(route.call(s - _back[i]), now, i + 1.0)
		_body[i].position += _reached * maxf(0.0, 1.0 - (i + 1) / STRETCH)


## A bit of a wriggle, down its length.
func _on(at: Transform3D, now: float, i: float) -> Transform3D:
	var sway := sin(now * 6.0 - i * 0.75)
	return at * Transform3D(Basis(Vector3.UP, sway * 0.09), Vector3(sway * 0.22, absf(sin(now * 9.0 - i * 0.6)) * 0.16, 0))


## Lunge at him, off the track, until `reach` is put back.
func lunge(at: Vector3) -> void:
	reach = at - mouth()


## Shut its mouth, now.
func gulp() -> void:
	_gape = 0.0


func mouth() -> Vector3:
	return _head.global_position + _head.global_basis.y * SIZE * 0.4
