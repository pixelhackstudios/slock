class_name Lesson
extends Node3D
## The tutorial: small mazes that teach one thing each, by doing it. Built from the game's own pieces (Sections from the
## hand-written maps below, Slock, the tilt rig, the night, the rush and the sounds), at the first section's block size
## and speed, with nothing else: no score, and (but for the fifth) no clock running.
##   1, movement: tilt, and eat every pellet.
##   2, the gate: eating every pellet opens it; go through, and the ramp throws you up to the next floor.
##   3, swurms: a touch steals a third of your time; take a power pellet, and eat them to get it back. The time is on
##      show here, but it stands still: only what you do moves it.
##   4, slugs: walled in, so aim one (which freezes everything) and blast a way out; then shoot a swurm.
##   5, time: now it runs. There's nothing to eat to open the gate, so it's down the ramp to the side room for the key,
##      past gold pellets and a clock, which add time. It starts when you leave the corridor; run out, and it's try again.
##   6, pits: eat every pellet round pits and open edges, minding the brake. Three lives, and a fall takes one.
## The title screen (main.gd) comes here the first time anyone plays, and whenever they ask; tutorial.tscn also runs on its
## own (F6). When a lesson's done, A or Enter (or a click) goes on to the next, after the last into the game itself, and
## B or R does it again. Start or Esc pauses: from there you can skip a lesson, or the rest. In the editor, the number
## keys jump to a lesson.

