class_name Vent
extends Node3D
## A floor vent in a mini maze: shut, its louvres are as good as floor; its lights flash red for a moment, and then they
## drop open for a while, over an air shaft with a fan in it. It keeps going round, starting `late` seconds in. A broken
## one has lost its louvres, so it's always open. (The floor Slock slides on is the course's: it takes it away when this
## opens.)

const SHUT := 1.8                 # seconds it's shut (less, the more of a hurry it's in) ...
const WARNS := 0.7                # ... of flashing ...
const OPEN := 1.3                 # ... and open
const SWING := 0.14               # how long its louvres take to swing
const DROOP := 86.0               # how far they do, degrees
const SPIN := 5.0                 # its fan, radians/s ...
const SPIN_OPEN := 16.0           # ... and open
const STILL := Color(2.0, 0.95, 0.3)
const DANGER := Color(3.6, 0.14, 0.07)

static var _looks: Array[StandardMaterial3D] = [] # its lights: as usual, and red
static var _blow: ShaderMaterial

var tile: Vector2i                # (col, row) in its course
var broken := false
var open := false
var _late := 0.0
var _shut := SHUT
var _leaves: Array[Node3D] = []
var _lights: MeshInstance3D
var _fan: Node3D
var _air: MeshInstance3D


func _init(at: Vector2i, late: float, never_shuts: bool, hurry := 1.0) -> void:
	tile = at
	broken = never_shuts
	_late = late
	_shut = SHUT / hurry


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _looks.is_empty():
		_looks = [TrackLook.plain(STILL), TrackLook.plain(DANGER)]
		_blow = ShaderMaterial.new()
		_blow.shader = load("res://scripts/vent_air.gdshader")
	var model := Section.model("vent", false)
	add_child(model)
	_lights = model.find_child("glow")
	_fan = model.find_child("fan")
	_leaves = [model.find_child("leaf_l"), model.find_child("leaf_r")]
	for leaf in _leaves:
		leaf.visible = not broken
	_air = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.42
	tube.bottom_radius = 0.34
	tube.height = 1.9
	tube.radial_segments = 20
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	_air.mesh = tube
	_air.position.y = 0.6
	_air.material_override = _blow
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_air)
	open = broken
	_show_as(broken)


func _show_as(red: bool) -> void:
	_lights.material_override = _looks[int(red)]
	_air.visible = open


## Every physics frame. Returns whether it has just opened or shut.
func tick(now: float, delta: float) -> bool:
	_fan.rotate_y((SPIN_OPEN if open else SPIN) * delta)
	if broken:
		return false
	var t := fposmod(now + _late, _shut + WARNS + OPEN)
	var was := open
	open = t >= _shut + WARNS
	_show_as(open or (t >= _shut and fmod(t - _shut, 0.175) < 0.0875))
	if open == was:
		return false
	var swing := create_tween().set_parallel()
	for i in 2:
		swing.tween_property(_leaves[i], "rotation:z", deg_to_rad(DROOP * (-1.0 if i == 0 else 1.0)) if open else 0.0, SWING)
	return true
