extends SceneTree
## Records a run of the real game for the website's film, played by an autopilot: it eats its way round the first
## section, fires a slug at a wall when it can, hunts the swurms while they're blue, fetches the key from the side room,
## and goes through the gate and up the ramp into the next section. It tilts the board the way a person does: its hand
## takes time to get from one lean to the next, and it looks ahead, so the maze swings smoothly. Same course as the
## site's (seed 20261005). Godot's movie maker writes the video, sound and all:
##   godot --path . --disable-vsync --write-movie run.avi --fixed-fps 60 --script website/tools/record_run.gd
## then encode it for the web (see website/README.md).

const SEED := 20261005
const LENGTH := 40.0              # seconds of play recorded
const HUNT := 6.0                 # seconds of eating before it goes for the key
const SHOTS := [3.0, 21.0, 29.0]  # when it looks for a wall or a swurm to fire at

var main: Node


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_start.call_deferred()


func _start() -> void:
	for i in 3:
		await process_frame
	# Straight into play, past the title.
	main.intro.free()
	main.intro = null
	main.slock.visible = true
	main.rig.make_current()
	# The site's course instead of a random one.
	for s in main.sections.values():
		s.free()
	main.sections.clear()
	main.seed = SEED
	seed(SEED)
	main._stream_sections(true)
	var first: Section = main.sections[0]
	main.slock.set_size_immediate(first.tile)
	main.slock.set_grid(first.tile, first.row_z(0))
	main.slock.reset_to(first.start_position(main.slock.height))
	main.rig.snap_to_target()
	main._begin()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # (whoever is recording may want it)
	var pilot := Pilot.new()
	pilot.main = main
	pilot.process_priority = -100 # before the tilt rig reads its input
	root.add_child(pilot)


