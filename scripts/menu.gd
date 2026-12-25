class_name Menu
extends Control
## A few things to choose from, down the screen or side by side, with Slock for a cursor. The d-pad, the left stick, the
## arrow keys and the mouse all move it; A, Enter, Space or a click chooses.

signal chosen(what: String)

const TALL := 32                  # the letters, in pixels
const ROW := 54.0                 # a line's height
const APART := 96.0               # between choices side by side: room for the cursor
const CUBE := 24.0                # the cursor's size

var choices: Array[String] = []
var at := 0
var _across := false
var _fit := 1.0                   # side by side they shrink, if the window's too narrow for them
var _ready_at := 0                # msec: until then it takes no answer
var _font: Font = load("res://fonts/slock.ttf")
var _steps := Pad.Steps.new()
var _cube := Vector2.INF          # where the cursor is ...
var _speed := Vector2.ZERO        # ... and how fast it's going


## `patience`: seconds before it takes an answer, so a button being mashed when it comes up doesn't choose for you.
func _init(what: Array[String], across := false, patience := 0.0) -> void:
	choices = what
	_across = across
	_ready_at = Time.get_ticks_msec() + roundi(patience * 1000.0)
	custom_minimum_size.y = ROW if across else ROW * what.size()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var move := 0
	var choose := false
	if event is InputEventKey:
		if event.keycode in [KEY_DOWN, KEY_RIGHT]:
			move = 1
		elif event.keycode in [KEY_UP, KEY_LEFT]:
			move = -1
		choose = event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not event.echo
	elif event is InputEventJoypadButton:
		choose = event.button_index == JOY_BUTTON_A
	if move != 0 or choose:
		get_viewport().set_input_as_handled() # not the game's as well
	if move != 0:
		_move(move)
	if choose:
		_choose()


## The mouse: a click, or moving over a choice. Only if it did move, and has the menu: the pointer being let go on top of
## the menu (as the game pauses) mustn't move the cursor under a controller's or the keyboard's next press.
func _gui_input(event: InputEvent) -> void:
	var moved: bool = event is InputEventMouseMotion and event.screen_relative != Vector2.ZERO and not Pad.using
	if moved or event is InputEventMouseButton:
		for i in choices.size():
			if _place(i).grow_individual(CUBE * 2.0, 8, 16, 8).has_point(event.position):
				at = i
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					accept_event()
					_choose()
				return


func _move(by: int) -> void:
	at = posmod(at + by, choices.size())


func _choose() -> void:
	if Time.get_ticks_msec() >= _ready_at:
		chosen.emit(choices[at])


func _process(delta: float) -> void:
	if _across:
		_fit = 1.0
		var all := APART * (choices.size() - 1) + CUBE * 5.0
		for k in choices.size():
			all += _wide(k)
		_fit = minf(1.0, size.x / all)
	var step := _steps.step(delta)
	if step != Vector2i.ZERO:
		_move(step.x + step.y)
	var goal := _place(at).position + Vector2(-CUBE * 1.25, _place(at).size.y * 0.5)
	if _cube == Vector2.INF:
		_cube = goal
	_speed += ((goal - _cube) * 900.0 - _speed * 38.0) * minf(delta, 0.02)
	_cube += _speed * minf(delta, 0.02)
	queue_redraw()


## Where a choice's words are.
func _place(i: int) -> Rect2:
	var wide := _wide(i)
	if not _across:
		return Rect2((size.x - wide) * 0.5, ROW * i, wide, ROW)
	var all := APART * _fit * (choices.size() - 1)
	for k in choices.size():
		all += _wide(k)
	var x := (size.x - all) * 0.5
	for k in i:
		x += _wide(k) + APART * _fit
	return Rect2(x, 0, wide, ROW)


func _wide(i: int) -> float:
	return _font.get_string_size(choices[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TALL).x * _fit


func _draw() -> void:
	for i in choices.size():
		var place := _place(i)
		var base := Vector2(place.position.x, place.get_center().y + TALL * 0.35 * _fit)
		draw_set_transform(base, 0.0, Vector2.ONE * _fit)
		draw_string(_font, Vector2(2, 2), choices[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TALL, Color(0, 0, 0, 0.6))
		draw_string(_font, Vector2.ZERO, choices[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TALL, Color.WHITE if i == at else Color(1, 1, 1, 0.5))
	draw_set_transform(Vector2.ZERO)
	# Slock, drawn out the way it's going.
	var pull := (_speed / 2600.0).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)).abs()
	var box := Vector2(CUBE * (1.0 + pull.x - pull.y * 0.5), CUBE * (1.0 + pull.y - pull.x * 0.5))
	var jelly := StyleBoxFlat.new()
	jelly.bg_color = Color(0.95, 0.08, 0.1)
	jelly.border_color = Color(1.0, 0.42, 0.4)
	jelly.set_border_width_all(2)
	jelly.set_corner_radius_all(6)
	jelly.shadow_color = Color(1.0, 0.1, 0.1, 0.4)
	jelly.shadow_size = 9
	draw_style_box(jelly, Rect2(_cube - box * 0.5, box))
	draw_circle(_cube + Vector2(box.x * 0.2, -box.y * 0.22), 2.4, Color(1, 1, 1, 0.9), true, -1, true)
