class_name Main
extends Node3D
## A run of Slock: an endless climb through sections (section.gd), each a little higher, with smaller blocks
## and faster than the last. Built in code: lighting, the sections, Slock, the swurms, the tilt camera and the
## HUD. You start with 35 seconds: pellets add time and score, swurms leave their pen one at a time and steal a
## third of your time when they hit you, unless a power pellet is active: then they're scared and slow, and
## eating one gives time back. Eat every blue pellet to open the gate, or find the side room's key (gold and power
## pellets only add time); go through for a time bonus, and the climb ramp boosts you up into the next section. The
## run ends when time runs out, or when you fall down a pit or off an edge with no lives left: you start with three,
## each fall costs one and puts you back at the gate you came in by with the section just as it was, and a little
## red Slock (a powerup) is one more.
## Slugs: left click (A on a controller) to aim (the game freezes; tilt picks a direction), again to fire, right
## click (B) to back out: it kills the first swurm or breaks the first inner wall in its way. Slugs are a store: unspent
## ones carry over, pickups add to it, and each gate adds a growing allowance on top. Powerups float in each section and come back 10 s after being taken.
## Mouse (or left stick) tilts the board; lanes on the floor show Slock's row and column out to the walls. Esc (Start)
## pauses, R restarts, Q quits (from the title or pause screens). Everything can be done with a controller alone (pad.gd):
## the screens are menus (menu.gd), and if it's unplugged in play the game pauses.
## After every third floor there's a chase (chase.gd): the gate throws Slock into it, and it throws him to the next floor. The
## clock stops, slugs work between the rides, and falling costs nothing but ground to the giant swurm; being swallowed is a life.
## The first run starts from the title screen, which is the intro (intro.gd): A, Enter or a click dives into the maze; the
## first time anyone plays, into the tutorial (lesson.gd, a scene of its own), which is also on X or T there and dives
## back into the maze when it's done. The welcome screen (how to play) is on Y or H. A good score goes on the local
## leaderboard (leaderboard.gd).

enum State { TITLE, WELCOME, LEAVING, CODE, DIVING, PLAYING, PAUSED, OVER }

const LESSONS_SEEN := "user://welcome_seen" # there once you've been through the tutorial, or skipped it (or, before
                                  # there was one, read how to play)

const START_TIME := 35.0
const PELLET_TIME := 1.0          # seconds each pellet adds
const GOLD_TIME := 2.0            # ... each gold pellet (side rooms)
const CLOCK_TIME := 20.0          # ... the side room's clock
const POWER_TIME := 5.0           # ... each power pellet
const SWURM_TIME := 10.0          # ... each scared swurm eaten (plus any time it stole, back)
const PELLET_POINTS := 10
const GOLD_POINTS := 30
const CLOCK_POINTS := 250
const KEY_POINTS := 500
const POWER_POINTS := 100         # plus 10 per floor climbed
const SWURM_POINTS := 200         # doubles for each more eaten on the same power pellet, up to 1600
const FLOOR_POINTS := 250         # through a gate: this times the floor number
const PROGRESS_POINTS := 10       # per unit of your furthest progress up the course (the floors, not the chases)
const BITE_POINTS := 2000         # for biting the giant swurm
const FALL_DISTANCE := 5.0        # this far below the maze floor counts as falling off (side rooms are 3 below)
const START_LIVES := 3            # falls you can take; the extra-life powerup adds one, with no limit

const SET := 3                    # there's a chase after every this many floors ...
const HARDER := 2                 # ... each this much harder than the last (TrackPlan's level) ...
const HARDEST := 21               # ... up to this
const SECTIONS_AHEAD := 2         # sections built beyond the one Slock is in ...
const SECTIONS_BEHIND := 1        # ... and kept behind it

const SWURM_RELEASE_GAP := 4.0    # seconds between swurms leaving the pen
const SWURM_RESPAWN := 8.0        # seconds after being eaten until it crawls out again
const POWER_DURATION := 10.0      # seconds a power pellet lasts
const POWER_FLASH := 2.0          # scared swurms flash white for the last this many seconds
const HIT_REACH := 0.9            # Slock and a swurm head touch when this close on both axes (blocks)
const HIT_COOLDOWN := 1.0         # a swurm that just hit Slock only knocks it again for that long (no new ouch)

const START_SLUGS := 3            # gates add 4, 5, 6... on top of whatever you carry
const SLUG_PACK := 3              # what the three-slug pickup adds
const STEEL_DURATION := 10.0      # Slock of Steel: break inner walls and swurms by pushing into them
const STEEL_WALL_POINTS := 20
const CLEAR_DOTS_FRACTION := 0.25 # clear-the-dots removes this much of what's left

const LANE_COLOR := Color(1.0, 0.0, 0.0, 0.35) # the lanes along Slock's row and column (alpha: how see-through)

const TEAL := Color(0.05, 0.85, 0.8)   # what's shouted: gates and floors ...
const SWURM_GREEN := Color(0.3, 0.9, 0.08) # ... swurms ...
const SLUG_GOLD := Color(1.0, 0.6, 0.06) # ... slugs ...
const STEEL_WHITE := Color(0.6, 0.72, 0.9) # ... and steel

