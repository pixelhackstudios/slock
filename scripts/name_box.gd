class_name NameBox
extends LineEdit
## Where you put your name on the leaderboard. Type it, or spell it out with a controller, as on an arcade machine: up and
## down turn the letter you're on, left and right move along (right, off the end, starts a new one), B rubs it out, and A
## or Start is done. It takes run codes the same way (run_code.gd), and there you can back out: Esc, or B once it's empty.

signal done
signal left

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.! "
const LONGEST := 12
const TALL := 46
const AMBER := Color(1.0, 0.7, 0.28)

var letters := LETTERS
var longest := LONGEST
var can_leave := false
var _spelling := Pad.using        # with a controller, not typing
var _given := ""                  # the name it started with
var _at := 0                      # the letter a controller is on
var _steps := Pad.Steps.new()
var _ready_at := 0                # msec: until then A does nothing (you may have been firing slugs)
var _wheel := Control.new()       # what's drawn over the letters


func _init(last: String, patience: float) -> void:
	text = last
	_given = last
	max_length = LONGEST
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	select_all_on_focus = true
	context_menu_enabled = false
	_ready_at = Time.get_ticks_msec() + roundi(patience * 1000.0)
	add_theme_font_override("font", load("res://fonts/slock.ttf"))
	add_theme_font_size_override("font_size", TALL)
	add_theme_constant_override("minimum_character_width", 1)
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0.35)
	line.border_color = Color(1, 1, 1, 0.5)
	line.border_width_bottom = 3
	for part in ["normal", "focus"]:
		add_theme_stylebox_override(part, line)
	text_submitted.connect(func(_t): done.emit())
	_at = maxi(0, last.length() - 1)
	_wheel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel.draw.connect(_draw_wheel)
	add_child(_wheel)


func _ready() -> void:
	grab_focus.call_deferred()
	edit.call_deferred()


## For a run code, not a name.
func take_code() -> void:
	letters = RunCode.SIGNS
	longest = RunCode.LENGTH
	max_length = 0 # (one that's pasted may have spaces round it)
	can_leave = true


## A controller's buttons, before anything else on the screen gets them.
func _input(event: InputEvent) -> void:
	if can_leave and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		left.emit()
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		if _spelling and event is InputEventKey and event.pressed: # over to the keyboard: type over the name that was
			_spelling = false                                      # there, or carry on the one being spelled
			caret_column = text.length()
			if text == _given:
				select_all()
		return
	Pad.heard(event)
	_spelling = _spelling or Pad.using
	get_viewport().set_input_as_handled()
	if not event is InputEventJoypadButton or not event.pressed:
		return
	if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
		if Time.get_ticks_msec() >= _ready_at:
			done.emit()
	elif event.button_index == JOY_BUTTON_B and text != "":
		_at = clampi(_at, 0, text.length() - 1)
		text = text.erase(_at)
		_at = maxi(0, _at - 1)
	elif event.button_index == JOY_BUTTON_B and can_leave:
		left.emit()


func _process(delta: float) -> void:
	var step := _steps.step(delta)
	if step != Vector2i.ZERO:
		_at = clampi(_at, 0, maxi(0, text.length() - 1))
		if step.y != 0:
			_turn(step.y)
		elif text != "":
			_at = maxi(0, _at + step.x)
			if _at >= text.length():
				if text.length() < longest:
					text += "A"
				_at = text.length() - 1
	if _spelling:
		deselect()
	add_theme_color_override("caret_color", Color.TRANSPARENT if _spelling else Color.WHITE)
	_wheel.queue_redraw()


## Turn the letter it's on, `by` along the wheel.
func _turn(by: int) -> void:
	if text == "":
		text = "A"
		return
	var now := letters.find(text[_at].to_upper())
	var next := letters[posmod(now + by, letters.length())] if now >= 0 else "A"
	text = text.substr(0, _at) + next + text.substr(_at + 1)


## With a controller: the letter it's on, lit, and the ones before and after it on the wheel, above and below.
func _draw_wheel() -> void:
	if not _spelling:
		return
	var font := get_theme_font("font")
	var all := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TALL).x
	var before := font.get_string_size(text.substr(0, _at), HORIZONTAL_ALIGNMENT_LEFT, -1, TALL).x
	var letter := text[_at] if _at < text.length() else "A"
	var wide := maxf(16.0, font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, TALL).x)
	var middle := (size.x - all) * 0.5 + before + wide * 0.5
	if text == "":
		middle = size.x * 0.5
	_wheel.draw_rect(Rect2(middle - wide * 0.5, size.y - 5, wide, 5), AMBER)
	var now := letters.find(letter.to_upper())
	for side in [-1, 1]:
		var edge := 0.0 if side < 0 else size.y
		var tip := Vector2(middle, edge + side * 14.0)
		_wheel.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-8, -side * 9.0), tip + Vector2(8, -side * 9.0)]), AMBER)
		var next := letters[posmod(now + side, letters.length())] if now >= 0 else "A"
		var w := font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		_wheel.draw_string(font, Vector2(middle - w * 0.5, edge + (-22.0 if side < 0 else 42.0)), next, HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			Color(1, 1, 1, 0.55))
