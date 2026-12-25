class_name TrackPlan
extends RefCounted
## One stage of a chase (chase.gd), made up at random: where its floors, walls, tricks and traps go. track_course.gd
## builds it. It's laid like a railway, a piece at a time from where the last one ended, and it only ever goes left, right
## or away from the camera, so it can't cross itself or run into a corner it can't get out of. A stage goes: a ride one way
## or the other, then a mini maze on the way up the screen, a few times over, then off a ramp through the sky to the next
## stage. The higher the `level`, the longer it is, the sillier the rides and the bigger the mazes.
## Tiles are (col, row) all over the world: a tile's middle is at x = col, z = -row.
## The same level and seed always make the same stage.
## In the game (between()) it goes from one floor to another: he's thrown into it from the last one's gate, and the ramp at
## its end throws him to the start of the next, which goes wherever that turns out to be.

const EAST := Vector2i(1, 0)
const WEST := Vector2i(-1, 0)
const NORTH := Vector2i(0, 1)
const HERE := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1),
	Vector2i(1, 1)]
const TRIES := 40                 # how often it starts again when a piece won't fit
const WANDER := 14                # further left or right than this, it heads back
const WINDING := 1.15             # how long the way through a mini maze is, for its size
const CUTS := 4                   # how much of its corners the giant swurm cuts
const THINK := 4.0                # how long there is to get through one: seconds to look at it ...
const PER_TILE := 0.45            # ... for every tile of the way (both get shorter as the level goes up) ...
const FIRST_VENT := 5             # how many tiles in the first can be
const PER_VENT := 1.0             # ... and to wait for each vent
const MANY_VENTS := 4             # after this many ...
const PER_VENT_MORE := 0.5        # ... it's this much longer for each: there's always one that's open
const CLIMB_SPEED := 22.0         # the boosters: up a ramp ...
const ZOOM_SPEED := 34.0          # ... and into a ride
const FLY_IN := 19                # how far it is from the gate of the floor before, tiles at least ...
const FLY_UP := 1.5               # ... and how much higher
const FLOOR_SIDE := 12            # how far a floor of the game goes either side of its gate
const COLORS: Array[Color] = [Color(0.72, 0.44, 0.21), Color(0.75, 0.15, 0.53), Color(0.06, 0.6, 0.66), Color(0.42, 0.2, 0.85),
	Color(0.28, 0.75, 0.12), Color(0.85, 0.16, 0.1), Color(0.1, 0.32, 0.95), Color(0.85, 0.65, 0.08)]
const SILLY: Array[String] = ["TOTAL MADNESS!", "UTTER NONSENSE!", "WHO BUILT THIS?!", "NOT AGAIN!", "ABSOLUTELY NOT!",
	"WHICH WAY IS UP?!"]

class Maze:                       # a mini maze
	var s0: float                 # how far along its way in is ...
	var s1: float                 # ... and its way out
	var par: float                # how long there is to get through it, seconds
	var middle: Vector3
	var area: Rect2i

class Hole:                       # a floor vent
	var tile: Vector2i
	var late: float
	var broken: bool              # it never shuts

class Burrow:                     # a tunnel, with swurms in it
	var first: Vector2i           # its near end's middle tile ...
	var way: Vector2i
	var rows: int
	var y: float
	var s: float
	var area: Rect2i              # ... and all of it, walls too

var level := 1
var s0 := 0.0                     # how far along the whole track it starts ...
var s1 := 0.0                     # ... and ends
var floors := {}                  # tile -> its floor's height at each corner (Section._floor_corners)
var walls := {}                   # ... the same, for a wall standing on it
var far := {}                     # tile -> how far along its middle is
var ways := {}                    # floor tile -> which way the track goes there
var boosts := {}                  # floor tile -> how fast its booster gets him
var soon := {}                    # tile -> how far along the track comes together there, where that's sooner
var gold: Array = []              # [where, how far along]
var power: Array = []
var arrows: Array = []            # [place, how far along]: chevrons
var rides: Array[Trick] = []
var mazes: Array[Maze] = []
var holes := {}                   # tile -> Hole
var burrow: Burrow
var homes: Array[Vector2i] = []   # swurms' ...
var den: Rect2i                   # ... and where they can go: there's only one lot of them ...
var den_y := 0.0                  # ... the floor there ...
var den_s := 0.0                  # ... and how far along it starts
var rests: Array = []             # [tile, how far along]: safe places to be put back
var line: Array = []              # [where his middle goes, up, how far along], all the way
var views: Array = []             # [how far along, the camera from there on]
var gate := Vector3.INF           # where the floor before it ends, if it's between two
var home := 0.0                   # ... how high the track is where he's thrown to at the end ...
var lands: Vector3                # ... and where that is
var fly_in: Trick                 # what gets him here from the gate