const BOOST_ACCEL := 80.0         # the climb ramp's booster pushes this hard uphill ...
const BOOST_SPEED := 15.0         # ... up to this speed, then launches Slock off the top

static var straight_in := false   # just out of the tutorial: into the maze without stopping at the title

var sections := {}                # index -> Section
var chase: Chase                  # the next one, once he's near it, or the one he's in, or the one he's just out of
var _chasing := false             # he's in it
var _edges: Array[float] = []     # where each floor starts (world z), as far as it's been worked out
var _plans := {}                  # floor -> the chase after it, until it's built
var _skipped := 0.0               # how far up the course the chases so far have taken him
var seed := 0                     # this run's layouts (its run code says which, see run_code.gd)
var _asked_for := false           # it's a maze that was asked for, by its code or to have another go: restart in it
var slock: TrackSlock
var rig: Chase.Crane
var sounds: Chase.Racket
var night: Night
var rush: Chase.Comet
var shout: Shout
var gun: Gun                      # aims and fires the slugs (the game is frozen while it aims)
var hud: Hud
var intro: Intro                  # until the first run starts
var state := State.TITLE
var now := 0.0                    # game clock, seconds
var power_until := 0.0
var time_left := START_TIME
var current := 0                  # the section Slock is in
var height := 0                   # floors climbed (gates passed)
var _hit_until := {}              # swurm -> game time its hit cooldown ends
var _bonus := 0                   # score from pellets, swurms and gates
var _progress := 0.0              # furthest Slock has got up the course
var _chain := 0                   # swurms eaten on the current power pellet
var _pellets_eaten := 0
var _swurms_eaten := 0
var _run_seconds := 0.0
var _released := {}               # sections whose swurms have been let out
var _sealed_up_to := -1           # sections whose exit has been walled up behind Slock
var slugs := START_SLUGS
var _slug_allowance := START_SLUGS # added at each gate, one more each time
var lives := START_LIVES
var _dial: LevelIndicator
var _lanes: Array[MeshInstance3D] = [] # lanes along Slock's row and column (see _show_lanes)
var _steel_until := 0.0
var _run_started := 0             # msec, so the click that starts a run doesn't fire a slug
var _learning := false            # diving into the tutorial, not the maze
var _end_reason := ""             # the game-over screen, kept to redraw it after the name is entered
var _end_summary := ""
var _rank := 0                    # its place on the leaderboard, or 0
var _shot: Image                  # the last thing seen in it, for the score picture
var _code_from := State.TITLE     # where the code was asked for


## How nasty section `i` is (see also MazeGen): everything ramps up and then plateaus.
static func time_bonus(i: int) -> float:
	return maxf(7.0, 18.0 - i * 0.5)


static func speed_of(i: int) -> float:
	return 1.0 + minf(0.6, i * 0.05) # Slock's gravity, in blocks: +5% a section, up to +60%


## Whether there's a chase between floor `i` and the next.
static func chase_after(i: int) -> bool:
	return i % SET == SET - 1


## How swurms look with this much of a power pellet left.
static func swurm_mood(power_left: float, now: float) -> Swurm.Mood:
	if power_left <= 0.0:
		return Swurm.Mood.NORMAL
	return Swurm.Mood.FLASH if power_left < POWER_FLASH and fmod(now, 0.3) < 0.15 else Swurm.Mood.SCARED


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # handles pause; the game itself stops while paused
	night = Night.new()
	add_child(night)
	night.climb = _floor_height
	sounds = _game(Chase.Racket.new())
	slock = _game(TrackSlock.new())
	slock.ramp_cue.connect(sounds.ramp)
	slock.boarded.connect(_on_boarded)
	rig = Chase.Crane.new()
	rig.target = slock
	_game(rig)
	rush = _game(Chase.Comet.new(slock, rig))
	shout = Shout.new()
	shout.target = slock
	rig.add_child(shout)
	gun = Gun.new(slock, rig, rush, shout)
	gun.hit.connect(_on_slug_hit)
	add_child(gun)

	_dial = LevelIndicator.new()
	_dial.rig = rig
	add_child(_dial)
	hud = Hud.new()
	add_child(hud)
	hud.name_submitted.connect(_on_name_submitted)
	hud.chosen.connect(_on_chosen)
	hud.code_entered.connect(_on_code_entered)
	var pad := Pad.new()
	pad.lost.connect(_on_pad_lost)
	add_child(pad)
	var lane_look := StandardMaterial3D.new()
	lane_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lane_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lane_look.albedo_color = LANE_COLOR
	for i in 4:
		var lane := MeshInstance3D.new()
		lane.mesh = BoxMesh.new() # a unit box, scaled to each lane
		lane.material_override = lane_look
		lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.visible = false
		add_child(lane)
		_lanes.append(lane)
	Chase.warm_up(self)

	_start_run(false)
	intro = Intro.new(slock, rig, rush.sparks)
	intro.landed.connect(_landed)
	add_child(intro)
	sounds.start_music() # it starts softly: you first hear it as Slock lands in the logo
	Curtain.open()
	if straight_in:
		straight_in = false
		intro.stand()
		state = State.DIVING # (the buttons do nothing now)
		await get_tree().create_timer(0.12).timeout
		_dive()


