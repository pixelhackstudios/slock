class_name Hud
extends CanvasLayer
## The on-screen display: score and lives (top left), remaining time (top centre, blinking red under 10 s; in a chase, how
## far off the giant swurm is), height,
## pellets left and block size (top right), the power and steel countdowns, the slug count and the
## green flash when a swurm steals time; and the welcome, title, pause and game-over screens, with the leaderboard. It
## keeps running while the game is paused.

signal name_submitted(name: String)
signal code_entered(text: String)  # a run code, as it was typed, or "" for never mind
signal chosen(what: String)        # from a menu: one of PAUSED or OVER, STAY, or one of the tutorial's

const PAUSED: Array[String] = ["RESUME", "RESTART", "QUIT"]
const OVER: Array[String] = ["NEW MAZE", "SAME MAZE", "ENTER CODE", "SAVE PICTURE", "QUIT"]

const RED := Color(1.0, 0.25, 0.33)
const CYAN := Color(0.35, 0.75, 1.0)
const POWER_BLUE := Color(0.45, 0.6, 1.0)
const PELLET_CREAM := Color(1.0, 0.92, 0.7)
const SWURM_GREEN := Color(0.55, 1.0, 0.35)
const BOARD_WIDTH := 460.0
const ITEM_WIDTH := 330.0         # the welcome screen: one model and its words ...
const MODEL_PX := 76.0            # ... the model's little window ...
const ITEM_GAP := 18.0            # ... and the space between items
const OVER_TALL := 620.0          # the game-over screen's height
const PATIENCE := 0.7             # seconds the game-over screen ignores A: you may have been firing slugs

