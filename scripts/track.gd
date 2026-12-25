extends Node3D
## The endless track: a chase (chase.gd) that never ends, in a scene of its own (open track.tscn, F6), for trying out what
## the ones in the game are made of. It's made up at random, each stage longer and sillier than the last. Being swallowed
## costs a life, and there are three; falling only lets the giant swurm catch up.
## R (Y on a controller) runs the same track again, N a new one, and H (up on the D-pad) one that starts off harder.

const START_HEIGHT := 3.0
const LIVES := 3
const SWURM_GOLD := 5
const BITE_GOLD := 25
const ENDED := 0.8                # seconds after the end before a button starts again
const HARDER := 3                 # stages each press of H skips

var chase: Chase
var slock: TrackSlock
var rig: Chase.Crane
var sounds: Chase.Racket
var rush: Chase.Comet
var shout: Shout
var hud: Hud
var level := 1                    # which stage it started at
var luck := 0                     # the track's own seed
var gold := 0
var best := 0
var lives := LIVES

var _building := true
var _paused := false
var _now := 0.0
var _power_until := 0.0
var _chain := 0
var _done_at := 0.0
var _what: Label
var _far_label: Label
var _gap: Label


func _ready() -> void:
	var night := Night.new()
	add_child(night)
	for blocks in night._city: # each stage brings its own
		blocks.visible = false
	add_child(Pad.new())
	sounds = Chase.Racket.new()
	add_child(sounds)
	sounds.start_music()
	slock = TrackSlock.new()
	add_child(slock)
	slock.ramp_cue.connect(sounds.ramp)
	rig = Chase.Crane.new()
	rig.target = slock
	add_child(rig)
	rush = Chase.Comet.new(slock, rig)
	add_child(rush)
	shout = Shout.new()
	shout.target = slock
	rig.add_child(shout)
	_build_hud()
	for node in [slock, rig, rush, shout, sounds]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
	process_mode = Node.PROCESS_MODE_ALWAYS
	Chase.warm_up(self)
	_begin(randi())


## A track from the start: the same one again, if `track_luck` is the same.
func _begin(track_luck: int) -> void:
	_building = true
	_set_paused(false)
	luck = track_luck
	if chase != null:
		chase.let_go()
		chase.queue_free()
	slock.freeze = true # until there's a floor again
	chase = Chase.new(slock, rig, sounds, rush, shout)
	chase.process_mode = Node.PROCESS_MODE_PAUSABLE
	chase.ate_gold.connect(_on_ate_gold)
	chase.ate_power.connect(_on_ate_power)
	chase.ate_swurm.connect(_on_ate_swurm)
	chase.bit.connect(_on_bit)
	chase.swallowed.connect(_on_swallowed)
	chase.passed.connect(_on_passed)
	add_child(chase)
	chase.add_stage(TrackPlan.make(level, luck, Vector2i.ZERO, START_HEIGHT, 0.0, true))
	while not chase.course.finished:
		await get_tree().process_frame
	gold = 0
	lives = LIVES
	_now = 0.0
	_power_until = 0.0
	_chain = 0
	shout.clear()
	slock.set_size_immediate(1.0)
	slock.set_grid(1.0, 0.0)
	slock.freeze = false
	rig.gravity_scale = Main.speed_of(0)
	rig.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	chase.start(false)
	_building = false
	_next_stage()


func _next_stage() -> void:
	var plan := chase.course.plan
	var end := plan.rides[-1].end
	chase.add_stage(TrackPlan.make(plan.level + 1, luck, Vector2i(roundi(end.x), roundi(-end.z)), end.y, plan.s1, false))


func _physics_process(delta: float) -> void:
	if not (_building or _paused or chase.lost):
		chase.tick(delta, _now, _power_until - _now)


func _on_passed() -> void:
	_next_stage()
	shout.say("STAGE %d" % chase.course.plan.level, Main.TEAL, "IT GETS WORSE", 1.2)


func _on_ate_gold(p: Vector3) -> void:
	gold += 1
	sounds.pellet()
	rush.ate(p, true)


func _on_ate_power(p: Vector3) -> void:
	sounds.power()
	rush.power(p)
	_power_until = _now + Main.POWER_DURATION
	_chain = 0
	shout.say("POWER!", Color(0.12, 0.35, 1.0), "BITE IT BACK")