## Adds a node that stops while the game is paused.
func _game(node: Node) -> Node:
	node.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(node)
	return node


## A fresh course: straight into play, or (`play` false) sitting behind the title screen. `maze` is the seed of a maze
## that's been asked for; otherwise it's a new one.
func _start_run(play := true, maze := 0) -> void:
	for s in sections.values():
		s.queue_free()
	sections.clear()
	_drop_chase()
	_forget_plans()
	_edges.assign([-0.5])
	_skipped = 0.0
	_asked_for = maze > 0
	seed = maze if _asked_for else randi_range(1, RunCode.SEEDS - 1)
	_released.clear()
	_sealed_up_to = -1
	current = 0
	_stream_sections(true)
	var first: Section = sections[0]
	slock.set_size_immediate(first.tile)
	slock.set_grid(first.tile, first.row_z(0))
	slock.reset_to(first.start_position(slock.height))
	rig.zoom = 1.0
	rig.go_home()
	rig.gravity_scale = slock.size * speed_of(0)
	rig.reset_mouse()
	rig.snap_to_target()
	rig.input_enabled = true
	time_left = START_TIME
	power_until = 0.0
	height = 0
	_hit_until.clear()
	_bonus = 0
	_progress = 0.0
	_chain = 0
	_pellets_eaten = 0
	_swurms_eaten = 0
	_run_seconds = 0.0
	slugs = START_SLUGS
	_slug_allowance = START_SLUGS
	lives = START_LIVES
	gun.clear()
	_steel_until = 0.0
	slock.set_steel(false)
	get_tree().paused = false
	rush.settle()
	shout.clear()
	if play:
		_begin()
	else:
		state = State.TITLE
		rig.input_enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_dial.visible = false
		hud.show_title()


## Restart: in the same maze if it was asked for, else a new one.
func _again() -> void:
	_start_run(true, seed if _asked_for else 0)


## Somebody's run code, please: over the title screen, or after a run.
func _ask_code() -> void:
	_code_from = state
	state = State.CODE
	if intro != null:
		intro.cover(true)
	hud.show_code()


## A run code, or nothing (never mind).
func _on_code_entered(text: String) -> void:
	var maze := RunCode.seed_of(text)
	if text == "":
		if _code_from == State.OVER:
			state = State.OVER
			_show_over()
		else:
			_back_to_title()
	elif maze == 0:
		hud.show_code(text)
	elif _code_from == State.OVER:
		_start_run(true, maze)
	else:
		_start_run(false, maze)
		_dive()


## How to play, over the title screen.
func _show_welcome() -> void:
	state = State.WELCOME
	intro.cover(true)
	hud.show_welcome()


func _back_to_title() -> void:
	state = State.TITLE
	intro.cover(false)
	hud.show_title()


## From the title screen into the maze: the run starts when the camera gets there. Or (`to_learn`) into the tutorial: it
## goes dark on the way down, and comes up on the first lesson.
func _dive(to_learn := false) -> void:
	state = State.DIVING
	_learning = to_learn
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.show_title() # (nothing but the view)
	intro.cover(false)
	intro.dive()
	sounds.big_pop()
	if to_learn:
		sounds.stop_music(Intro.DIVE)
		Curtain.close(get_tree(), "res://tutorial.tscn", Intro.DIVE - Curtain.CLOSE)


func _landed() -> void:
	if _learning:
		return
	intro.queue_free()
	intro = null
	rush.landed_back(slock.global_position)
	_begin()


## The run starts: the clock goes and the board is yours.
func _begin() -> void:
	state = State.PLAYING
	_dial.visible = true
	rig.input_enabled = true
	rig.reset_mouse()
	_run_started = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.hide_screen()
	shout.say("GO!", Hud.RED, "", 0.7)


func _end_run(reason: String) -> void:
	state = State.OVER
	rig.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_end_reason = reason
	_end_summary = "score %s   ·   floor %d   ·   %d pellets   ·   %d swurms eaten   ·   %ds" % [
		Hud._thousands(score()), height, _pellets_eaten, _swurms_eaten, roundi(_run_seconds)]
	# A picture of it as it ends, without the numbers: they're off for a frame.
	hud.visible = false
	_dial.visible = false
	for i in 2:
		await get_tree().process_frame
	_shot = get_viewport().get_texture().get_image()
	hud.visible = true
	_rank = 0
	if state == State.OVER: # (unless you were very quick to restart)
		_dial.visible = true
		if Leaderboard.qualifies(score()):
			hud.show_name(_end_reason, _end_summary)
		else:
			_show_over()


func _show_over() -> void:
	hud.show_game_over(_end_reason, _end_summary, RunCode.of(seed), _rank, _asked_for)


func _save_picture() -> void:
	var run := {"code": RunCode.of(seed), "score": score(), "floor": height, "seconds": roundi(_run_seconds),
		"swurms": _swurms_eaten}
	hud.show_note(await ScoreCard.save(self, _shot, run))


func _on_name_submitted(player: String) -> void:
	_rank = Leaderboard.submit(player, score(), height, _run_seconds)
	_show_over()