## Each lesson's maps, in section.gd's characters ('#' wall, '.' floor with a pellet, '_' bare floor, or the exit in the
## top line), far end first; a second map is the floor above, its ramp first. `start` is Slock's tile (rows count up from
## the bottom line), or none for the usual place. `say` is what to do, step by step (a pair: with a controller, with the
## mouse); with a gate, the last two are for when it's open, and on the ramp beyond. `slugs`: you get some to fire, and more
## when they're gone. `time`: it runs, from this many seconds. `lives`: how many falls it takes to lose. `cheer`: what's shouted when
## you land on the floor above.
const FLOOR_ABOVE := [
	"#########",
	"#.......#",
	"#.......#",
	"#.......#",
	"#.......#",
	"####.####",
	"   #_#   ",
	"   #_#   ",
	"   #_#   ",
	"   #_#   ",
	"   #_#   ",
	"   #_#   ",
	"   ###   ",
]
const LESSONS: Array[Dictionary] = [
	{
		"maps": [[
			"      ###      ",
			"      #.#      ",
			"      #.#      ",
			"      #.#      ",
			"    ###.###    ",
			"    #.....#    ",
			"#####.#.#.#####",
			"#......_......#",
			"#####.#.#.#####",
			"    #.....#    ",
			"    ###.###    ",
			"      #.#      ",
			"      #.#      ",
			"      #.#      ",
			"      ###      ",
		]],
		"start": Vector2i(7, 7),
		"say": [["TILT WITH THE LEFT STICK   ·   EAT EVERY PELLET", "TILT WITH THE MOUSE   ·   EAT EVERY PELLET"]],
	},
	{
		"maps": [[
			"####_####",
			"#.......#",
			"#.##.##.#",
			"#.#...#.#",
			"#...#...#",
			"#.##.##.#",
			"#.......#",
			"####.####",
			"   #_#   ",
			"   #_#   ",
			"   ###   ",
		], FLOOR_ABOVE],
		"cheer": "NEXT FLOOR!",
		"say": ["EAT EVERY PELLET TO OPEN THE GATE", "THE GATE IS OPEN   ·   GO THROUGH IT", "UP THE RAMP"],
	},
	{
		"maps": [[
			"###########",
			"#____O____#",
			"#_###_###_#",
			"#_#_____#_#",
			"#___#_#___#",
			"#_#_#S#_#_#",
			"#_#_#S#_#_#",
			"#_#_###_#_#",
			"#_________#",
			"#####_#####",
			"    #_#    ",
			"    ###    ",
		]],
		"say": ["SWURMS STEAL A THIRD OF YOUR TIME   ·   GET TO THE POWER PELLET", "THEY'RE SCARED   ·   EAT THEM WHILE THEY'RE BLUE",
			"THEY'RE NOT SCARED ANY MORE   ·   GET THE POWER PELLET AGAIN"],
	},
	{
		"maps": [[
			"#########",
			"#_______#",
			"#_#_#_#_#",
			"#___S___#",
			"#_#_#_#_#",
			"#_______#",
			"#########",
			"#_______#",
			"#_______#",
			"####_####",
			"   #_#   ",
			"   ###   ",
		]],
		"slugs": Main.START_SLUGS,
		"say": [["WALLED IN   ·   PRESS A TO AIM A SLUG", "WALLED IN   ·   CLICK TO AIM A SLUG"],
			"NOW SHOOT THE SWURM   ·   NOTHING MOVES WHILE YOU AIM"],
	},
	{
		"maps": [[
			"=======    ####_####",
			"=K,,,,=    #_______#",
			"=,==,,=^^^^#_##_##_#",
			"=,=C,,,>>>>________#",
			"=,==,,=^^^^#_##_##_#",
			"=,,,,,=    #_______#",
			"=======    ####_####",
			"              #_#   ",
			"              ###   ",
		], FLOOR_ABOVE],
		"time": 15.0,
		"cheer": "JUST IN TIME!",
		"say": ["THE CLOCK STARTS WHEN YOU DO   ·   THE KEY IS DOWN THE RAMP", "GOLD ADDS 2 SECONDS, THE CLOCK 20   ·   FIND THE KEY",
			"THE KEY OPENED THE GATE   ·   GET OUT IN TIME", "UP THE RAMP"],
	},
	{
		"maps": [[
			"####_####",
			"#.......#",
			"#. ... .#",
			"#. ... .#",
			".........",
			"#..   ..#",
			"#_______#",
			"####_####",
			"   #_#   ",
			"   ###   ",
		], FLOOR_ABOVE],
		"lives": Main.START_LIVES,
		"cheer": "YOU'RE READY!",
		"say": [["MIND THE PITS AND THE OPEN EDGES   ·   RIGHT TRIGGER BRAKES", "MIND THE PITS AND THE OPEN EDGES   ·   HOLD W TO BRAKE"],
			"THE GATE IS OPEN   ·   GO THROUGH IT", "UP THE RAMP"],
	},
]
const AIMING := ["TILT TO POINT IT AT A WALL OR A SWURM   ·   B CANCELS", "TILT TO POINT IT AT A WALL OR A SWURM   ·   RIGHT CLICK CANCELS"]
const ON_TARGET := ["A FIRES AT THE RED BLOCK   ·   B CANCELS", "CLICK TO FIRE AT THE RED BLOCK   ·   RIGHT CLICK CANCELS"]
const PATIENCE := 0.4             # seconds after finishing that A does nothing: you may still be firing
const SWURM_GAP := 1.0            # seconds between swurms leaving the pen (they can't get at you where you start)

var lesson := 0
var sections: Array[Section] = [] # its floors, lowest first
var at := 0                       # the one Slock is on
var slock: Slock
var rig: TiltRig
var sounds: Sounds
var rush: Rush
var shout: Shout
var gun: Gun
var hud: Hud                      # for the pause menu
var done := false

var _night: Night
var _building := true             # or leaving: nothing's listening
var _paused := false
var _step := 0                    # how far through what there is to do
var _now := 0.0                   # the lesson's clock, seconds
var _time := 0.0                  # the time left ...
var _running := false             # ... and whether it's running down
var _power_until := 0.0
var _chain := 0                   # swurms eaten on this power pellet
var _hit_until := {}              # swurm -> when its hit cooldown ends
var _slugs := 0
var _lives := 0
var _done_at := 0.0
var _next := 0                    # the lesson that A goes on to when it's done (past the last: the game)
var _what: Label                  # what to do
var _left: Label                  # what you have left: pellets, time, slugs, lives
var _where: Label                 # which lesson this is, and the way out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # the rest stops while a slug's being aimed
	_night = Night.new()
	add_child(_night)
	var pad := Pad.new()
	pad.lost.connect(_on_pad_lost)
	add_child(pad)
	sounds = _game(Sounds.new())
	sounds.start_music()
	slock = _game(Slock.new())
	slock.ramp_cue.connect(sounds.ramp)
	rig = TiltRig.new()
	rig.target = slock
	_game(rig)
	rush = _game(Rush.new(slock, rig))
	shout = Shout.new()
	shout.target = slock
	rig.add_child(shout)
	gun = Gun.new(slock, rig, rush, shout)
	gun.hit.connect(_on_slug_hit)
	add_child(gun)
	_build_hud()
	await _begin(0)
	Curtain.open()