var at: Vector2i                  # where it's got to
var way := NORTH
var y := 0.0
var s := 0.0
var _taken := {}                  # tile -> which piece has it
var _piece := 0
var _fits := true
var _luck: RandomNumberGenerator
var _wide := 0                    # how far a tunnel's floor goes either side
var _last := ""                   # the last ride
var _color := 0


static func make(for_level: int, luck_seed: int, start: Vector2i, height: float, from: float, first: bool,
		from_gate := Vector3.INF, to_home := 0.0) -> TrackPlan:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([luck_seed, for_level, start])
	for i in TRIES:
		var plan := TrackPlan.new()
		plan.level = for_level
		plan._luck = luck
		plan.at = start
		plan.y = height
		plan.s = from
		plan.s0 = from
		plan.gate = from_gate
		plan.home = to_home
		plan._lay_out(first, 1 if i > TRIES / 2 else 0)
		if plan._fits:
			return plan
		plan.scrap()
	push_error("no stage fits: level %d, seed %d" % [for_level, luck_seed])
	return null


## A chase between two floors of the game: from the gate where one ends, to another that starts `to_home` high.
static func between(for_level: int, luck_seed: int, from_gate: Vector3, to_home: float) -> TrackPlan:
	return make(for_level, luck_seed, Vector2i(0, ceili(-from_gate.z) + FLY_IN), from_gate.y + FLY_UP, 0.0, true, from_gate,
		to_home)


## Whether it's between two floors of the game.
func is_between() -> bool:
	return gate != Vector3.INF


## Places all over it, so the city can keep clear: the last is its end.
func everywhere() -> PackedVector3Array:
	var all := PackedVector3Array()
	if is_between():
		for i in range(0, fly_in._mids.size(), 8):
			all.append(fly_in._mids[i])
		for x in range(-FLOOR_SIDE, FLOOR_SIDE + 1, 4):
			all.append(gate + Vector3(x, 0, 0))
			all.append(lands + Vector3(x, 0, 0))
	for i in range(0, line.size(), 4):
		all.append(line[i][0])
	for maze in mazes:
		for x in range(0, maze.area.size.x, 3):
			for z in range(0, maze.area.size.y, 3):
				all.append(Vector3(maze.area.position.x + x, maze.middle.y, -maze.area.position.y - z))
	all.append(line[-1][0])
	return all


## The mini maze at `s` along, or null.
func maze_at(along: float) -> Maze:
	for maze in mazes:
		if along > maze.s0 - 0.6 and along < maze.s1 + 0.4:
			return maze
	return null


func scrap() -> void:
	for ride in rides:
		ride.free()
	rides.clear()


func _lay_out(first: bool, plain: int) -> void:
	_color = _luck.randi() % COLORS.size()
	_view([24.0, 46.0, 1.1, Vector3(0, 0, -4)])
	_lay(y, y)
	if is_between():
		_fly_in()
	elif first:
		for dx in [-1, 0, 1]:
			_wall(at + Vector2i(dx, -1), PackedFloat32Array([y, y, y, y]), s)
	_go(5 if first else 3)
	var times := clampi(2 + level / 3, 2, 4) - plain
	var tunnel := _luck.randi() % times if level >= 3 and _luck.randf() < 0.3 else -1
	var denizens := _luck.randi() % times if level >= 2 and tunnel < 0 else -1
	for i in times:
		_play(_ride_somewhere(), i == denizens, i == tunnel)
		if not _fits:
			return
	_lift_off()


# ------------------------------------------------------------------ laying it

func _side() -> Vector2i:
	return Vector2i(way.y, -way.x) # to the right


## The floor's heights at a tile's corners, going this way from `a` to `b`: near-left, near-right, far-right, far-left.
func _corners(a: float, b: float) -> PackedFloat32Array:
	match way:
		EAST:
			return PackedFloat32Array([a, b, b, a])
		WEST:
			return PackedFloat32Array([b, a, a, b])
	return PackedFloat32Array([a, a, b, b])