## From one of the HUD's menus.
func _on_chosen(what: String) -> void:
	match what:
		"RESUME":
			_set_paused(false)
		"RESTART":
			_again()
		"NEW MAZE":
			_start_run()
		"SAME MAZE":
			_start_run(true, seed)
		"ENTER CODE":
			_ask_code()
		"SAVE PICTURE":
			_save_picture()
		"STAY":
			_back_to_title()
		"QUIT":
			get_tree().quit()


## The controller in use was unplugged, or its battery died: hold everything.
func _on_pad_lost() -> void:
	if state == State.PLAYING and rig.using_pad:
		gun.stop()
		_set_paused(true, "CONTROLLER DISCONNECTED")


func _set_paused(paused: bool, why := "") -> void:
	state = State.PAUSED if paused else State.PLAYING
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if paused:
		hud.show_pause(why, Hud.PAUSED, RunCode.of(seed))
	else:
		hud.hide_screen()


func score() -> int:
	return int(_progress * PROGRESS_POINTS) + _bonus


func _unhandled_input(event: InputEvent) -> void:
	if state in [State.TITLE, State.WELCOME]:
		_title_input(event)
		return
	if state in [State.DIVING, State.CODE]:
		return
	if event is InputEventJoypadButton and event.pressed:
		_pad_button(event.button_index)
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_Q and state == State.PAUSED:
			get_tree().quit()
		elif key.keycode == KEY_R and state != State.LEAVING:
			_again() # (while the name box is up, it takes the keys itself)
		elif key.keycode == KEY_ESCAPE and state == State.LEAVING:
			_back_to_title()
		elif key.keycode == KEY_ESCAPE and state != State.OVER and not gun.aiming:
			_set_paused(state == State.PLAYING)
	elif event is InputEventMouseButton and event.pressed and state == State.PLAYING:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED # e.g. back after switching windows
		elif event.button_index == MOUSE_BUTTON_LEFT and Time.get_ticks_msec() - _run_started > 500:
			_on_fire_click()
		elif event.button_index == MOUSE_BUTTON_RIGHT and gun.aiming:
			gun.stop() # back out: the slug stays in the store


## A controller's button, once past the title. (Choosing from a menu, and putting your name in, they do themselves.)
func _pad_button(button: JoyButton) -> void:
	match state:
		State.PLAYING:
			if button == JOY_BUTTON_A and Time.get_ticks_msec() - _run_started > 500:
				_on_fire_click() # the left click
			elif button == JOY_BUTTON_B and gun.aiming:
				gun.stop() # the right click: back out, the slug stays in the store
			elif button == JOY_BUTTON_START and not gun.aiming:
				_set_paused(true)
		State.PAUSED:
			if button in [JOY_BUTTON_START, JOY_BUTTON_B]:
				_set_paused(false)
		State.LEAVING:
			if button == JOY_BUTTON_B:
				_back_to_title()
		State.OVER:
			if button == JOY_BUTTON_START:
				_again()


## The title screen's buttons, and how to play's: play, tutorial, how to play, a run code, back, quit.
func _title_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.keycode if event is InputEventKey else KEY_NONE
	var button: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or button in [JOY_BUTTON_A, JOY_BUTTON_START] \
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		_dive(not FileAccess.file_exists(LESSONS_SEEN))
	elif state == State.WELCOME:
		if key == KEY_ESCAPE or button == JOY_BUTTON_B:
			_back_to_title()
	elif key == KEY_T or button == JOY_BUTTON_X:
		_dive(true)
	elif key == KEY_H or button == JOY_BUTTON_Y:
		_show_welcome()
	elif key == KEY_C or button == JOY_BUTTON_LEFT_SHOULDER:
		_ask_code()
	elif key == KEY_Q:
		get_tree().quit()
	elif button == JOY_BUTTON_B: # easily pressed once too often, so it asks
		state = State.LEAVING
		intro.cover(true)
		hud.show_quit()


# ------------------------------------------------------------------ sections

## Build the sections around the current one and drop the ones far behind. At the start of a run they're built
## straight away; after that, new ones (two ahead) build a little each frame so there's no hitch.
func _stream_sections(at_once := false) -> void:
	for i in range(maxi(0, current - SECTIONS_BEHIND), current + SECTIONS_AHEAD + 1):
		if not sections.has(i):
			var s := Section.new(i, seed)
			s.near_edge = _near_edge(i)
			s.back_wall = i > 0 and chase_after(i - 1)
			s.sliced = not at_once
			_game(s)
			sections[i] = s
	for i in sections.keys():
		if i < current - SECTIONS_BEHIND - 1:
			sections[i].queue_free()
			sections.erase(i)


## World z where floor `i` starts: straight after the one before, or wherever the chase between them comes down.
func _near_edge(i: int) -> float:
	while _edges.size() <= i:
		var k := _edges.size() - 1
		var end := _edges[k] - Section.length_of(k)
		_edges.append(_plan_chase(k, end) if chase_after(k) else end)
	return _edges[i]


## The section whose stretch of the course contains world `z`.
func _section_at(z: float) -> int:
	var i := 0
	while z < _near_edge(i + 1):
		i += 1
	return i