## Adds a node that stops while the game is frozen.
func _game(node: Node) -> Node:
	node.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(node)
	return node


## Build lesson `which` and start it: Slock on a level board, every pellet out, the board yours.
func _begin(which: int) -> void:
	_building = true
	_paused = false
	hud.show_title() # (nothing of the HUD's)
	gun.clear()
	lesson = which
	for s in sections:
		s.queue_free()
	sections.clear()
	await get_tree().process_frame
	for map: Array in LESSONS[lesson].maps:
		var s := Section.new(sections.size(), 0)
		s.given_layout.assign(map)
		if not sections.is_empty():
			s.near_edge = sections[-1].far_edge()
		sections.append(s)
		_game(s)
		while not s.built:
			await get_tree().process_frame

	var first := sections[0]
	at = 0
	done = false
	_step = 0
	_now = 0.0
	_time = LESSONS[lesson].get("time", Main.START_TIME)
	_running = false
	_next = lesson + 1
	_power_until = 0.0
	_hit_until.clear()
	_slugs = LESSONS[lesson].get("slugs", 0)
	_lives = LESSONS[lesson].get("lives", 0)
	_done_at = 0.0
	for i in first.swurms.size():
		first.swurms[i].release_at(i * SWURM_GAP)
	shout.clear()
	slock.set_size_immediate(first.tile)
	slock.set_grid(first.tile, first.row_z(0))
	slock.reset_to(first.tile_centre(LESSONS[lesson].start) + Vector3.UP * (slock.height * 0.5 + 0.02)
		if LESSONS[lesson].has("start") else first.start_position(slock.height))
	_left.add_theme_font_size_override("font_size", 34 if _timed() or _lives > 0 else 18)
	rig.zoom = 1.0
	rig.gravity_scale = slock.size * Main.speed_of(0)
	rig.reset_mouse()
	rig.snap_to_target()
	rig.input_enabled = true
	rush.landed_back(slock.global_position)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_building = false


