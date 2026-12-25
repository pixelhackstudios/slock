class_name ScoreCard
extends Control
## The picture of a run to show people: the last thing you saw in it, the score, and the code for its maze, so they can
## try to beat you. save() puts one in the player's Pictures folder. Nothing in it says who they are.

const CARD := Vector2i(1280, 720)
const FOLDER := "Slock"
const SITE := "PIXELHACKSTUDIOS.GITHUB.IO/SLOCK"
const AMBER := Color(1.0, 0.7, 0.28)
const LEFT := 64.0

var _view: Texture2D
var _run: Dictionary
var _logo: Texture2D = load("res://textures/logo.png")
var _font: Font = load("res://fonts/slock.ttf")


## `run`: {code, score, floor, seconds, swurms}. `shot` may be null (no picture of the game: it's just dark).
func _init(shot: Image, run: Dictionary) -> void:
	_run = run
	if shot != null:
		_view = ImageTexture.create_from_image(shot)
	size = CARD


## Make the picture and save it. Returns what to tell the player.
static func save(from: Node, shot: Image, run: Dictionary) -> String:
	var frame := SubViewport.new()
	frame.size = CARD
	frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	frame.add_child(ScoreCard.new(shot, run))
	from.add_child(frame)
	for i in 2:
		await from.get_tree().process_frame
	var card := frame.get_texture().get_image()
	frame.queue_free()
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	var folder := pictures.path_join(FOLDER)
	if card == null or pictures == "" or DirAccess.make_dir_recursive_absolute(folder) != OK \
			or card.save_png(folder.path_join("slock-%d-%s.png" % [run.score, run.code])) != OK:
		return "It couldn't be saved: there's no Pictures folder to put it in"
	return "Saved in your Pictures folder, under %s" % FOLDER


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CARD), Color(0.01, 0.012, 0.02))
	if _view != null: # filling the card, whatever shape the window was
		var full := _view.get_size()
		var part := Vector2(CARD) / maxf(CARD.x / full.x, CARD.y / full.y)
		draw_texture_rect_region(_view, Rect2(Vector2.ZERO, CARD), Rect2((full - part) * 0.5, part))
	# Dark on the left and along the bottom, for the words.
	var dark := Color(0.01, 0.012, 0.02)
	_fade([Vector2(0, 0), Vector2(860, 0), Vector2(860, 720), Vector2(0, 720)], Color(dark, 0.94), Color(dark, 0.0), true)
	_fade([Vector2(0, 500), Vector2(1280, 500), Vector2(1280, 720), Vector2(0, 720)], Color(dark, 0.0), Color(dark, 0.9), false)

	draw_texture_rect(_logo, Rect2(LEFT - 14, 34, 440, 110), false)
	_say("SCORE", 232, 30, Hud.RED)
	_say(Hud._thousands(_run.score), 350, 128, Color.WHITE)
	_say("FLOOR %d   ·   %d SECONDS   ·   %d SWURM%s EATEN" % [_run.floor, _run.seconds, _run.swurms,
		"" if _run.swurms == 1 else "S"], 410, 28, Color(1, 1, 1, 0.85))

	var says := "BEAT ME ON THE SAME MAZE"
	_say(says, 532, 28, AMBER)
	var wide := _font.get_string_size(_run.code, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0, 0, 0, 0.6)
	plate.border_color = AMBER
	plate.set_border_width_all(3)
	plate.set_corner_radius_all(12)
	draw_style_box(plate, Rect2(LEFT, 556, wide + 48, 100))
	_say(_run.code, 632, 72, Color.WHITE, LEFT + 24)
	_say("RUN CODE", 592, 22, AMBER, LEFT + wide + 74)
	_say("ENTER IT IN SLOCK. IT'S FREE:", 620, 22, Color(1, 1, 1, 0.85), LEFT + wide + 74)
	_say(SITE, 650, 26, Color.WHITE, LEFT + wide + 74)


## Four corners, clockwise from the top left, going from one colour to another: across, or down.
func _fade(corners: Array[Vector2], from: Color, to: Color, across: bool) -> void:
	draw_polygon(PackedVector2Array(corners),
		PackedColorArray([from, to, to, from] if across else [from, from, to, to]))


func _say(what: String, base: float, tall: int, color: Color, x := LEFT) -> void:
	draw_string(_font, Vector2(x + 2, base + 2), what, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color(0, 0, 0, 0.7 * color.a))
	draw_string(_font, Vector2(x, base), what, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, color)