## How high the course is at `z`, as far as it's been worked out.
func _floor_height(z: float) -> float:
	var i := 0
	while i + 1 < _edges.size() and z < _edges[i + 1]:
		i += 1
	return i * Section.RISE


# ------------------------------------------------------------------ chases

## Think up the chase after floor `k`, which ends at `z`. Returns where the next floor starts.
func _plan_chase(k: int, z: float) -> float:
	var rest := func(i: int) -> float: # how high Slock's middle is on floor `i`, less how high it is on a ride
		return Slock.HEIGHT_RATIO * Section.tile_of(i) * 0.5 + 0.02 - Trick.RIDE
	var gate := Vector3(0, k * Section.RISE + rest.call(k), z)
	var home: float = Section.RISE * (k + 0.5 / MazeGen.ramp_tiles(k + 1)) + rest.call(k + 1)
	_plans[k] = TrackPlan.between(mini(1 + k / SET * HARDER, HARDEST), seed, gate, home)
	return _plans[k].lands.z + Section.tile_of(k + 1) * 0.5


## Get the chase at the end of this set of floors ready, but not while there are floors being built: think it up, and then
## build it, once the last one's well behind.
func _prepare_chase() -> void:
	var k := current - current % SET + SET - 1
	if _chasing or not sections.values().all(func(s: Section) -> bool: return s.built):
		return
	if _edges.size() <= k + 1:
		_near_edge(k + 1)
		return
	if current % SET == 0 or not _plans.has(k):
		return
	_drop_chase()
	var plan: TrackPlan = _plans[k]
	_plans.erase(k)
	chase = Chase.new(slock, rig, sounds, rush, shout)
	chase.ate_gold.connect(_on_chase_gold)
	chase.ate_power.connect(_power)
	chase.ate_swurm.connect(_on_chase_swurm)
	chase.bit.connect(_on_bit)
	chase.swallowed.connect(_on_swallowed)
	chase.passed.connect(_land)
	_game(chase)
	chase.add_stage(plan)
	night.make_room(plan.gate.z, plan.lands.z)


func _drop_chase() -> void:
	_chasing = false
	if chase == null:
		return
	chase.let_go()
	chase.queue_free()
	chase = null
	night.make_room(0.0, 0.0)


func _forget_plans() -> void:
	for plan: TrackPlan in _plans.values():
		plan.scrap()
	_plans.clear()


func _exit_tree() -> void:
	_forget_plans()


## Slock's on a ride: out of a gate and into a chase, or out of the chase on his way to the next floor.
func _on_boarded(trick: Trick) -> void:
	if trick == chase.course.plan.fly_in:
		_chasing = true
		gun.clear()
		sections[current].seal_exit()
		_sealed_up_to = current
		slock.shrink_to(1.0) # (he's as big as ever, in there)
		slock.set_grid(1.0, 0.0)
		rush.through_gate(slock.global_position)
		shout.say("HOLD ON!", TEAL, "THE CLOCK STOPS HERE", 1.0)
		chase.start(true)
	elif trick == chase.course.plan.rides[-1]:
		slock.shrink_to(Section.tile_of(current + 1))


## Every physics frame of a chase.
func _tick_chase(delta: float) -> void:
	rig.gravity_scale = slock.size * speed_of(current)
	gun.fly(delta)
	if chase.on_foot():
		_tick_steel(chase.course, slock.global_position)
	else:
		_show_steel()
	chase.tick(delta, now, power_until - now, now < _steel_until)


## Down on the next floor, at the foot of its climb ramp.
func _land() -> void:
	_chasing = false
	var last: Section = sections[current]
	current += 1
	_skipped += last.far_edge() - _near_edge(current)
	_stream_sections()
	slock.linear_velocity = Vector3.FORWARD * BOOST_SPEED
	rush.landed_back(slock.global_position)
	_through_gate(last)


func _on_chase_gold(p: Vector3) -> void:
	sounds.pellet()
	_pellets_eaten += 1
	_bonus += GOLD_POINTS
	rush.ate(p, true)
	shout.points(GOLD_POINTS)


func _on_chase_swurm(swurm: Swurm) -> void:
	_eat_swurm(swurm, "SMASHED" if now < _steel_until else "CHOMP")


func _on_bit() -> void:
	power_until = minf(power_until, now + 1.0)
	_bonus += BITE_POINTS
	shout.say("YOU BIT IT!", Color(0.3, 0.55, 1.0), "+%d" % BITE_POINTS, 1.6)


## The giant swurm's got him: a life gone.
func _on_swallowed() -> void:
	lives -= 1
	if lives <= 0:
		chase.lost = true
		_end_run("SWALLOWED")
		return
	shout.say("SWALLOWED!", SWURM_GREEN, "LIFE LOST  ·  ×%d LEFT" % lives, Chase.EATEN)


## Let a section's swurms out of the pen one at a time, Pac-Man style, the first time Slock arrives.
func _release_swurms(s: Section) -> void:
	if _released.has(s.index):
		return
	_released[s.index] = true
	for i in s.swurms.size():
		s.swurms[i].release_at(now + i * SWURM_RELEASE_GAP)


# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	if state == State.PAUSED:
		return
	if gun.aiming:
		gun.look(_around())
		hud.show_slugs(slugs, true, Pad.using)
		_show_lanes(sections[current])
		return
	now += delta
	_prepare_chase()
	var mood := swurm_mood(power_until - now, now)
	for s in sections.values():
		s.slime.set_now(now)
		for swurm in s.swurms:
			swurm.mood = mood
			swurm.tick(delta, now)

	var here: Section = sections[current]
	if state == State.PLAYING:
		if not _chasing:
			time_left -= delta
		_run_seconds += delta
		if time_left <= 0.0:
			time_left = 0.0
			_end_run("OUT OF TIME")
	hud.show_status(score(), time_left, here.pellets_left(), maxf(0.0, power_until - now), height,
		Section.block_of(height))
	if _chasing:
		hud.show_chase(chase.gap(), chase.near, now < power_until, time_left)
	hud.show_slugs(slugs, false, Pad.using, _can_shoot())
	hud.show_lives(lives)
	hud.show_steel(maxf(0.0, _steel_until - now))
	rush.show_state(power_until - now, _steel_until - now, time_left if state == State.PLAYING and not _chasing else START_TIME)
	night.follow(slock.global_position)
	_show_lanes(here)
	if chase != null:
		if chase.waiting:
			slock.course = chase.course if chase.course.finished else null
			chase.me = chase.course.plan.fly_in.from + chase.course.plan.gate.z - slock.global_position.z
		chase.frame(delta, now, power_until - now)
	if not _chasing:
		rig.go_home(delta)


## Lanes along the row and column Slock is on, from the tiles next to it out to the first wall, pit or shut gate
## each way: where it can go from here. Not under Slock itself (it's see-through).
func _show_lanes(here: Section) -> void:
	var at := here.tile_under(slock.global_position)
	var show := state == State.PLAYING and slock.on_flat and here.tile_at(at.x, at.y) == Section.FLOOR
	var ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in ways.size():
		var d := ways[i]
		var n := 0
		while show and n < 200 and _lane_goes(here, at, at + d * (n + 1)):
			n += 1
		var lane := _lanes[i]
		lane.visible = show and n > 0
		if not lane.visible:
			continue
		var along := n * here.tile
		lane.scale = Vector3(along if d.x != 0 else here.tile, 0.02 * here.tile, along if d.y != 0 else here.tile)
		var middle := (here.tile_centre(at + d) + here.tile_centre(at + d * n)) * 0.5
		lane.global_position = middle + Vector3.UP * 0.01 * here.tile


## Whether a lane from `from` carries on onto tile `t`: floor, on the same level, and not a shut gate.
func _lane_goes(here: Section, from: Vector2i, t: Vector2i) -> bool:
	if here.tile_at(t.x, t.y) != Section.FLOOR or here.levels[t.x][t.y] != here.levels[from.x][from.y]:
		return false
	return t != here.exit_tile() or here.gate_open()


func _physics_process(delta: float) -> void:
	if state != State.PLAYING or gun.aiming:
		return
	if _chasing:
		_tick_chase(delta)
		return
	var p := slock.global_position
	_progress = maxf(_progress, -p.z - _skipped)

	var now_in := _section_at(p.z)
	if now_in != current:
		current = now_in
		_stream_sections()
	var here: Section = sections[current]
	if not here.built:
		return # still building (only if Slock outran the streaming)
	slock.set_grid(here.tile, here.row_z(0))
	rig.gravity_scale = slock.size * speed_of(current) # gravity scales with the block, so speed only ramps
	_release_swurms(here)

	# Once Slock is fully out of the last section's exit, wall it up: no going back.
	if current > 0 and _sealed_up_to < current - 1 and p.z + slock.size * 0.5 < here.near_edge:
		_sealed_up_to = current - 1
		sections[current - 1].seal_exit()

	if p.y < here.floor_y - FALL_DISTANCE:
		_fall(here)
		return
	gun.fly(delta)
	if slock.launching:
		return # nothing gets eaten mid-hop
	climb_ramp(here, slock)
	side_ramp(here, slock)
	_tick_steel(here, p)
	here.respawn_powerups(now, here.tile_under(p))

	var eaten := here.try_eat_pellet(p)
	match eaten:
		Section.Eaten.PELLET, Section.Eaten.GOLD:
			var gold := eaten == Section.Eaten.GOLD
			sounds.pellet()
			_pellets_eaten += 1
			_bonus += GOLD_POINTS if gold else PELLET_POINTS
			rush.ate(p, gold)
			shout.points(GOLD_POINTS if gold else PELLET_POINTS)
			time_left += GOLD_TIME if gold else PELLET_TIME
			if not gold:
				_check_gate(here)
		Section.Eaten.CLOCK:
			sounds.clock()
			_bonus += CLOCK_POINTS
			time_left += CLOCK_TIME
			rush.took(p, Color(0.4, 0.9, 1.0))
			shout.say("+%d SECONDS" % CLOCK_TIME, Color(0.1, 0.65, 1.0))
		Section.Eaten.KEY:
			sounds.key()
			_bonus += KEY_POINTS
			if not here.gate_open():
				_open_gate(here)
			rush.took(p, Color(1.0, 0.4, 1.0))
			shout.say("KEY!", Color(1.0, 0.2, 0.9), "GATE OPEN", 1.3)
		Section.Eaten.STEEL, Section.Eaten.CLEAR_DOTS, Section.Eaten.CLOSE_TRAPS, Section.Eaten.SLUG_PACK, \
				Section.Eaten.EXTRA_SLUG, Section.Eaten.LIFE:
			here.powerup_taken(now)
			_powerup(eaten, here, p)
		Section.Eaten.POWER:
			_power(p)

	for swurm in here.swurms:
		if swurm.eaten or not swurm.touches(p, slock.height):
			continue
		if now < _steel_until:
			_eat_swurm(swurm, "SMASHED")
		elif now < power_until:
			_eat_swurm(swurm, "CHOMP")
		else:
			_swurm_hit(swurm, p)

	if here.gate_open() and height <= here.index and not chase_after(here.index) and here.tile_under(p) == here.exit_tile():
		_through_gate(here) # (through a chase, that's when he lands)