func _physics_process(delta: float) -> void:
	if done or _building or _paused or gun.aiming:
		return
	var p := slock.global_position
	if at + 1 < sections.size() and p.z < sections[at + 1].near_edge:
		_up()
	var here := sections[at]
	slock.set_grid(here.tile, here.row_z(0))
	rig.gravity_scale = slock.size * Main.speed_of(at)
	gun.fly(delta)
	if done:
		return
	if _slugs == 0 and LESSONS[lesson].has("slugs") and not gun.in_the_air():
		_slugs = Main.START_SLUGS
		sounds.slug_reload()
		shout.say("+%d SLUGS" % _slugs, Main.SLUG_GOLD, "HAVE ANOTHER GO")
	if p.y < here.floor_y - Main.FALL_DISTANCE:
		_fell(here)
		return
	if slock.launching:
		return
	Main.climb_ramp(here, slock)
	Main.side_ramp(here, slock)
	if at > 0:
		if p.z + slock.size * 0.5 < here.near_edge:
			sections[at - 1].seal_exit() # no going back
		if here.tile_under(p).y > here.maze_start and slock.on_flat:
			_cleared(LESSONS[lesson].cheer, Main.TEAL)
		return
	if LESSONS[lesson].has("time"):
		_running = _running or here.tile_under(p).y >= here.maze_start
		if _step == 0 and here.on_side_ramp(p):
			_step = 1
	match here.try_eat_pellet(p):
		Section.Eaten.PELLET:
			sounds.pellet()
			rush.ate(p)
			if here.pellets_left() == 0:
				_all_eaten(here)
		Section.Eaten.GOLD:
			sounds.pellet()
			rush.ate(p, true)
			_time += Main.GOLD_TIME
		Section.Eaten.CLOCK:
			sounds.clock()
			rush.took(p, Color(0.4, 0.9, 1.0))
			_time += Main.CLOCK_TIME
			shout.say("+%d SECONDS" % Main.CLOCK_TIME, Color(0.1, 0.65, 1.0))
		Section.Eaten.KEY:
			sounds.key()
			rush.took(p, Color(1.0, 0.4, 1.0))
			shout.say("KEY!", Color(1.0, 0.2, 0.9), "GATE OPEN", 1.3)
			_open_gate(here)
		Section.Eaten.POWER:
			sounds.power()
			rush.power(p)
			_time += Main.POWER_TIME
			_power_until = _now + Main.POWER_DURATION
			_chain = 0
			_step = 1
			shout.say("POWER!", Color(0.12, 0.35, 1.0), "EAT THE SWURMS  ·  +%d SECONDS" % Main.POWER_TIME)
	for swurm in here.swurms:
		if not swurm.eaten and swurm.touches(p, slock.height):
			if _now < _power_until:
				_kill(swurm, "CHOMP", "DELICIOUS!")
				sounds.chomp(_chain > 1 and not here.any_loose(_now))
			else:
				_stung(swurm, p)


## The last pellet: that's the lesson, or the gate opens.
func _all_eaten(here: Section) -> void:
	if here.gate_open():
		_cleared("NICE!", Hud.RED)
		return
	shout.say("GATE OPEN!", Main.TEAL, "GO GO GO", 1.3)
	_open_gate(here)


func _open_gate(here: Section) -> void:
	here.open_gate()
	sounds.gate_open()
	rush.gate_opened(here.tile_centre(here.exit_tile()))
	_step = LESSONS[lesson].say.size() - 2


## Off the edge or down a pit: back to the start, a life down, with what you've eaten still eaten (as in main.gd).
func _fell(here: Section) -> void:
	slock.reset_to(here.start_position(slock.height))
	rig.reset_mouse()
	rig.snap_to_target()
	rush.landed_back(slock.global_position)
	_lives -= 1
	if _lives <= 0:
		_lost("OUT OF LIVES")
		return
	sounds.ouch()
	shout.say("LIFE LOST", Hud.RED, "×%d LEFT" % _lives, 1.3)


## A swurm got you, or you got it: the game's own rules (main.gd), but it stays eaten.
func _stung(swurm: Swurm, p: Vector3) -> void:
	slock.bounce_back(swurm.head_position(), 3.0)
	swurm.knock_back(p, _now, 3)
	if _now < _hit_until.get(swurm, 0.0):
		return
	_hit_until[swurm] = _now + Main.HIT_COOLDOWN
	sounds.swurm_hit()
	var stolen := _time / 3.0
	_time -= stolen
	swurm.stolen_time += stolen
	rush.stung(swurm.head_position())
	shout.say("-%d SECONDS" % roundi(stolen), Main.SWURM_GREEN, "SWURMED  ·  %s IT TO GET THEM BACK" % ("SHOOT" if LESSONS[lesson].has("slugs") else "EAT"), 1.3)


## Eaten or shot; `cheer` if it was the last one.
func _kill(swurm: Swurm, word: String, cheer: String) -> void:
	_chain += 1
	rush.splat(swurm.head_position(), _now < _power_until, _chain)
	_time += Main.SWURM_TIME + swurm.stolen_time
	var back := "  ·  +%d BACK" % roundi(swurm.stolen_time) if swurm.stolen_time > 0.05 else ""
	shout.say("%s ×%d" % [word, _chain] if _chain > 1 else word + "!", Main.SWURM_GREEN, "+%d SECONDS%s" % [Main.SWURM_TIME, back])
	swurm.get_eaten(_now, INF)
	if _swurms_left() == 0:
		_cleared(cheer, Main.SWURM_GREEN)


