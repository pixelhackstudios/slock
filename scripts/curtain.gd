class_name Curtain
extends CanvasLayer
## The dark between the game and the tutorial, which are scenes of their own (main.tscn, tutorial.tscn): close() shuts it and
## changes the scene behind it, and the new scene says open() once there's something to see.

const CLOSE := 0.25               # seconds
const OPEN := 0.45
const DARK := Color(0.015, 0.015, 0.035)

static var _shut: Curtain

var _cloth: ColorRect


func _init() -> void:
	layer = 100 # over everything
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cloth = ColorRect.new()
	_cloth.color = Color(DARK, 0.0)
	_cloth.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cloth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cloth)


## Shut it, `wait` seconds from now, then go to `scene`. (Once: nothing happens if it's already on its way.)
static func close(tree: SceneTree, scene: String, wait := 0.0) -> void:
	if is_instance_valid(_shut):
		return
	_shut = Curtain.new()
	tree.root.add_child(_shut)
	var t := _shut.create_tween()
	t.tween_interval(wait)
	t.tween_property(_shut._cloth, "color:a", 1.0, CLOSE)
	t.tween_callback(tree.change_scene_to_file.bind(scene))


static func open() -> void:
	if not is_instance_valid(_shut):
		return # the first scene of all, or one run on its own
	var t := _shut.create_tween()
	t.tween_interval(0.05) # (the first frame's a long one)
	t.tween_property(_shut._cloth, "color:a", 0.0, OPEN)
	t.tween_callback(_shut.queue_free)
	_shut = null