## Whether this piece can have `t`. (It can share the last one's, where they join.)
func _claim(t: Vector2i) -> void:
	if _taken.has(t) and _taken[t] < _piece - 1:
		_fits = false
	_taken[t] = _piece


func _wall(t: Vector2i, corners: PackedFloat32Array, along: float) -> void:
	if floors.has(t) or walls.has(t):
		return
	_claim(t)
	walls[t] = corners
	far[t] = along


## The floor where it's got to, and the walls beside it.
func _lay(a: float, b: float) -> void:
	var corners := _corners(a, b)
	var right := _side()
	for k in range(-_wide - 1, _wide + 2):
		var t := at + right * k
		if absi(k) > _wide:
			_wall(t, corners, s)
			continue
		_claim(t)
		walls.erase(t)
		floors[t] = corners
		ways[t] = way
		far[t] = s
	line.append([Vector3(at.x, (a + b) * 0.5 + Trick.RIDE, -at.y), Vector3.UP, s])
	if _wide == 0 and is_equal_approx(a, b):
		rests.append([at, s])


## A tile further on, up or down to `to`.
func _step(to := INF) -> void:
	at += way
	s += 1.0
	var a := y
	y = a if to == INF else to
	_lay(a, y)


func _go(n: int, same_piece := false) -> void:
	if not same_piece:
		_piece += 1
	for i in n:
		_step()
		if i % 2 == 0:
			_add_gold(at)


## Up or down by `rise`, smoothly; up, with a booster.
func _slope(rise: float) -> void:
	_piece += 1
	var n := ceili(absf(rise) * 2.4) + 1
	var from := y
	for i in range(1, n + 1):
		var t := float(i) / n
		_step(from + rise * t * t * (3.0 - 2.0 * t))
		if rise > 0.0:
			boosts[at] = CLIMB_SPEED
		_arrow()


## Flat, with boosters: zoom.
func _zoom(n: int, same_piece := false) -> void:
	if not same_piece:
		_piece += 1
	for i in n:
		_step()
		boosts[at] = ZOOM_SPEED
		_arrow()


func _arrow() -> void:
	var f: PackedFloat32Array = floors[at]
	var ahead := _flat(way)
	var rise := (maxf(f[0], maxf(f[1], f[2])) - minf(f[0], minf(f[1], f[2]))) * signf(_exit_height(f) - _entry_height(f))
	var up_way := (ahead + Vector3.UP * rise).normalized()
	var right := up_way.cross(Vector3.UP).normalized()
	arrows.append([Transform3D(Basis(right, right.cross(up_way), -up_way), Vector3(at.x, (_entry_height(f) + _exit_height(f)) * 0.5 + 0.012, -at.y)), s])


func _entry_height(f: PackedFloat32Array) -> float:
	return f[1] if way == WEST else f[0]


func _exit_height(f: PackedFloat32Array) -> float:
	return f[0] if way == WEST else f[2]


static func _flat(d: Vector2i) -> Vector3:
	return Vector3(d.x, 0, -d.y)


## (These, and the arrows, are [where, how far along, how far along the track comes together there].)
func _add_gold(t: Vector2i) -> void:
	gold.append([Vector3(t.x, y + 0.32, -t.y), far[t], soon.get(t, far[t])])


func _add_power(t: Vector2i) -> void:
	power.append([Vector3(t.x, y + Section.PICKUP_HEIGHT, -t.y), far[t], soon.get(t, far[t])])


## Turn to go `to`: round a corner, or if there's a ride in the way of one, a banked bend.
func _turn(to: Vector2i) -> void:
	if way == to:
		return
	if level > 1 and _luck.randf() < 0.55:
		_go(1)
		var r := _luck.randi_range(3, 4 + mini(level / 4, 2))
		_ride(_trick("").spiral(1, r, _flat(to), 0.0))
		return
	for d: Vector2i in HERE:
		_wall(at + d, PackedFloat32Array([y, y, y, y]), s)
	way = to


## A view of the track from here on: [yaw, pitch, zoom, how far ahead it looks].
func _view(view: Array) -> void:
	views.append([s, view])


# ------------------------------------------------------------------ rides