## A slug landed: through the first wall, there's a swurm to shoot.
func _on_slug_hit(what: Slug.Hit, swurm: Swurm) -> void:
	if what == Slug.Hit.WALL:
		_step = 1
		sounds.wall_break()
	elif what == Slug.Hit.SWURM:
		sounds.swurm_shot()
		_kill(swurm, "ZAPPED", "BULLSEYE!")
	elif what == Slug.Hit.MISS:
		sounds.slug_miss()


func _swurms_left() -> int:
	return sections[0].swurms.filter(func(s: Swurm): return not s.eaten).size()


## Through the gate, and on to the floor above: as in the game, its blocks (and Slock) are a little smaller.
func _up() -> void:
	at += 1
	_step = LESSONS[lesson].say.size() - 1
	slock.shrink_to(sections[at].tile)
	rig.zoom = lerpf(1.0, sections[at].tile, 0.5)
	rush.through_gate(slock.global_position)


func _cleared(word: String, color: Color) -> void:
	var next := "NEXT LESSON" if _next < LESSONS.size() else "PLAY THE GAME"
	_over(word, color, ("A  %s   ·   B  AGAIN" if Pad.using else "ENTER  %s   ·   R  AGAIN") % next)


func _lost(word: String) -> void:
	_next = lesson
	sounds.ouch()
	_over(word, Hud.RED, "A  TRY AGAIN" if Pad.using else "ENTER  TRY AGAIN")


func _over(word: String, color: Color, sub: String) -> void:
	done = true
	_done_at = _now
	rig.input_enabled = false # the board eases back to level
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	shout.clear() # nothing in its way
	shout.say(word, color, sub, INF)


## Whether there's a time to show: something here takes it or adds to it.
func _timed() -> bool:
	return LESSONS[lesson].has("time") or not sections[0].swurms.is_empty()


func _set_paused(on: bool, why := "") -> void:
	_paused = on
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or done else Input.MOUSE_MODE_CAPTURED
	if not on:
		hud.show_title()
		return
	var choices: Array[String] = ["RESUME", "RESTART LESSON", "SKIP LESSON", "PLAY THE GAME", "TITLE SCREEN"]
	if lesson + 1 == LESSONS.size():
		choices.erase("SKIP LESSON")
	hud.show_pause(why if why != "" else "LESSON %d OF %d" % [lesson + 1, LESSONS.size()], choices)


## The controller in use was unplugged, or its battery died: hold everything.
func _on_pad_lost() -> void:
	if rig.using_pad and not (done or _building or _paused):
		gun.stop()
		_set_paused(true, "CONTROLLER DISCONNECTED")


## From the pause menu.
func _on_chosen(what: String) -> void:
	match what:
		"RESUME":
			_set_paused(false)
		"RESTART LESSON":
			_begin(lesson)
		"SKIP LESSON":
			_begin(lesson + 1)
		"PLAY THE GAME":
			_leave(true)
		"TITLE SCREEN":
			_leave(false)


