class_name Chase
extends Node3D
## A chase: track that swirls up out of the city just ahead of Slock, and a giant swurm that comes after him along it, eating
## it. There's one after every third floor of the game (main.gd), and the endless track (track.gd) is one that never ends.
## It's made of stages (track_plan.gd thinks one up, track_course.gd builds it): rides with mini mazes between them. Whatever
## slides onto a ride gets round it. A mini maze has to be worked out, and there are vents in it to fall down: that puts him
## back at its start, while the giant swurm comes on. It gets to the far end of a maze in so many seconds
## (TrackPlan.Maze.par), however far behind it was. If it gets him, he's back at the start of the maze, with it sent back
## too. A power pellet turns it blue, and then if it gets to him it's him that does the biting.
## Whoever wants one adds a stage and calls start(), then tick() every physics frame and frame() every frame. This says what
## happens in it; what that's worth, and what it costs, is up to them (the signals).

signal ate_gold(p: Vector3)
signal ate_power(p: Vector3)
signal ate_swurm(swurm: Swurm)    # a little one (or steel went through it) ...
signal bit                        # ... or a bite out of the giant one
signal swallowed                  # it's got him. He comes back by himself, unless `lost` is set
signal passed                     # off the end of a stage, and down on whatever's next

const LEASH := 45.0               # it's never further behind than this ...
const HEAD_START := 26.0          # ... and starts this far back
const PACE := 8.0                 # how fast it goes, blocks/s ...
const PACE_STEP := 0.7            # ... faster every level ...
const PACE_TOP := 18.0            # ... but no faster than this ...
const HURRY_FROM := 16.0          # ... unless it's this far behind: then it hurries, this much faster for every block
const HURRY := 0.5
const MOUTH := 1.3                # how near it has to get
const GAINS := 5.0                # what a little swurm's sting costs him
const MERCY := 11.0               # after a fall, it's at least this far back ...
const ANOTHER_GO := 0.55          # ... and, after a bite too, at least this much of the maze's time left
const LAST_GASP := 0.6            # the time's never less than this, seconds
const EATEN := 1.3                # seconds from being swallowed to being back
const BITE := 40.0                # how far biting it sets it back
const LOOK_AHEAD := 24.0          # the track comes together this far ahead of him ...
const LOOK_AHEAD_SPEED := 0.9     # ... and this many seconds further
const BUILD_PACE := 70.0          # how fast it can, blocks/s
const FALLEN := 5.0               # this far under the floor he's lost
const SUCK := 9.0                 # how hard a vent draws him to its middle on the way down
const LAST_LEAP := 34.0           # how fast it comes when he's got away, and throws itself off the end after him ...
const LOST_SIGHT := 40.0          # ... until it's this far past it

var course: TrackCourse           # the stage he's on
var next: TrackCourse             # ... and the one after, if there is one
var monster := Megaswurm.new()
var me := 0.0                     # how far along Slock is
var jaws := 0.0                   # ... and the giant swurm
var near := 0.0                   # how much it's breathing down his neck, 0..1
var started := false              # he's got going, and so has it
var waiting := true               # start() hasn't been called yet: he's `me` short of it
var lost := false                 # he's not coming back
var over := false                 # he's off the end of it

var _slock: TrackSlock
var _rig: Crane
var _sounds: Racket
var _rush: Comet
var _shout: Shout
var _old: Array[TrackCourse] = [] # stages he's left, that it hasn't finished eating
var _route_at := PackedVector3Array()
var _route_up := PackedVector3Array()
var _route_s := PackedFloat32Array()
var _from := 0.0                  # the giant swurm waits for him to get going from here
var _now := 0.0
var _built := -1e6
var _floor := 0.0                 # how high the floor was last time he was on it
var _maze: TrackPlan.Maze         # the last one he's been in ...
var _maze_left := 0.0             # ... and how long until the giant swurm's at its far end
var _maze_seen := false
var _back_at := INF               # when he's coming back from being swallowed
var _hit_until := {}
var _munch := 0.0
var _burst := 0.0