func _power(p: Vector3) -> void:
	sounds.power()
	_pellets_eaten += 1
	_bonus += POWER_POINTS + height * 10
	time_left += POWER_TIME
	power_until = now + POWER_DURATION
	_chain = 0
	rush.power(p)
	shout.say("POWER!", Color(0.12, 0.35, 1.0), ("BITE IT BACK" if _chasing else "EAT THE SWURMS") + "  ·  +%d SECONDS" % POWER_TIME)


## The climb ramp's booster: heading uphill it speeds Slock up the ramp, and at the top launches it in a hop
## onto the 4th tile of the maze. (The first section's start corridor is flat: no booster.)
static func climb_ramp(here: Section, slock: Slock) -> void:
	var p := slock.global_position
	if here.index == 0 or not here.on_ramp(p):
		return
	var uphill := slock.linear_velocity.dot(Vector3.FORWARD)
	if uphill <= 0.3:
		return
	if p.z <= here.ramp_top_z():
		slock.launch(here.tile_centre(here.landing_tile()), here.tile)
	else:
		slock.boost = Vector3.FORWARD * BOOST_ACCEL
		slock.boost_limit = BOOST_SPEED


## The side ramp: slide down and it brakes you to a stop just inside the side room; head back up and its
## booster speeds you up it and launches you onto the 4th tile into the maze.
static func side_ramp(here: Section, slock: Slock) -> void:
	var p := slock.global_position
	if not here.on_side_ramp(p):
		return
	var up := here.side_uphill()
	var uphill := slock.linear_velocity.dot(up)
	if uphill > 0.3:
		if p.x * up.x >= here.side_top_x() * up.x:
			if not slock.on_flat: # coming up the ramp, not settling back onto the tile at its top
				slock.launch(here.side_landing(), here.tile)
		else:
			slock.boost = up * BOOST_ACCEL
			slock.boost_limit = BOOST_SPEED
	elif uphill < -0.3:
		slock.guide(-up, here.side_stop())


func _check_gate(here: Section) -> void:
	if here.pellets_left() == 0 and not here.gate_open():
		_open_gate(here)
		shout.say("GATE OPEN!", TEAL, "GO GO GO", 1.3)


func _open_gate(here: Section) -> void:
	here.open_gate()
	sounds.gate_open()
	rush.gate_opened(here.tile_centre(here.exit_tile()))


## Through a gate: a floor higher, a time bonus, and the blocks (and Slock) get smaller.
func _through_gate(here: Section) -> void:
	var i := here.index
	height = i + 1
	_bonus += FLOOR_POINTS * height
	time_left += time_bonus(i)
	_slug_allowance += 1 # one more each gate, on top of what you carry
	slugs += _slug_allowance
	var next := Section.tile_of(i + 1)
	slock.shrink_to(minf(slock.size, next))
	rig.zoom = lerpf(1.0, next, 0.5)
	rush.through_gate(slock.global_position)
	shout.say("FLOOR %d" % height, TEAL, "+%d SECONDS  ·  SLUGS ×%d  ·  FASTER" % [time_bonus(i), slugs], 1.5)


## Touched while scared, or by Slock of Steel: eaten.
func _eat_swurm(swurm: Swurm, word: String) -> void:
	_kill_swurm(swurm, word)
	sounds.chomp(_chain > 1 and not swurm.section.any_loose(now))


## A swurm eaten (or shot, or smashed): points double with each one in a row, up to 1600, and it gives back any
## time it stole.
func _kill_swurm(swurm: Swurm, word: String) -> void:
	var points := SWURM_POINTS << mini(_chain, 3) # 200, 400, 800, 1600
	_chain += 1
	_swurms_eaten += 1
	_bonus += points
	var refund := swurm.stolen_time
	rush.splat(swurm.head_position(), now < power_until, _chain)
	time_left += SWURM_TIME + refund
	swurm.get_eaten(now, INF if _chasing else SWURM_RESPAWN)
	var back := "  ·  +%d BACK" % roundi(refund) if refund > 0.05 else ""
	shout.say("%s ×%d" % [word, _chain] if _chain > 1 else word + "!", SWURM_GREEN,
		"+%d  ·  +%d SECONDS%s" % [points, SWURM_TIME, back])