var _font: Font                    # Slock's own typeface: headings and numbers
var _status: Control               # the in-game numbers (hidden on the title screen)
var _score: Label
var _time: Label
var _over_time: Label              # what the big number in the middle is
var _pellets: Label
var _height: Label
var _block: Label
var _slugs: Label
var _lives: Label
var _steel: Label
var _power: Label
var _flash: ColorRect
var _screen: Control               # the pause, title or game-over screen, rebuilt each time it's shown
var _name_box: NameBox
var _note: Label                   # under the game-over screen's choices
var _hint: Label                   # what the buttons do on this screen ...
var _hints: Array[String] = []     # ... with the mouse and keys, and with a controller
var _help: Label                   # the controls line along the bottom, for the mouse or the controller


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = load("res://fonts/slock.ttf")

	_flash = ColorRect.new()
	_flash.color = Color(0.4, 1.0, 0.2, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	_status = _full_rect(self)
	_label(_status, "SCORE", 18, RED, HORIZONTAL_ALIGNMENT_LEFT, 20)
	_score = _label(_status, "0", 52, RED, HORIZONTAL_ALIGNMENT_LEFT, 40)
	_lives = _label(_status, "", 18, RED, HORIZONTAL_ALIGNMENT_LEFT, 112)
	_over_time = _label(_status, "", 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20)
	_time = _label(_status, "", 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 40)
	_label(_status, "HEIGHT", 18, CYAN, HORIZONTAL_ALIGNMENT_RIGHT, 20)
	_height = _label(_status, "0", 52, CYAN, HORIZONTAL_ALIGNMENT_RIGHT, 40)
	_pellets = _label(_status, "", 18, PELLET_CREAM, HORIZONTAL_ALIGNMENT_RIGHT, 112)
	_block = _label(_status, "", 18, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, 140)
	_power = _label(_status, "", 18, POWER_BLUE, HORIZONTAL_ALIGNMENT_CENTER, 112)
	_steel = _label(_status, "", 18, Color(0.85, 0.88, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 140)
	_slugs = _label(_status, "", 18, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, 168)
	_help = _label(_status, "", 16, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0)
	_help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_help.offset_top = -36
	_help.add_theme_color_override("font_shadow_color", Color.TRANSPARENT) # small faded text reads doubled with one

	_screen = _full_rect(self)


func _h() -> float:
	return get_viewport().get_visible_rect().size.y


## Refresh the numbers (every frame).
func show_status(score: int, time_left: float, pellets_left: int, power_left: float, height: int, block: int) -> void:
	_height.text = str(height)
	_block.text = "BLOCK  %d" % block
	_score.text = _thousands(score)
	_over_time.text = "REMAINING TIME"
	_time.text = str(ceili(maxf(0.0, time_left)))
	var blink := time_left < 10.0 and fmod(_real_time(), 0.5) < 0.25
	_time.add_theme_color_override("font_color", RED if blink else Color.WHITE)
	_pellets.text = "PELLETS LEFT  %d" % pellets_left if pellets_left > 0 else "GATE OPEN"
	_power.text = "POWER  %.1f" % power_left if power_left > 0.0 else ""


## In a chase (after show_status), how far behind him the giant swurm is goes where the time was, which has stopped. `near`
## is how worrying that is, 0..1, and `biting` that it's Slock's turn.
func show_chase(behind: int, near: float, biting: bool, time_left: float) -> void:
	_over_time.text = "BITE IT!" if biting else "MEGASWURM"
	_time.text = "%d M" % behind
	_time.add_theme_color_override("font_color", POWER_BLUE if biting else SWURM_GREEN.lerp(RED, near))
	_pellets.text = "CLOCK STOPPED AT %d" % ceili(maxf(0.0, time_left))


## The slug count or the aiming hint, and the controls line: for the controller if `pad` (it was used last), else
## the mouse. On a chase's rides he `can` only carry them.
func show_slugs(count: int, aiming: bool, pad: bool, can := true) -> void:
	if not can:
		_slugs.text = "SLUGS x%d" % count
	elif aiming:
		var how := "A FIRES, B CANCELS" if pad else "LEFT CLICK FIRES, RIGHT CLICK CANCELS"
		_slugs.text = "AIMING — TILT TO PICK, " + how
	elif count > 0:
		_slugs.text = "SLUGS x%d — %s TO AIM" % [count, "A" if pad else "CLICK"]
	else:
		_slugs.text = "NO SLUGS"
	_help.text = "Left stick: tilt    RT: brake    Right stick: look    Start: pause" if pad \
		else "Mouse: tilt    W: brake    Space: look    Esc: pause    R: restart"


## Lives left (under the score).
func show_lives(count: int) -> void:
	_lives.text = "LIVES x%d" % count


## Slock of Steel's countdown.
func show_steel(left: float) -> void:
	_steel.text = "STEEL  %.1f" % left if left > 0.0 else ""


## The screen flashes green (a swurm stole time).
func flash() -> void:
	_flash.color.a = 0.25


# ------------------------------------------------------------------ screens

## Back to the game: no screen over it.
func hide_screen() -> void:
	_clear_screen()
	_status.visible = true


## Paused; `why` is a line under it, if it wasn't the player's idea. The tutorial has choices of its own, and no code.
func show_pause(why := "", choices := PAUSED, code := "") -> void:
	_clear_screen()
	_dim(0.6)
	var tall := 136 + Menu.ROW * choices.size() + 26 + 40
	var y := minf(_h() * 0.28, _h() - tall - (40 if code != "" else 0))
	_label(_screen, "PAUSED", 72, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, y)
	_label(_screen, why, 18, PELLET_CREAM, HORIZONTAL_ALIGNMENT_CENTER, y + 92)
	_menu(choices, y + 136)
	_how(y + tall - 40, "Esc: resume    R: restart    Q: quit", "A: choose    B: resume")
	if code != "":
		_label(_screen, "RUN CODE   " + code, 18, CYAN, HORIZONTAL_ALIGNMENT_CENTER, y + tall - 4)


## Over the title screen: leaving?
func show_quit() -> void:
	_clear_screen()
	_dim(0.78)
	var y := _h() * 0.36
	_label(_screen, "QUIT SLOCK?", 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, y)
	_menu(["STAY", "QUIT"], y + 96, true)


## The title screen, or a lesson: nothing of the HUD's (it's all in intro.gd, or lesson.gd).
func show_title() -> void:
	_clear_screen()
	_status.visible = false


## The welcome screen: what Slock is and what everything in it does, each next to its model, turning. From the title
## screen, with Y or H.
func show_welcome() -> void:
	_clear_screen()
	_status.visible = false
	_dim(0.78)
	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_theme_constant_override("separation", 8)
	page.modulate.a = 0.0 # until it's been fitted to the screen (see _fit)
	_centre(page, 0, ITEM_WIDTH * 3 + ITEM_GAP * 2, 0)
	for line in [["WELCOME TO", 18, Color.WHITE], ["SLOCK", 72, RED]]:
		var l := _text(line[0], line[1], line[2], true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(l)
	for part in _welcome_parts():
		var heading := _text(part[0], 18, CYAN, true)
		var note := _text(part[1], 14, Color(1, 1, 1, 0.7), false)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_theme_constant_override("separation", 14)
		top.add_child(heading)
		top.add_child(note)
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		page.add_child(gap)
		page.add_child(top)
		var items: Array = part[2]
		var grid := GridContainer.new()
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.columns = 3 if items.size() > 1 else 1
		grid.add_theme_constant_override("h_separation", ITEM_GAP)
		grid.add_theme_constant_override("v_separation", 8)
		var width := ITEM_WIDTH if items.size() > 1 else ITEM_WIDTH * 3 + ITEM_GAP * 2
		for item in items:
			grid.add_child(_welcome_item(_welcome_model(item[0]), item[1], item[2], width))
		page.add_child(grid)
	var go := _text("A, ENTER or CLICK to play   ·   B or ESC to go back", 18, Color.WHITE, true)
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	page.add_child(gap)
	page.add_child(go)
	_fit(page)


## The welcome screen's parts: [heading, note, [[model, name, what it does], ...]], with the game's own numbers.
static func _welcome_parts() -> Array:
	return [
		["THE GOAL", "climb forever", [
			["slock", "TILT THE BOARD", "Push the left stick or move the mouse, and Slock slides downhill."],
			["gate", "OPEN THE GATE", "Eat every blue pellet to open it. Go through to climb to the next floor."],
			["key", "OR FIND THE KEY", "It's in the side room, and opens the gate, pellets or not."]]],
		["TIME", "you start with %d seconds; when they run out, the run is over" % Main.START_TIME, [
			["pellet", "PELLETS", "+%d second each, and points." % Main.PELLET_TIME],
			["gold", "GOLD PELLETS", "+%d seconds each, in the side rooms." % Main.GOLD_TIME],
			["clock", "CLOCK", "+%d seconds, in the side room." % Main.CLOCK_TIME]]],
		["DANGER", "and how to fight back", [
			["swurm", "SWURMS", "They crawl out of the pen one by one. A touch takes a third of your time."],
			["power", "POWER PELLET", "+%d seconds. For %d seconds swurms turn blue: eat them for time back." % [
				Main.POWER_TIME, Main.POWER_DURATION]],
			["life", "LIVES", "A pit or an edge costs a life. You have %d; a little red Slock is one more." % \
				Main.START_LIVES]]],
		["POWERUPS", "they float in every section, and come back %d seconds after you take one" % \
				Section.POWERUP_RESPAWN, [
			["steel", "SLOCK OF STEEL", "For %d seconds, push into inner walls and swurms to smash them." % \
				Main.STEEL_DURATION],
			["clear_dots", "CLEAR THE DOTS", "A quarter of the blue pellets left vanish."],
			["close_traps", "CLOSE THE TRAPS", "Fills every pit and walls up the open edges."],
			["slug_pack", "SLUG PACK", "+%d slugs." % Main.SLUG_PACK],
			["extra_slug", "BIG SLUG", "+1 slug."]]],
		["SLUGS", "every gate gives you more", [
			["slug", "AIM AND FIRE", "Left click (A) to aim (the game waits), tilt to pick a way, left click (A) to " +
				"fire, right click (B) to cancel. A slug kills the first swurm or breaks the first inner wall in its " +
				"way."]]],
	]


## One welcome item: the model turning in its window, its name, and what it does.
func _welcome_item(model: Node3D, name: String, about: String, width: float) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.x = width
	row.add_child(_model_view(model))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	words.add_child(_text(name, 16, Color.WHITE, true))
	var text := _text(about, 14, Color(1, 1, 1, 0.78), false)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = width - MODEL_PX - 12
	words.add_child(text)
	row.add_child(words)
	return row


## The welcome screen's models, as the game draws them: the model files, Slock's jelly, the orbs, and a swurm.
static func _welcome_model(name: String) -> Node3D:
	match name:
		"slock", "life":
			var jelly := Jelly.new(Vector3(1.0, Slock.HEIGHT_RATIO, 1.0))
			jelly.wobbles = false
			return jelly
		"pellet", "gold", "power":
			var look: Array = Section.ORB_LOOKS[{"pellet": Section.Eaten.PELLET, "gold": Section.Eaten.GOLD,
				"power": Section.Eaten.POWER}[name]]
			var orb := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = look[0]
			sphere.height = look[0] * 2.0
			sphere.material = Section.orb_look(look[3])
			orb.mesh = sphere
			return orb
		"swurm":
			# The head and its five segments in a train behind it, each 20% smaller (see swurm.gd).
			var swurm := Node3D.new()
			var size := 1.0
			var at := 0.0
			for s in [1.0] + Swurm.SEGMENT_SCALE:
				var block := Jelly.new(Vector3.ONE * s, Jelly.Look.SWURM)
				block.set_colors(Swurm.GREEN[0], Swurm.GREEN[1])
				if s < 1.0:
					at += (size + s) * 0.5 + Swurm.SEGMENT_GAP
				block.position = Vector3(0, s * 0.5, at)
				size = s
				swurm.add_child(block)
			return swurm
	return Section.model(name)


## A little 3D window of its own with `model` turning in the middle, lit like the game and framed to fit.
func _model_view(model: Node3D) -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = Vector2(MODEL_PX, MODEL_PX)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	box.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Night.environment(false)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR # see-through: the screen shows behind
	view.add_child(env)
	view.add_child(Night.sunlight())
	var bounds := _bounds(model)
	model.position -= bounds.get_center()
	var turntable := _Turntable.new()
	turntable.add_child(model)
	view.add_child(turntable)
	var camera := Camera3D.new()
	camera.fov = 30.0
	var radius := maxf(0.05, bounds.size.length() * 0.5) # the model's bounding sphere: it fits at every turn
	var from := Vector3(0, sin(deg_to_rad(25.0)), cos(deg_to_rad(25.0))) * radius / sin(deg_to_rad(camera.fov * 0.5))
	camera.transform = Transform3D(Basis.looking_at(-from), from)
	view.add_child(camera)
	return box


## Everything `root` draws, as a box in its parent's space (before it's in the scene).
static func _bounds(root: Node3D) -> AABB:
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var box := AABB()
	for i in meshes.size():
		var mi: MeshInstance3D = meshes[i]
		var to_root := Transform3D.IDENTITY
		var n: Node = mi
		while n != root:
			to_root = (n as Node3D).transform * to_root
			n = n.get_parent()
		var b := to_root * mi.get_aabb()
		box = b if i == 0 else box.merge(b)
	return root.transform * box


## Scale `page` down if it's taller than the screen and centre it, once its height is known (the frame after it's
## built: the wrapped words need their widths first).
func _fit(page: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(page):
		return
	var h := _h()
	var size := page.get_combined_minimum_size()
	var fit := minf(1.0, (h - 40.0) / size.y)
	page.pivot_offset = Vector2(size.x * 0.5, 0)
	page.scale = Vector2.ONE * fit
	page.offset_top = (h - size.y * fit) * 0.5
	page.offset_bottom = page.offset_top + size.y
	page.modulate.a = 1.0


## Turns what's on it, slowly (the welcome screen's models).
class _Turntable extends Node3D:
	func _process(delta: float) -> void:
		rotation.y += delta * 1.1


## Somebody's run code, to race the same maze. `wrong` is what was put in before, if it wasn't one.
func show_code(wrong := "") -> void:
	_clear_screen()
	_status.visible = false
	_dim(0.78)
	var y := _h() * 0.24
	_label(_screen, "RACE THE SAME MAZE", 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, y)
	_label(_screen, "That isn't a run code: check it and try again" if wrong != "" else "Enter the code from somebody's run",
		18, RED if wrong != "" else CYAN, HORIZONTAL_ALIGNMENT_CENTER, y + 80)
	_name_box = NameBox.new(wrong, PATIENCE if wrong != "" else 0.0)
	_name_box.take_code()
	_name_box.done.connect(func(): code_entered.emit(_name_box.text))
	_name_box.left.connect(func(): code_entered.emit(""))
	_centre(_name_box, y + 160, 380, 68)
	var x := 0
	for button in [["Race", func(): code_entered.emit(_name_box.text)], ["Back", func(): code_entered.emit("")]]:
		var b := _button(button[0], y + 296, 140)
		b.focus_mode = Control.FOCUS_NONE
		b.offset_left += x * 160 - 80
		b.offset_right += x * 160 - 80
		b.pressed.connect(button[1])
		x += 1
	_how(y + 366, "Type or paste it, then Enter    Esc: back",
		"Up and down: letter    Left and right: move    B: delete, or back    A: race")


## The end of a run that's a new high score: why it ended, its numbers, and the name box.
func show_name(reason: String, summary: String) -> void:
	_clear_screen()
	_dim(0.6)
	var y := _h() * 0.14
	_label(_screen, reason, 52, RED, HORIZONTAL_ALIGNMENT_CENTER, y)
	_label(_screen, summary, 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, y + 76)
	y += 130
	_label(_screen, "NEW HIGH SCORE — enter your name", 18, CYAN, HORIZONTAL_ALIGNMENT_CENTER, y)
	_name_box = NameBox.new(Leaderboard.last_name(), PATIENCE)
	_name_box.done.connect(_submit_name)
	_centre(_name_box, y + 80, 480, 68)
	var submit := _button("Done", y + 216, 140)
	submit.focus_mode = Control.FOCUS_NONE
	submit.pressed.connect(_submit_name)
	_how(y + 280, "Type your name, then Enter", "Up and down: letter    Left and right: move    B: delete    A: done")


## The end of a run, once any name's in: why it ended, its numbers, the code for its maze, the board with row `rank` lit,
## and what next. `again`: it was a maze you'd asked for, so having another go at it comes first.
func show_game_over(reason: String, summary: String, code: String, rank: int, again: bool) -> void:
	_clear_screen()
	_dim(0.6)
	var y := clampf(_h() - OVER_TALL, 8.0, _h() * 0.12)
	_label(_screen, reason, 52, RED, HORIZONTAL_ALIGNMENT_CENTER, y)
	_label(_screen, summary, 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, y + 76)
	_label(_screen, "RUN CODE   " + code, 30, CYAN, HORIZONTAL_ALIGNMENT_CENTER, y + 112)
	_label(_screen, "You placed #%d!" % rank if rank > 0 else "Anyone who enters it gets the same maze", 18,
		RED if rank > 0 else Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, y + 154, false)
	_board(y + 192, rank)
	y += 192 + 36 + Leaderboard.MAX * 28 + 14
	var choices := OVER.duplicate()
	if again:
		choices.erase("SAME MAZE")
		choices.push_front("SAME MAZE")
	_menu(choices, y, true, PATIENCE)
	_note = _label(_screen, "", 18, PELLET_CREAM, HORIZONTAL_ALIGNMENT_CENTER, y + 60, false)


## A line under the game-over screen's choices.
func show_note(what: String) -> void:
	if is_instance_valid(_note):
		_note.text = what


## Things to choose from, `top` pixels down: what's chosen goes out as `chosen`.
func _menu(choices: Array[String], top: float, across := false, patience := 0.0) -> void:
	var menu := Menu.new(choices, across, patience)
	menu.chosen.connect(func(what: String): chosen.emit(what))
	_centre(menu, top, get_viewport().get_visible_rect().size.x - 40.0 if across else 640.0, menu.custom_minimum_size.y)


## A line saying what the buttons do: the mouse and keys' or the controller's, whichever was touched last.
func _how(top: float, keys: String, pad: String) -> void:
	_hint = _label(_screen, "", 16, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, top, false)
	_hints = [keys, pad]


func _submit_name() -> void:
	var name := _name_box.text.strip_edges().to_upper()
	name_submitted.emit(name if name != "" else "SLOCK")


## The top 10: rank, name, floor, score, with row `highlight` (1-based) in red.
func _board(top: float, highlight: int) -> void:
	var board := VBoxContainer.new()
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_theme_constant_override("separation", 4)
	_centre(board, top, BOARD_WIDTH, 0)
	var heading := _text("LEADERBOARD", 18, CYAN, true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	board.add_child(heading)
	var list := Leaderboard.entries()
	if list.is_empty():
		var none := _text("no scores yet — be the first", 16, Color.GRAY, false)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		board.add_child(none)
		return
	for i in list.size():
		var e: Dictionary = list[i]
		var colour := RED if i + 1 == highlight else Color.WHITE
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for cell in [["%d." % (i + 1), 40, HORIZONTAL_ALIGNMENT_LEFT], [str(e.name), 180, HORIZONTAL_ALIGNMENT_LEFT],
				["F%d" % int(e.height), 80, HORIZONTAL_ALIGNMENT_RIGHT], [_thousands(int(e.score)), 160, HORIZONTAL_ALIGNMENT_RIGHT]]:
			var l := _text(cell[0], 16, colour, false)
			l.custom_minimum_size.x = cell[1]
			l.horizontal_alignment = cell[2]
			row.add_child(l)
		board.add_child(row)


func _clear_screen() -> void:
	for n in _screen.get_children():
		n.queue_free()
	_name_box = null
	_hint = null


func _dim(alpha: float) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(dim)


func _button(text: String, top: float, width: float) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 18)
	_centre(b, top, width, 44)
	return b


## Put `control` on the screen, centred across it, `top` pixels down.
func _centre(control: Control, top: float, width: float, height: float) -> void:
	control.set_anchors_preset(Control.PRESET_CENTER_TOP)
	control.offset_left = -width * 0.5
	control.offset_right = width * 0.5
	control.offset_top = top
	control.offset_bottom = top + height
	_screen.add_child(control)


func _process(delta: float) -> void:
	_flash.color.a = maxf(0.0, _flash.color.a - delta * 0.5)
	if _hint != null:
		_hint.text = _hints[1 if Pad.using else 0]


func _full_rect(parent: Node) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## A label across the screen, `top` pixels down.
func _label(parent: Node, text: String, size: int, color: Color, align: HorizontalAlignment, top: float,
		bold := true) -> Label:
	var l := _text(text, size, color, bold)
	l.horizontal_alignment = align
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_left = 40
	l.offset_right = -40
	l.offset_top = top
	parent.add_child(l)
	return l


func _text(text: String, size: int, color: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	if bold:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func _real_time() -> float:
	return Time.get_ticks_msec() / 1000.0