func _init(slock: TrackSlock, rig: Crane, sounds: Racket, rush: Comet, shout: Shout) -> void:
	_slock = slock
	_rig = rig
	_sounds = sounds
	_rush = rush
	_shout = shout
	_slock.rode.connect(_on_rode)
	monster.visible = false
	add_child(monster)


## So the first real ones don't make it stutter: a bit of tunnel, never shown, and every explosion, too small to see.
static func warm_up(on: Node) -> void:
	var tunnel := MeshInstance3D.new()
	tunnel.mesh = TrackCourse.vault(1.0)
	tunnel.visible = false
	on.add_child(tunnel)
	for kind: BlockBurst.Kind in BlockBurst.Kind.values():
		var burst := BlockBurst.new()
		burst.kind = kind
		burst._s = 0.01
		on.add_child(burst)


## Start building a stage, and lay the giant swurm's way through it. The first is where he is; another comes after it.
func add_stage(plan: TrackPlan) -> void:
	var stage := TrackCourse.new(plan)
	add_child(stage)
	if course == null:
		course = stage
	else:
		next = stage
	var last := plan.rides[-1]
	for spot: Array in plan.line:
		if not _route_s.is_empty() and spot[2] <= _route_s[-1]:
			continue
		if plan.is_between() and spot[2] > last.from + last.length * Trick.RAMP:
			break # it can't fly
		_route_at.append(spot[0] - spot[1] * Trick.RIDE)
		_route_up.append(spot[1])
		_route_s.append(spot[2])


## Off he goes: on foot from its very start, or (`flying`) he's on his way in.
func start(flying: bool) -> void:
	waiting = false
	monster.visible = true
	jaws = -HEAD_START
	_slock.course = course
	if not flying:
		me = 0.0
		_built = -4.0
		_put_at(course.rest_before(0.0)[0])
		_run()


func _run() -> void:
	_shout.say("RUN!", Main.SWURM_GREEN, "IT EATS EVERYTHING", 1.8)


## Before it goes: Slock's his own again.
func let_go() -> void:
	_slock.get_off()
	_slock.course = null
	if _back_at < INF:
		_reappear()


## Whether he's down on the track, his own Slock: not on a ride, being swallowed, or off the end of it.
func on_foot() -> bool:
	return not waiting and not over and _slock.riding == null and _back_at == INF


## How far behind him it is.
func gap() -> int:
	return maxi(0, roundi(me - jaws))


## Where `s` along the track is: on the floor there, facing on along it. Before the start: down in the city; past the end:
## a leap, and down into it again.
func route(s: float) -> Transform3D:
	if s < 0.0:
		return Transform3D(Basis(Vector3.RIGHT, 0.64), _route_point(s))
	var before := _route_point(s - 1.3)
	var after := _route_point(s + 1.3)
	var way := (after - before).normalized() if after.distance_to(before) > 0.01 else Vector3.FORWARD
	var up := _route_up[clampi(_route_s.bsearch(s), 0, _route_s.size() - 1)]
	var side := way.cross(up).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	return Transform3D(Basis(side, side.cross(way), -way), (before + after + _route_point(s) * 2.0) * 0.25)


func _route_point(s: float) -> Vector3:
	if s <= 0.0:
		return _route_at[0] + Vector3(0, s * 0.75, -s)
	var past := s - _route_s[-1]
	if past > 0.0:
		return _route_at[-1] + Vector3(0, 0.45 * past - 0.04 * past * past, -past * 0.8)
	var i := clampi(_route_s.bsearch(s), 1, _route_s.size() - 1)
	return _route_at[i - 1].lerp(_route_at[i], clampf((s - _route_s[i - 1]) / (_route_s[i] - _route_s[i - 1]), 0.0, 1.0))


## Slock on the floor at `p`, on a level board.
func _put_at(p: Vector3) -> void:
	_slock.reset_to(p + Vector3.UP * (_slock.height * 0.5 + 0.02))
	_floor = p.y
	_rig.cut_to(course.view_at(me))
	_rig.reset_mouse()
	_rig.snap_to_target()
	_rush.settle()


# ------------------------------------------------------------------ the rules