## In from the gate of the floor before. (How far along that is counts down to nothing, where he lands.)
func _fly_in() -> void:
	fly_in = Trick.new("", COLORS[_color], gate, _flat(NORTH), 0.0)
	fly_in.flight(gate.z + at.y, 5.0, y - gate.y, 1).measure()
	fly_in.from = s - fly_in.length
	rides.append(fly_in)


func _trick(title: String) -> Trick:
	_color += 1 + _luck.randi() % 2
	return Trick.new(title, COLORS[_color % COLORS.size()], Vector3(at.x, y, -at.y), _flat(way), s)


## Put a trick on the end. (`last`: it comes down on the next stage, which has its own floor there.)
func _ride(trick: Trick, last := false) -> void:
	_piece += 1
	trick.measure()
	if last:
		s1 = s + trick.length
	rides.append(trick)
	for t: Vector2i in trick.shadow():
		if maxi(absi(t.x - at.x), absi(t.y - at.y)) > 1:
			_claim(t)
	if trick.title != "":
		var e := trick.size
		var yaw := 38.0 if way == NORTH else 15.0
		_view([yaw, 30.0 if way != NORTH else 36.0, clampf(0.95 + e * 0.032, 1.1, 2.3), _flat(way) * 4.0])
	for i in range(1, trick._mids.size(), 2):
		line.append([trick._mids[i], trick._ups[i], s + trick._far[i]])
	for spot in trick.spots(1.7):
		gold.append([spot[0], s + spot[1]])
	at = Vector2i(roundi(trick.end.x), roundi(-trick.end.z))
	y = trick.end.y
	s += trick.length
	way = Vector2i(roundi(trick.leaving.x), roundi(-trick.leaving.z))
	if not last:
		_lay(y, y)


## One way or the other, fast, into something silly. Returns which: 1 for right, -1 for left.
func _ride_somewhere() -> int:
	var to := WEST if at.x > WANDER or (at.x >= -WANDER and _luck.randf() < 0.5) else EAST
	_clear_of_the_last()
	_turn(to)
	_view([15.0, 34.0, 1.15, _flat(to) * 5.0])
	if level > 1 and _luck.randf() < 0.35:
		_go(2)
		_slope(-_luck.randf_range(2.0, 3.5 + minf(level * 0.3, 3.0)))
	var kinds := {"loop": 2.0, "double": 2.0, "cork": 2.0, "tower": 2.0, "up": 1.5, "drop": 1.5, "rings": 2.0}
	if level >= 2:
		kinds.merge({"many": 1.5, "mega": 1.5, "corks": 1.5, "screw": 2.0, "spiral": 2.0, "drain": 1.5, "mix": level * 1.0})
	kinds.erase(_last)
	_last = _pick(kinds)
	var over := _flat(NORTH) # its loops each come down further away
	var trick: Trick
	match _last:
		"loop":
			_run_up(4)
			trick = _trick("LOOPED!").loop(3.8, over * 3)
		"double":
			_run_up(4)
			trick = _trick("DOUBLE LOOP!").loop(3.4, over * 3).run(5).loop(3.4, over * 2)
		"many":
			var n := mini(3 + _luck.randi() % (1 + level / 3), 7)
			_run_up(4)
			trick = _trick({3: "TRIPLE LOOP!"}.get(n, "%d LOOPS!" % n)).loop(3.4, over * 3)
			for i in n - 1:
				trick.run(5).loop(3.4, over * 2)
		"mega":
			var r := minf(5.5 + level * 0.35, 10.0)
			_run_up(ceili(r))
			trick = _trick("MEGA LOOP!").loop(r, over * 4)
		"cork":
			_run_up(2)
			trick = _trick("CORKSCREW!").corkscrew(12, 2.0, over)
		"corks":
			var n := mini(2 + _luck.randi() % (1 + level / 4), 5)
			_run_up(2)
			trick = _trick({2: "DOUBLE CORKSCREW!"}.get(n, "CORKSCREW ×%d!" % n))
			for i in n:
				trick.corkscrew(10, 2.0, over)
		"screw":
			var n := mini(2 + _luck.randi() % (1 + level / 3), 5)
			_run_up(2)
			trick = _trick("SCREWED DOWN!")
			for i in n:
				trick.corkscrew(10, 2.0, over, -3.5)
		"tower":
			var high := _tall()
			_run_up(1)
			trick = _trick("SKYSCRAPER!").run(0.5).sheer(high).run(_luck.randi_range(3, 6)).sheer(_luck.randf_range(-1.0, 1.0) * 3.0 - high)
		"up":
			_run_up(1)
			trick = _trick("STRAIGHT UP!").run(0.5).sheer(_tall())
		"drop":
			_run_up(1)
			trick = _trick("SHEER DROP!").run(0.5).sheer(-_tall())
		"rings":
			_run_up(2)
			trick = _trick("RINGS!").flight(_luck.randi_range(16, 20 + mini(level, 10)), _luck.randf_range(4.0, 7.0), _luck.randf_range(-4.0, 3.0),
				_luck.randi_range(1, 1 + mini(level / 3, 2)))
		"spiral", "drain":
			var turns := mini(2 + _luck.randi() % (1 + level / 3), 4)
			_run_up(5)
			trick = _trick("SPIRAL!" if _last == "spiral" else "DOWN THE DRAIN!") \
				.spiral(turns * 4, 4, over, 3.2 * turns * (1.0 if _last == "spiral" else -1.0)).run(1)
		"mix":
			_run_up(5)
			trick = _mix(over)
	_ride(trick)
	# Clear of it, before there's any turning up the screen.
	var reach := 0
	for t: Vector2i in trick.shadow():
		reach = maxi(reach, (t.x - at.x) * way.x)
	_go(maxi(reach + 3, _luck.randi_range(3, 5)))
	return way.x


