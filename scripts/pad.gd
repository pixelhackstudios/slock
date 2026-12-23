class_name Pad
extends Node
## The controller, whichever one that is: the last one touched, whatever slot the system gave it. Everything that reads a
## controller reads it here, straight off the class (Pad.left(), Pad.held(JOY_BUTTON_A)...). Add one to a scene to keep it
## up to date: it follows the player from one controller to another, and says `lost` if the one in use goes away.

signal lost

const NOTICED := 0.5              # a stick or trigger pushed this far counts as being used

static var device := 0
static var using := false         # the last thing touched was a controller, not the mouse or keys: hints go by this


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_connection)
	if not connected():
		_find()


func _input(event: InputEvent) -> void:
	heard(event)


## Something was touched: is it a controller, and which?
static func heard(event: InputEvent) -> void:
	if (event is InputEventJoypadButton and event.pressed) \
			or (event is InputEventJoypadMotion and absf(event.axis_value) > NOTICED):
		device = event.device
		using = true
	elif event is InputEventKey or event is InputEventMouseButton \
			or (event is InputEventMouseMotion and event.screen_relative.length() > 3.0): # (more than a nudged desk)
		using = false


static func connected() -> bool:
	return Input.get_connected_joypads().has(device)


static func axis(which: JoyAxis) -> float:
	return Input.get_joy_axis(device, which)


static func held(button: JoyButton) -> bool:
	return Input.is_joy_button_pressed(device, button)


## The sticks: x right, y up.
static func left() -> Vector2:
	return Vector2(axis(JOY_AXIS_LEFT_X), -axis(JOY_AXIS_LEFT_Y))


static func right() -> Vector2:
	return Vector2(axis(JOY_AXIS_RIGHT_X), -axis(JOY_AXIS_RIGHT_Y))


func _on_connection(which: int, on: bool) -> void:
	if on:
		if not connected():
			device = which
	elif which == device:
		using = false
		_find()
		lost.emit()


func _find() -> void:
	var all := Input.get_connected_joypads()
	device = all[0] if not all.is_empty() else 0


## Moving through a menu with the d-pad or the left stick: one step when it's pushed, and more while it's held. Whatever
## is already being pushed when it starts (you were tilting) doesn't count until it's let go.
class Steps:
	const PUSH := 0.55
	const FIRST := 0.36           # seconds until it starts repeating ...
	const NEXT := 0.085           # ... and between repeats

	var _way := Vector2i.ZERO
	var _wait := INF

	func _init() -> void:
		_way = _pushed()

	## The step to take now, x right and y down (as on the screen), or zero. Call it every frame.
	func step(delta: float) -> Vector2i:
		var way := _pushed()
		if way != _way:
			_way = way
			_wait = FIRST
			return way
		_wait -= delta
		if way == Vector2i.ZERO or _wait > 0.0:
			return Vector2i.ZERO
		_wait += NEXT
		return way

	static func _pushed() -> Vector2i:
		var cross := Vector2i(int(Pad.held(JOY_BUTTON_DPAD_RIGHT)) - int(Pad.held(JOY_BUTTON_DPAD_LEFT)),
			int(Pad.held(JOY_BUTTON_DPAD_DOWN)) - int(Pad.held(JOY_BUTTON_DPAD_UP)))
		var stick := Pad.left()
		if cross == Vector2i.ZERO and stick.length() > PUSH:
			cross = Vector2i(signi(roundi(stick.x * 10.0)), 0) if absf(stick.x) > absf(stick.y) \
				else Vector2i(0, -signi(roundi(stick.y * 10.0)))
		return cross if cross.x == 0 or cross.y == 0 else Vector2i(cross.x, 0)