# ------------------------------------------------------------------ powerups and slugs

func _powerup(kind: Section.Eaten, here: Section, p: Vector3) -> void:
	match kind:
		Section.Eaten.STEEL:
			sounds.steel()
			_steel_until = now + STEEL_DURATION
			rush.took(p, STEEL_WHITE)
			shout.say("SLOCK OF STEEL", STEEL_WHITE, "SMASH THROUGH THE WALLS", 1.3)
		Section.Eaten.CLEAR_DOTS:
			sounds.clear_dots()
			rush.took(p, Color(0.4, 0.65, 1.0))
			shout.say("-%d DOTS" % here.remove_pellets(CLEAR_DOTS_FRACTION), Color(0.12, 0.4, 1.0))
			_check_gate(here)
		Section.Eaten.CLOSE_TRAPS:
			var closed := here.close_traps(here.tile_under(p))
			if closed > 0:
				sounds.traps_closed()
			rush.took(p, Color(0.4, 1.0, 0.45))
			shout.say("TRAPS CLOSED" if closed > 0 else "NO TRAPS HERE", SWURM_GREEN)
			_check_gate(here)
		Section.Eaten.SLUG_PACK:
			sounds.slug_pack()
			slugs += SLUG_PACK
			rush.took(p, SLUG_GOLD)
			shout.say("+%d SLUGS" % SLUG_PACK, SLUG_GOLD, "×%d" % slugs)
		Section.Eaten.EXTRA_SLUG:
			sounds.extra_slug()
			slugs += 1
			rush.took(p, SLUG_GOLD)
			shout.say("+1 SLUG", SLUG_GOLD, "×%d" % slugs)
		Section.Eaten.LIFE:
			sounds.life()
			lives += 1
			rush.took(p, Hud.RED)
			shout.say("+1 LIFE", Hud.RED, "×%d" % lives)


## Fell off: a life gone. With lives left, Slock is back at the gate this section was entered by (the start, on the
## first section), the board level, and the section just as it was; with none, the run is over.
func _fall(here: Section) -> void:
	lives -= 1
	if lives <= 0:
		_end_run("OUT OF LIVES")
		return
	slock.reset_to(here.start_position(slock.height))
	rig.reset_mouse()
	rig.snap_to_target()
	sounds.ouch()
	rush.landed_back(slock.global_position)
	shout.say("LIFE LOST", Hud.RED, "×%d LEFT" % lives, 1.3)


## Slock of Steel's look: it blinks back to jelly through the last second so the end doesn't catch you out.
func _show_steel() -> void:
	var left := _steel_until - now
	slock.set_steel(left > 0.0 and (left > 1.0 or fmod(left, 0.25) > 0.125))


## Slock of Steel: push (tilt) into an inner wall next to you and it breaks.
func _tick_steel(here: Section, p: Vector3) -> void:
	_show_steel()
	if now >= _steel_until or rig.tilt.length() < 0.25:
		return
	if here.blast_wall(here.tile_under(p) + rig.grid_step()):
		_bonus += STEEL_WALL_POINTS
		sounds.wall_break()
		rush.wall_smashed(here.tile_centre(here.tile_under(p) + rig.grid_step()))
		shout.points(STEEL_WALL_POINTS)



## First left click: the game freezes in aim mode; tilting picks the direction and the one thing it would hit glows
## red. A second left click fires; a right click backs out without spending the slug.
func _on_fire_click() -> void:
	if not _can_shoot():
		return
	if gun.aiming:
		gun.fire(_around())
		sounds.slug_fire()
		slugs -= 1
	elif slugs <= 0:
		sounds.no_slugs()
		shout.say("NO SLUGS", Gun.GREY, "", 0.7)
	else:
		gun.aim(_around())
		sounds.slug_aim()


## Not on a chase's rides, nor once the giant swurm's got him.
func _can_shoot() -> bool:
	return not _chasing or chase.on_foot()


## The walls and swurms around Slock: this floor's, or the chase's.
func _around() -> Section:
	return chase.course if _chasing else sections[current]


func _on_slug_hit(what: Slug.Hit, swurm: Swurm) -> void:
	if what == Slug.Hit.SWURM:
		sounds.swurm_shot()
		_kill_swurm(swurm, "ZAPPED")
	elif what == Slug.Hit.WALL:
		sounds.wall_break()
	elif what == Slug.Hit.MISS:
		sounds.slug_miss()


## A hit: Slock and the swurm are knocked ~3 tiles apart, and it steals a third of your time. Still touching
## inside the cooldown just pushes them apart again.
func _swurm_hit(swurm: Swurm, p: Vector3) -> void:
	slock.bounce_back(swurm.head_position(), 3.0)
	swurm.knock_back(p, now, 3)
	if now < _hit_until.get(swurm, 0.0):
		return
	_hit_until[swurm] = now + HIT_COOLDOWN
	sounds.swurm_hit()
	var stolen := time_left / 3.0
	time_left -= stolen
	swurm.stolen_time += stolen
	hud.flash()
	rush.stung(swurm.head_position())
	shout.say("-%d SECONDS" % roundi(stolen), SWURM_GREEN, "SWURMED", 1.0)