func _on_ate_swurm(swurm: Swurm) -> void:
	_chain += 1
	gold += SWURM_GOLD
	rush.splat(swurm.head_position(), true, _chain)
	sounds.chomp(_chain > 1 and not swurm.section.any_loose(_now))
	shout.say("CHOMP!" if _chain == 1 else "CHOMP ×%d" % _chain, Main.SWURM_GREEN, "+%d GOLD" % SWURM_GOLD)
	swurm.get_eaten(_now, INF)


func _on_bit() -> void:
	_power_until = minf(_power_until, _now + 1.0)
	gold += BITE_GOLD
	shout.say("YOU BIT IT!", Color(0.3, 0.55, 1.0), "+%d GOLD" % BITE_GOLD, 1.6)


func _on_swallowed() -> void:
	lives -= 1
	if lives > 0:
		shout.say("SWALLOWED!", Main.SWURM_GREEN, "1 LIFE LEFT" if lives == 1 else "%d LIVES LEFT" % lives, Chase.EATEN)
		return
	chase.lost = true
	_done_at = _now
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var far := roundi(chase.me)
	var record := far > best
	best = maxi(best, far)
	shout.clear()
	shout.say("SWALLOWED!", Main.SWURM_GREEN, "%d M   ·   STAGE %d   ·   GOLD %d   ·   %s" % [far, chase.course.plan.level, gold,
		"YOUR BEST YET" if record else "BEST %d M" % best], INF)


func _set_paused(on: bool) -> void:
	_paused = on
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or (chase != null and chase.lost) else Input.MOUSE_MODE_CAPTURED
	if on:
		var choices: Array[String] = ["RESUME", "RESTART", "QUIT"]
		hud.show_pause("THE ENDLESS TRACK", choices)
	else:
		hud.show_title() # (nothing of the HUD's)


func _on_chosen(what: String) -> void:
	match what:
		"RESUME":
			_set_paused(false)
		"RESTART":
			_begin(luck)
		"QUIT":
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if _building or not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.keycode if event is InputEventKey else KEY_NONE
	var button: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if key == KEY_R or button == JOY_BUTTON_Y:
		_begin(luck)
	elif key == KEY_N:
		_begin(randi())
	elif key == KEY_H or button == JOY_BUTTON_DPAD_UP:
		level = level + HARDER if level < 1 + HARDER * 5 else 1 # and round to the start again
		_begin(randi())
	elif key == KEY_ESCAPE or button == JOY_BUTTON_START or (_paused and button == JOY_BUTTON_B):
		_set_paused(not _paused)
	elif chase.lost and _now - _done_at > ENDED and (key in [KEY_ENTER, KEY_KP_ENTER] or button == JOY_BUTTON_A
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		_begin(randi())


func _process(delta: float) -> void:
	if _building or _paused:
		return
	_now += delta
	var power := maxf(0.0, _power_until - _now)
	rush.show_state(power, 0.0, INF)
	chase.frame(delta, _now, power)
	_what.text = "" if chase.lost else "STAGE %d   ·   LIVES ×%d" % [chase.course.plan.level, lives]
	_far_label.text = "" if chase.lost else "%d M" % roundi(chase.me)
	_gap.text = "" if chase.lost or not chase.started else \
		("BITE IT!  %d M BEHIND   %d" % [chase.gap(), ceili(power)] if power > 0.0 else "MEGASWURM  %d M BEHIND" % chase.gap())
	_gap.modulate = Color(0.45, 0.65, 1.0) if power > 0.0 else Main.SWURM_GREEN.lerp(Color(1.0, 0.2, 0.12), chase.near)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_what = _label(layer, 20, Color.WHITE, 8)
	_far_label = _label(layer, 38, Hud.PELLET_CREAM, 32)
	_gap = _label(layer, 20, Color.WHITE, 82)
	hud = Hud.new()
	hud.chosen.connect(_on_chosen)
	add_child(hud)


## In the HUD's style (hud.gd), across the screen this far from its top.
func _label(on: Node, size: int, color: Color, top: float) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://fonts/slock.ttf"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.07, 0.85))
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_top = top
	on.add_child(l)
	return l