## How high a sheer wall is.
func _tall() -> float:
	return _luck.randf_range(7.0, 10.0 + minf(level, 10.0))


## The way into a ride, long enough that it doesn't come back over anything but this.
func _run_up(back: int) -> void:
	_go(1)
	_zoom(maxi(3, back + 1), true)
	_go(1, true)


## Several things, one straight after another.
func _mix(over: Vector3) -> Trick:
	var trick := _trick(SILLY[_luck.randi() % SILLY.size()]).run(0.5)
	var kind := _luck.randi() % 8
	for i in mini(2 + _luck.randi() % (1 + level / 3), 6):
		match kind:
			0:
				trick.run(5).loop(3.4, over * 3).run(4)
			1:
				trick.corkscrew(11, 2.0, over)
			2:
				trick.run(6).loop(5.0, over * 3).run(6)
			3:
				trick.corkscrew(9, 1.7, over).corkscrew(9, 1.7, over)
			4:
				trick.corkscrew(11, 2.0, over, -5.0)
			5:
				trick.run(1).sheer(_tall()).run(1)
			6:
				trick.run(1).sheer(-_tall()).run(1)
			7:
				trick.flight(16, 5.0, _luck.randf_range(-3.0, 3.0), 1)
		kind = (kind + 1 + _luck.randi() % 7) % 8
	return trick


func _pick(kinds: Dictionary) -> String:
	var all := 0.0
	for w: float in kinds.values():
		all += w
	var r := _luck.randf() * all
	for kind: String in kinds:
		r -= kinds[kind]
		if r <= 0.0:
			return kind
	return kinds.keys()[-1]


## Up a ramp and off it, through the sky to the next stage.
func _lift_off() -> void:
	_clear_of_the_last()
	_turn(NORTH)
	_go(2)
	_slope(_luck.randf_range(1.5, 3.0))
	_zoom(4)
	_go(1)
	var trick := _trick("LIFT OFF!" if level % 3 == 1 else ("SO LONG!" if level % 3 == 2 else "WHEEEEE!"))
	var far := 24.0 + mini(level * 3, 36)
	var high := 6.0 + minf(level * 0.6, 7.0)
	var flips := 1 + mini(level / 3, 3)
	if is_between(): # home, however far off that is
		far = maxf(far, maxf(absf(at.x), absf(home - y)) * 1.2)
		trick.bare = true
		trick.flight(far, maxf(high, far * 0.22), home - y, flips, Vector3(-at.x, 0, 0), true)
		lands = trick.end
	else:
		trick.flight(far, high, _luck.randf_range(0.0, 5.0), flips)
	_ride(trick, true)


# ------------------------------------------------------------------ things to get past

## Up the screen: through a mini maze to the `out` side of here (1: right, -1: left), and maybe a tunnel.
func _play(out: int, denizens: bool, tunnel: bool) -> void:
	_turn(NORTH)
	_go(2)
	_maze(out, denizens)
	_view([24.0, 47.0, 1.08, Vector3(0, 0, -4)])
	_go(2)
	if tunnel:
		_add_power(at)
		_go(1)
		_burrow()
		_go(2)
	elif level > 1 and _luck.randf() < 0.3:
		_slope(_luck.randf_range(1.5, 3.0))
		_go(1)