## Every physics frame of it. `power` is how long he can bite for, and in `steel` he goes through little swurms.
func tick(delta: float, now: float, power: float, steel := false) -> void:
	_now = now
	var p := _slock.global_position
	course.work_vents(now, delta)
	if next != null and next.finished:
		next.work_vents(now, delta)
	if _back_at < INF:
		if now >= _back_at:
			_come_back()
		return
	if _slock.riding != null:
		me = _slock.ridden()
	else:
		var s := course.along(p)
		if s >= 0.0:
			me = s
	if not started and me > _from + 0.8:
		started = true
	_hunt(delta, power)
	if _back_at < INF:
		return
	for i in course.take_gold(p):
		ate_gold.emit(p)
	if _slock.riding != null:
		return # nothing else gets at him in the air
	if _slock.grounded:
		_floor = p.y
	if p.y < _floor - FALLEN:
		_fell()
		return
	if p.y < _floor - 0.4 and not _slock.grounded: # down a vent
		var to := (course.tile_centre(course.tile_under(p)) - p) * SUCK
		_slock.linear_velocity = Vector3(to.x, _slock.linear_velocity.y, to.z)
	var push := course.booster(p)
	if not push.is_empty() and _slock.linear_velocity.dot(push[0]) > 0.3:
		_slock.boost = push[0] * Main.BOOST_ACCEL
		_slock.boost_limit = push[1]
	if course.take_power(p):
		ate_power.emit(p)
	for swurm in course.swurms:
		if swurm.eaten or not swurm.visible or not swurm.touches(p, _slock.height):
			continue
		if power > 0.0 or steel:
			ate_swurm.emit(swurm)
		else:
			_stung(swurm, p)


## The giant swurm comes on. Blue, it can't stop itself: wait for it, and it's Slock that bites. (Not on a trick, though.)
func _hunt(delta: float, power: float) -> void:
	if not started:
		return
	var behind := me - jaws
	var pace := minf(PACE + PACE_STEP * (course.plan.level - 1), PACE_TOP) + HURRY * maxf(0.0, behind - HURRY_FROM)
	var maze := course.plan.maze_at(me) if _slock.riding == null else null
	if maze == null and _maze != null and me < _maze.s1: # put back just outside it: the time's still running
		maze = _maze
	if maze != null and maze != _maze:
		_maze = maze
		_maze_left = maze.par
		if not _maze_seen:
			_maze_seen = true
			_shout.say("FIND THE WAY OUT", Main.TEAL, "MIND THE VENTS", 1.5)
	if maze != null:
		_maze_left = maxf(_maze_left - delta, LAST_GASP)
		pace = maxf(0.0, maze.s1 - jaws) / _maze_left
	jaws = maxf(jaws + pace * delta, me - LEASH)
	if behind > MOUTH or _slock.riding != null:
		return
	if power > 0.0:
		_bite()
	else:
		_swallow()


func _bite() -> void:
	var at := monster.mouth()
	jaws -= BITE
	_more_time()
	_sounds.chomp(true)
	for i in 5:
		_rush.splat(at + Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5)), true, 4)
	_rush.shake(1.0)
	_slock.bounce_back(at, 4.0)
	bit.emit()


func _fell() -> void:
	var rest := course.rest_before(me)
	me = rest[1]
	jaws = minf(jaws, me - MERCY)
	_more_time()
	_sounds.ouch()
	_put_at(rest[0])
	_rush.landed_back(_slock.global_position)
	_shout.say("DROPPED!", Hud.RED, "IT'S CATCHING UP", 1.0)


## After a bite or a fall: at least this much of the mini maze's time to get
## out of it, or the giant would make up the ground at once.
func _more_time() -> void:
	if _maze != null and me < _maze.s1:
		_maze_left = maxf(_maze_left, _maze.par * ANOTHER_GO)


func _stung(swurm: Swurm, p: Vector3) -> void:
	_slock.bounce_back(swurm.head_position(), 3.0)
	swurm.knock_back(p, _now, 3)
	if _now < _hit_until.get(swurm, 0.0):
		return
	_hit_until[swurm] = _now + Main.HIT_COOLDOWN
	jaws = minf(jaws + GAINS, maxf(jaws, me - 4.0))
	_sounds.swurm_hit()
	_rush.stung(swurm.head_position())
	_shout.say("SWURMED", Main.SWURM_GREEN, "IT'S CATCHING UP")