class Pilot extends Node:
	const HAND := 0.28            # seconds the hand takes to get to a new lean, easing off and easing in
	const TURN := 3               # a corner's worth of tiles: it goes a little further to keep going straight
	const AHEAD := 14             # tiles of route it keeps planned
	const STOPPING := 17.0        # tiles/s²: how quickly the brake stops Slock
	const CORNER := 7.0           # tiles/s it can turn off at where there's no wall to stop it going past
	const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

	var main: Node
	var route: Array[Vector2i] = [] # the tiles ahead, from Slock's own
	var _for := ""                  # what the route is for, and in which section
	var _planned := 0.0
	var _hand := Vector2.ZERO
	var _moving := Vector2.ZERO     # the hand's own speed
	var _brake := 0.0
	var _shots := SHOTS.duplicate()
	var _aimed := 0.0               # seconds it has been aiming (the game stands still)
	var _aim := Vector2i.ZERO
	var _said := -1                 # the last second it reported progress

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(delta: float) -> void:
		var now: float = main.now
		if now > LENGTH or main.state != Main.State.PLAYING:
			get_tree().quit()
			return
		var here: Section = main.sections[main.current]
		if main.gun.aiming:
			_aimed += delta
			_reach(_toward(_aim) * 0.8, delta)
			if _aimed > 1.0:
				main._on_fire_click()
			return
		_reach(_want(here, now), delta)
		_brake = 1.0 if _must_brake(here) else 0.6 if _too_fast_to_turn(here) else 0.0
		if not _shots.is_empty() and now > _shots[0] and main.slugs > 0 and not main.slock.launching:
			_aim = _to_hit(here)
			if _aim != Vector2i.ZERO:
				_shots.pop_front()
				_aimed = 0.0
				main._on_fire_click()
		if int(now) != _said and int(now) % 4 == 0:
			_said = int(now)
			print("%2ds  section %d  lives %d  score %d" % [_said, main.current, main.lives, main.score()])

	func _physics_process(_delta: float) -> void:
		main.slock.brake = _brake

	## Move the hand towards `want`: it speeds up and slows down (a critically damped spring), and never jumps.
	func _reach(want: Vector2, delta: float) -> void:
		var omega := 2.0 / HAND
		var x := omega * delta
		var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
		var gap := _hand - want
		var push := (_moving + omega * gap) * delta
		_moving = (_moving - omega * push) * e
		_hand = want + (gap + push) * e
		main.rig.using_pad = false
		main.rig._mouse = _hand.limit_length(1.0)

	## Where it wants the board: down the way its route goes where Slock will be by the time the hand gets there.
	func _want(here: Section, now: float) -> Vector2:
		var slock: Slock = main.slock
		if slock.launching:
			return Vector2.ZERO
		var at := here.tile_under(slock.global_position)
		var goal := _goal(here, now)
		if goal == "exit" and at == here.exit_tile():
			return _toward(Vector2i(0, 1)) # through, and on up the ramp into the next section
		var what := "%s %d" % [goal, here.index]
		var i := route.find(at)
		if i > 0:
			route = route.slice(i)
		if i < 0 or what != _for or (goal == "swurm" and now > _planned + 0.4):
			route = [at]
		_for = what
		if route.size() < AHEAD:
			_plan(here, goal)
			_planned = now
		if route.size() < 2:
			return Vector2.ZERO
		var speed: float = slock.linear_velocity.length() / here.tile
		var k := mini(int(speed * HAND + _into_tile(here, at)), route.size() - 2)
		var d := route[k + 1] - route[k]
		var run := 1
		while k + run + 1 < route.size() and route[k + run + 1] - route[k + run] == d:
			run += 1
		return _toward(d) * lerpf(0.72, 1.0, clampf((run - 1) / 4.0, 0.0, 1.0))

	## How far Slock has got from its tile's centre towards the next, in tiles.
	func _into_tile(s: Section, at: Vector2i) -> float:
		var off: Vector3 = main.slock.global_position - s.tile_centre(at)
		var step := route[1] - route[0]
		return clampf((off.x * step.x - off.z * step.y) / s.tile, 0.0, 0.5)

	## The way to fire: at a swurm if there's one in line, or an inner wall a few tiles off (the one nearest to the way
	## it's leaning, not to swing the board about); none if there's neither.
	func _to_hit(s: Section) -> Vector2i:
		var from := s.tile_under(main.slock.global_position)
		var wall := Vector2i.ZERO
		var ways := DIRS.duplicate()
		ways.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _toward(a).dot(_hand) > _toward(b).dot(_hand))
		for d: Vector2i in ways:
			for i in range(1, 7):
				var t := from + d * i
				if i > 1 and _swurm_at(s, t):
					return d
				if s.tile_at(t.x, t.y) == Section.WALL:
					if i > 1 and i < 5 and s.is_inner_wall(t) and wall == Vector2i.ZERO:
						wall = d
					break
		return wall

	## Whether Slock's running at a hole, an edge or the side ramp too fast to stop later, or leaning over one.
	func _must_brake(s: Section) -> bool:
		var slock: Slock = main.slock
		var at := s.tile_under(slock.global_position)
		if slock.launching or s.index != main.current or (_for.begins_with("exit") and at.x == s.exit_tile().x):
			return false # (or it's on its way out)
		var v := slock.linear_velocity / s.tile
		var step := Vector2i(signi(roundi(v.x)), 0) if absf(v.x) > absf(v.z) else Vector2i(0, -signi(roundi(v.z)))
		var leaning: Vector2i = main.rig.grid_step()
		if step == Vector2i.ZERO:
			step = leaning
		var fast := maxf(absf(v.x), absf(v.z))
		var off := (slock.global_position - s.tile_centre(at)) / s.tile
		var into := off.x * step.x - off.z * step.y
		for k in range(1, 9):
			var t := at + step * k
			if s.tile_at(t.x, t.y) == Section.WALL:
				return false
			if s.tile_at(t.x, t.y) == Section.FLOOR and (_walkable(s, t, _for.get_slice(" ", 0)) or t == s.exit_tile()):
				continue
			var room := k - into - 0.75 # to the last tile's centre, and a bit
			return fast * fast / (2.0 * STOPPING) + fast * 0.04 > room and (leaning == step or fast > 2.0)
		return false

	## Whether it would shoot past the next corner on its route.
	func _too_fast_to_turn(s: Section) -> bool:
		if main.slock.launching or route.size() < 3 or route[0] != s.tile_under(main.slock.global_position):
			return false
		var step := route[1] - route[0]
		var v: Vector3 = main.slock.linear_velocity / s.tile
		var fast := v.x * step.x - v.z * step.y
		var i := 1
		while i + 1 < route.size() and route[i + 1] - route[i] == step:
			i += 1
		var past := route[i] + step
		if i + 1 == route.size() or s.tile_at(past.x, past.y) != Section.FLOOR:
			return false
		return fast * fast > CORNER * CORNER + STOPPING * maxf(0.0, i - _into_tile(s, route[0]) - 0.5)

	## What it's after: food, the swurms while they're blue, the key (in the side room), or the way out once the gate's open.
	func _goal(here: Section, now: float) -> String:
		if here.index == 0 and here.gate_open():
			return "exit"
		var at := here.tile_under(main.slock.global_position)
		var in_maze: bool = here.tile_at(at.x, at.y) != Section.FLOOR or here.levels[at.x][at.y] not in [Section.Level.LOW, Section.Level.SIDE]
		if in_maze and main.power_until - now > 1.5 and here.swurms.any(func(w: Swurm) -> bool: return not w.eaten):
			return "swurm"
		if here.index == 0 and now > HUNT and Section.Eaten.KEY in here.pellets.values():
			return "key"
		return "food"

	func _walkable(s: Section, t: Vector2i, goal: String) -> bool:
		if s.tile_at(t.x, t.y) != Section.FLOOR:
			return false
		var level: int = s.levels[t.x][t.y]
		if level in [Section.Level.LOW, Section.Level.SIDE]:
			return goal not in ["food", "swurm"]
		if t == s.exit_tile():
			return s.gate_open()
		return true

	func _swurm_at(s: Section, t: Vector2i) -> bool:
		return s.swurms.any(func(w: Swurm) -> bool: return not w.eaten and s.tile_under(w.head_position()) == t)

	func _wanted(s: Section, t: Vector2i, goal: String) -> bool:
		match goal:
			"key":
				return s.pellets.get(t) == Section.Eaten.KEY
			"exit":
				return t == s.exit_tile()
			"swurm":
				return _swurm_at(s, t)
		return s.pellets.has(t) and t not in route

	## Add to the route until there's enough of it: to the nearest thing it's after, then the nearest to that ...
	func _plan(s: Section, goal: String) -> void:
		while route.size() < AHEAD:
			var way := route[-1] - route[-2] if route.size() > 1 else _heading()
			var more := _way_to(s, route[-1], way, goal)
			route.append_array(more)
			if more.is_empty() or goal != "food":
				return

	## The way Slock's going, or leaning if it's standing still.
	func _heading() -> Vector2i:
		var v: Vector3 = main.slock.linear_velocity
		if maxf(absf(v.x), absf(v.z)) < 1.0:
			return main.rig.grid_step()
		return Vector2i(int(signf(v.x)), 0) if absf(v.x) > absf(v.z) else Vector2i(0, -int(signf(v.z)))

	## The tiles from `from` (not counting it) to the nearest one wanted, where every corner counts as TURN tiles more,
	## and turning right round as twice that.
	func _way_to(s: Section, from: Vector2i, way: Vector2i, goal: String) -> Array[Vector2i]:
		var start := Vector3i(from.x, from.y, maxi(0, DIRS.find(way)))
		var came := {start: start}
		var done := {}
		var queue := [[start]] # by how far they are
		var far := 0
		while far < queue.size():
			if queue[far].is_empty():
				far += 1
				continue
			var at: Vector3i = queue[far].pop_front()
			if done.has(at):
				continue
			done[at] = true
			var t := Vector2i(at.x, at.y)
			if t != from and _wanted(s, t, goal):
				var out: Array[Vector2i] = []
				while at != start:
					out.push_front(Vector2i(at.x, at.y))
					at = came[at]
				return out
			for i in 4:
				var n := t + DIRS[i]
				var next := Vector3i(n.x, n.y, i)
				if done.has(next) or not _walkable(s, n, goal):
					continue
				var turn := absi(i - at.z)
				var cost: int = far + 1 + TURN * (1 if turn == 3 else turn)
				while queue.size() <= cost:
					queue.append([])
				queue[cost].append(next)
				if not came.has(next) or cost < came[next + Vector3i(0, 0, 10)]:
					came[next] = at
					came[next + Vector3i(0, 0, 10)] = cost
		return []

	## A grid step (columns right, rows up the course) as a hand on the board: the inverse of TiltRig.gravity_dir.
	func _toward(d: Vector2i) -> Vector2:
		var rig: TiltRig = main.rig
		return rig.on_screen(Vector3(d.x, 0, -d.y)).normalized()