## On up the screen, past everything there is so far.
func _clear_of_the_last() -> void:
	if way != NORTH:
		return
	var high := at.y
	for t: Vector2i in _taken:
		if _taken[t] < _piece - 1:
			high = maxi(high, t.y)
	if high + 3 > at.y:
		_go(high + 3 - at.y)


## A mini maze, in at one corner and out at the top, with vents to get past. There's always a way through: a vent's only ever
## between two safe tiles, so there's somewhere to wait for it to shut, and the ones that never do are only at the end of
## the wrong ways.
func _maze(out: int, denizens: bool) -> void:
	_piece += 1
	var across := mini(3 + (level + 1) / 4, 7)
	var deep := mini(3 + level / 6, 6)
	var w := across * 2 + 1
	var l := deep * 2 + 1
	var enter := Vector2i(1 if out > 0 else w - 2, 0)
	# A few goes at it, for a way through that's about long enough. (A big one has more ways out to choose from.)
	var tiles: Array
	var from_in: Array
	var leave := Vector2i.ZERO
	var off := INF
	for i in 8 if across < 6 else 4:
		var t := MazeGen._carve(w, l, enter + NORTH, 0.22 if denizens else 0.08, _luck)
		t[enter.x][0] = MazeGen.FLOOR
		var dist := MazeGen._distances(t, enter)
		for x in range(1, w, 2):
			var miss := absf(dist[x][l - 2] - across * deep * WINDING) + _luck.randf()
			if miss < off:
				off = miss
				tiles = t
				from_in = dist
				leave = Vector2i(x, l - 1)
	tiles[leave.x][leave.y] = MazeGen.FLOOR
	var path: Array[Vector2i] = [leave, leave - NORTH]
	while path[-1] != enter:
		for d in MazeGen.DIRS:
			var t := path[-1] + d
			if t.y >= 0 and from_in[t.x][t.y] >= 0 and from_in[t.x][t.y] == from_in[path[-1].x][path[-1].y] - 1:
				path.append(t)
				break
	path.reverse()

	var maze := Maze.new()
	maze.s0 = s + 1.0
	maze.s1 = s + path.size()
	var corner := at + NORTH - enter
	maze.area = Rect2i(corner, Vector2i(w, l))
	maze.middle = Vector3(corner.x + (w - 1) * 0.5, y, -corner.y - (l - 1) * 0.5)
	mazes.append(maze)
	_view([20.0, 54.0, 0.8 + 0.035 * maxi(w, l), Vector3.ZERO, maze.middle])

	# How far along every bit of floor is: as far as where it leaves the way through.
	var along := {}
	var next: Array[Vector2i] = path.duplicate()
	for i in path.size():
		along[path[i]] = maze.s0 + i
	while not next.is_empty():
		var t: Vector2i = next.pop_front()
		for d in MazeGen.DIRS:
			var u := t + d
			if u.x > 0 and u.x < w and u.y > 0 and u.y < l and tiles[u.x][u.y] == MazeGen.FLOOR and not along.has(u):
				along[u] = along[t]
				next.append(u)
	var flat := PackedFloat32Array([y, y, y, y])
	for x in w:
		for z in l:
			var m := Vector2i(x, z)
			var t := corner + m
			_claim(t)
			soon[t] = maze.s0 + z * 0.7
			if along.has(m):
				walls.erase(t)
				floors[t] = flat
				far[t] = along[m]
				continue
			walls[t] = flat
			far[t] = maze.s0
			for d: Vector2i in HERE: # a wall goes when the last of the floor beside it does
				far[t] = maxf(far[t], along.get(m + d, 0.0))
	for i in path.size():
		var t := corner + path[i]
		ways[t] = path[i + 1] - path[i] if i < path.size() - 1 else NORTH
		# The giant swurm doesn't bother with the corners.
		var k := mini(CUTS, mini(i, path.size() - 1 - i))
		var mean := Vector2.ZERO
		for j in range(i - k, i + k + 1):
			mean += Vector2(corner + path[j]) / (k * 2 + 1)
		line.append([Vector3(mean.x, y + Trick.RIDE, -mean.y), Vector3.UP, maze.s0 + i])
	_fill_maze(maze, corner, tiles, path, along, denizens)
	at = corner + leave
	s = maze.s1