func _on_rode(trick: Trick) -> void:
	if waiting or course == null:
		return
	if trick == course.plan.fly_in:
		_run()
		return
	if trick.title != "" and (next != null or trick != course.plan.rides[-1]): # (landing on a floor has its own)
		_shout.say(trick.title, trick.color * 1.8, "", 0.7)
		_rush.shake(0.35)
	if trick != course.plan.rides[-1]:
		return
	if next != null:
		_old.append(course)
		course = next
		next = null
		_slock.course = course
	else:
		over = true
		_slock.course = null
	passed.emit()


func _swallow() -> void:
	_back_at = _now + EATEN
	_rig.input_enabled = false
	var at := _slock.global_position
	monster.lunge(at)
	monster.gulp()
	_sounds.ouch()
	_sounds.chomp(true)
	for i in 4:
		_rush.splat(at + Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1)), false, 1)
	_rush.shake(1.2)
	_slock.visible = false
	_slock.freeze = true
	swallowed.emit()


## Spat out: back at the last safe place, with the giant swurm sent back too.
func _come_back() -> void:
	var rest := course.rest_before(me)
	me = rest[1]
	jaws = me - HEAD_START
	_from = me
	started = false
	if _maze != null:
		_maze_left = _maze.par
	_rig.input_enabled = true
	_reappear()
	_put_at(rest[0])
	_rush.landed_back(_slock.global_position)


func _reappear() -> void:
	_back_at = INF
	monster.reach = Vector3.ZERO
	_slock.visible = true
	_slock.freeze = false


# ------------------------------------------------------------------ what you see

## Every frame of it, and before he gets there, and for a while after he's gone.
func frame(delta: float, now: float, power: float) -> void:
	_now = now
	if over:
		jaws = minf(jaws + LAST_LEAP * delta, course.plan.s1 + LOST_SIGHT)
		monster.visible = jaws < _route_s[-1] + LOST_SIGHT
	_come_together(delta)
	if waiting:
		return
	course.slime.set_now(now)
	for swurm in course.swurms:
		if not swurm.visible and not swurm.eaten and course.plan.den_s + 6.0 < _built - 13.0 and jaws < course.plan.den_s:
			swurm.visible = true
			swurm.release_at(now)
		swurm.mood = Main.swurm_mood(power, now)
		swurm.tick(delta, now)
		if jaws > course.plan.den_s + 6.0: # eaten itself
			swurm.visible = false
	near = clampf(1.0 - (me - jaws - 4.0) / 22.0, 0.0, 1.0) if started else 0.0
	monster.scared = power > 0.0 and not over
	monster.place(route, jaws, near, now)
	if over:
		return
	_eat(delta)
	if _back_at < INF:
		_rig.circle(monster.mouth(), delta)
	else:
		_rig.ease_to(course.view_at(me), delta, near, monster.mouth())


## The track comes together ahead of him and apart where it's been eaten.
func _come_together(delta: float) -> void:
	var to := me + LOOK_AHEAD + (0.0 if waiting else _slock.linear_velocity.length() * LOOK_AHEAD_SPEED)
	_built = to if _built < -1e5 else maxf(_built, move_toward(_built, to, BUILD_PACE * delta))
	var gone := -1e6 if waiting else jaws - 1.0
	TrackLook.set_reach(_built, gone, me if _slock.riding != null else -1e6)
	for stage in _old + [course, next]:
		if stage != null and stage.finished:
			stage.keep_up(_built, gone, _slock.global_position, delta)
	if not _old.is_empty() and _old[0].plan.s1 < jaws - 60.0:
		_old.pop_front().queue_free()


## It makes a noise about it, and a mess.
func _eat(delta: float) -> void:
	var behind := me - jaws
	if _back_at < INF or not started or jaws < 0.0 or behind > 45.0:
		return
	_munch -= delta
	if _munch <= 0.0:
		_munch = randf_range(0.28, 0.42)
		_sounds.munch(1.0 - behind / 45.0)
		if behind < 14.0:
			_rush.shake(0.25 * (1.0 - behind / 14.0))
	_burst -= delta
	if _burst <= 0.0:
		_burst = 0.22
		BlockBurst.spawn(self, monster.mouth() + Vector3(randf_range(-1.5, 1.5), -1.0, randf_range(-1.5, 1.5)), 1.3)