## Back to main.gd: into the maze (`play`), or its title screen. Either way that's the tutorial seen: from now on it's only
## there for the asking.
func _leave(play: bool) -> void:
	_building = true
	FileAccess.open(Main.LESSONS_SEEN, FileAccess.WRITE)
	Main.straight_in = play
	sounds.stop_music(Curtain.CLOSE)
	Curtain.close(get_tree(), "res://main.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _building or not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.keycode if event is InputEventKey else KEY_NONE
	var button: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	var click: MouseButton = event.button_index if event is InputEventMouseButton else MOUSE_BUTTON_NONE
	var a := button == JOY_BUTTON_A or click == MOUSE_BUTTON_LEFT
	var b := button == JOY_BUTTON_B or (gun.aiming and click == MOUSE_BUTTON_RIGHT)
	if key >= KEY_1 and key < KEY_1 + LESSONS.size() and OS.has_feature("editor"):
		_begin(key - KEY_1)
	elif key == KEY_R:
		_begin(lesson)
	elif _paused: # (choosing from the menu, it does itself)
		if key == KEY_ESCAPE or button in [JOY_BUTTON_START, JOY_BUTTON_B]:
			_set_paused(false)
		elif key == KEY_Q:
			get_tree().quit()
	elif (key == KEY_ESCAPE or button == JOY_BUTTON_START) and not gun.aiming:
		_set_paused(true)
	elif _now - _done_at < PATIENCE:
		return
	elif done:
		if b:
			_begin(lesson)
		elif a or key in [KEY_ENTER, KEY_KP_ENTER]:
			if _next < LESSONS.size():
				_begin(_next)
			else:
				_leave(true)
	elif gun.aiming and a:
		gun.fire(sections[at])
		sounds.slug_fire()
		_slugs -= 1
	elif gun.aiming and b:
		gun.stop()
	elif a and _slugs > 0:
		gun.aim(sections[at])
		sounds.slug_aim()
	elif a and LESSONS[lesson].has("slugs"): # the last one's still in the air: the refill comes when it lands
		sounds.no_slugs()


func _process(delta: float) -> void:
	_night.follow(slock.global_position)
	_where.text = "Lesson %d of %d    %s: pause or skip" % [lesson + 1, LESSONS.size(), "Start" if Pad.using else "Esc"]
	if _building or _paused:
		return
	if gun.aiming: # everything else is frozen
		gun.look(sections[at])
		_say(ON_TARGET if gun.on_target else AIMING)
		return
	_now += delta
	if _running and not done:
		_time -= delta
		if _time <= 0.0:
			_time = 0.0
			_lost("OUT OF TIME")
	var power := maxf(0.0, _power_until - _now) if not done else 0.0
	rush.show_state(power, 0.0, _time)
	var here := sections[0]
	if not here.swurms.is_empty():
		_run_swurms(here, delta, power)
	_say("" if done else LESSONS[lesson].say[_step])
	var n := here.pellets_left()
	var show: PackedStringArray = []
	if LESSONS[lesson].has("slugs"):
		show.append("SLUGS  %d" % _slugs)
	if LESSONS[lesson].has("lives"):
		show.append("LIVES  %d" % _lives)
	if _timed():
		show.append("TIME  %d" % roundi(_time))
	elif n > 0:
		show.append("%d PELLET%s LEFT" % [n, "" if n == 1 else "S"])
	if power > 0.0:
		show.append("POWER  %.1f" % power)
	_left.text = "" if done else "   ·   ".join(show)


## What to do: a line, or a pair of them, with a controller and with the mouse.
func _say(what: Variant) -> void:
	_what.text = what if what is String else what[0 if Pad.using else 1]


func _run_swurms(here: Section, delta: float, power: float) -> void:
	var mood := Swurm.Mood.NORMAL
	if power > 0.0:
		mood = Swurm.Mood.FLASH if power < Main.POWER_FLASH and fmod(_now, 0.3) < 0.15 else Swurm.Mood.SCARED
	elif _power_until > 0.0 and not done: # it's run out, and there are swurms to eat: the power pellet comes back
		_power_until = 0.0
		_step = 2
		here.reset()
	here.slime.set_now(_now)
	for swurm in here.swurms:
		swurm.mood = mood
		swurm.tick(delta, _now)


# ------------------------------------------------------------------ on screen, in the HUD's style (hud.gd)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_what = _label(26, Color.WHITE)
	_what.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_what.offset_top = 36
	layer.add_child(_what)
	_left = _label(18, Hud.PELLET_CREAM)
	_left.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_left.offset_top = 76
	layer.add_child(_left)
	_where = _label(16, Color(1, 1, 1, 0.6))
	_where.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_where.offset_top = -36
	layer.add_child(_where)
	hud = Hud.new()
	hud.chosen.connect(_on_chosen)
	add_child(hud)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://fonts/slock.ttf"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.07, 0.85)) # it can cross the bright walls
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