## Its vents, gold, power pellet and swurms.
func _fill_maze(maze: Maze, corner: Vector2i, tiles: Array, path: Array[Vector2i], along: Dictionary, denizens: bool) -> void:
	var shut := {} # where there's something already
	# In the way: between two of the maze's corners, never two in a row, nor so near the way in that he's down it before
	# he's seen it.
	var spots := range(FIRST_VENT, path.size() - 2).filter(func(i: int) -> bool: return (path[i].x + path[i].y) % 2 == 1)
	var most := clampi(1 + level / 2, 1, maxi(MANY_VENTS, path.size() / 6))
	var on: Array[int] = []
	while not spots.is_empty() and on.size() < most:
		var i: int = spots.pop_at(_luck.randi() % spots.size())
		if on.all(func(j: int) -> bool: return absi(i - j) >= 4):
			on.append(i)
			_vent(corner + path[i], false)
			shut[path[i]] = true
	maze.par = maxf(THINK - level * 0.1, 1.5) + path.size() * maxf(PER_TILE - level * 0.012, PER_TILE * 0.6) + on.size() * PER_VENT \
		+ maxi(0, on.size() - MANY_VENTS) * PER_VENT_MORE
	# The wrong ways.
	var ends: Array[Vector2i] = []
	for t: Vector2i in along:
		if t in path or (t.x % 2 == 0 or t.y % 2 == 0):
			continue
		var open := 0
		for d in MazeGen.DIRS:
			open += int(along.has(t + d))
		if open == 1:
			ends.append(t)
	ends.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return along[a] > along[b])
	if denizens:
		var homely := ends.duplicate()
		if homely.is_empty(): # nothing but loops: anywhere well in, off the way through
			homely = along.keys().filter(func(t: Vector2i) -> bool: return not t in path and t.x % 2 == 1 and t.y % 2 == 1)
			homely.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return along[a] > along[b])
		for i in mini(1 + level / 6, homely.size()):
			homes.append(corner + homely[i])
			ends.erase(homely[i])
		den = maze.area
		den_y = y
		den_s = maze.s0
	if not ends.is_empty() and (denizens or _luck.randf() < 0.4):
		var t: Vector2i = ends.pop_at(_luck.randi() % ends.size())
		_add_power(corner + t)
		shut[t] = true
	for t in ends:
		if level > 1 and _luck.randf() < minf(0.3 + level * 0.05, 0.75):
			_vent(corner + t, true)
			shut[t] = true
	for t: Vector2i in along:
		if t.x % 2 == 1 and t.y % 2 == 1 and not shut.has(t):
			_add_gold(corner + t)
	arrows.append([Transform3D(Basis(), Vector3(corner.x + path[0].x, y + 0.012, -corner.y - path[0].y)), maze.s0])
	arrows.append([Transform3D(Basis(), Vector3(corner.x + path[-1].x, y + 0.012, -corner.y - path[-1].y)), maze.s1, soon[corner + path[-1]]])


func _vent(t: Vector2i, broken: bool) -> void:
	var hole := Hole.new()
	hole.tile = t
	hole.late = _luck.randf() * 4.0
	hole.broken = broken
	holes[t] = hole


## A tunnel, with swurms.
func _burrow() -> void:
	_piece += 1
	den_y = y
	var b := Burrow.new()
	b.rows = _luck.randi_range(11, 15)
	b.way = way
	b.y = y
	_wide = 1
	for i in b.rows:
		_step()
		if i == 0:
			b.first = at
			b.s = s
			den_s = s
		var side := _side() * (1 if _luck.randf() < 0.5 else -1)
		if i > 0 and i < b.rows - 1 and i % 5 != 0:
			walls[at] = floors[at]
			floors.erase(at)
			ways.erase(at)
			if i % 2 == 0:
				_add_gold(at + side)
		elif i > 0 and i % 5 == 0:
			homes.append(at + side)
	b.area = Rect2i(b.first - _side() * 2, Vector2i.ONE).merge(Rect2i(at + _side() * 2, Vector2i.ONE))
	burrow = b
	den = b.area
	while homes.size() > mini(1 + level / 3, 3):
		homes.pop_front()
	_wide = 0