## The game's camera, which in a chase also leans down and draws back to show off each bit of track (TrackPlan.views), keeps
## most of a ride or a mini maze in sight instead of chasing him round it, and draws back for the giant swurm. It never rolls
## over.
class Crane extends TiltRig:
	const HOLD := 0.65            # how much of the way to the middle of a mini maze it looks
	const FURTHEST := 17.0        # how far ahead it looks on a ride, at most: he's got to be in the picture

	var _ahead := Vector3.ZERO
	var _home := Vector2(yaw, pitch) # how it looks at the rest of the game

	## Back to how it looks at the rest of the game: at once, or a bit at a time.
	func go_home(delta := INF) -> void:
		var f := 1.0 - exp(-2.2 * delta)
		yaw = lerpf(yaw, _home.x, f)
		pitch = lerpf(pitch, _home.y, f)
		_ahead = _ahead.lerp(Vector3.ZERO, f)

	func cut_to(view: Array) -> void:
		yaw = view[0]
		pitch = view[1]
		zoom = view[2]
		_ahead = view[3] if view.size() < 5 else (view[4] - target.global_position) * HOLD

	## `near` is how much it wants the giant swurm in the picture too (0..1), whose mouth is `there`.
	func ease_to(view: Array, delta: float, near: float, there: Vector3) -> void:
		var f := 1.0 - exp(-2.2 * delta)
		yaw = lerpf(yaw, view[0], f)
		pitch = lerpf(pitch, view[1], f)
		var maze := view.size() > 4
		zoom = lerpf(zoom, view[2] * (1.0 + (0.12 if maze else 0.45) * near), f)
		var rider := target as TrackSlock
		var ahead: Vector3 = view[3]
		var on := rider.riding
		if on != null: # towards the middle of it, and on where it's going
			ahead = ((on.middle - rider.global_position) * Vector3(0.75, 0.8, 0.75) + on.leaving * 2.0).limit_length(FURTHEST)
		elif maze:
			ahead = (view[4] - rider.global_position) * HOLD
		else:
			ahead = ahead.lerp((there - rider.global_position).limit_length(8.0) * 0.6, near)
		_ahead = _ahead.lerp(ahead, 1.0 - exp(-(6.0 if on != null or maze else 2.2) * delta))

	## Round and round the giant swurm, once it's had him.
	func circle(there: Vector3, delta: float) -> void:
		var f := 1.0 - exp(-1.8 * delta)
		yaw += 26.0 * delta
		pitch = lerpf(pitch, 24.0, f)
		zoom = lerpf(zoom, 1.15, f)
		_ahead = _ahead.lerp(there - target.global_position, f)

	func _peek() -> Vector3:
		return super() + _ahead


## The game's speed effects, for a Slock who might be upside down.
class Comet extends Rush:
	var _rode := false

	func _physics_process(delta: float) -> void:
		var riding := (slock as TrackSlock).riding != null
		if riding or _rode: # turning over isn't running into something
			_last_p = slock.global_position
			_last_v = slock.linear_velocity
		else:
			super(delta)
		_rode = riding

	func _up() -> Vector3:
		return (slock as TrackSlock).up


## The game's sounds, and the giant swurm eating the track: its walls breaking, slow and deep.
class Racket extends Sounds:
	const MUNCH_VOLUME := 0.3

	var _munches: Array[AudioStreamPlayer] = []
	var _turn_of := 0

	func _ready() -> void:
		super()
		for i in 3:
			var p := AudioStreamPlayer.new()
			add_child(p)
			_munches.append(p)

	## `near` is 0 (far off) .. 1 (right behind him).
	func munch(near: float) -> void:
		_turn_of = (_turn_of + 1) % _munches.size()
		_play(_munches[_turn_of], _walls.pick_random(), MUNCH_VOLUME * lerpf(0.12, 1.0, near * near), randf_range(0.42, 0.55))
