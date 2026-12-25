class_name Trick
extends Node3D
## A trick: a stretch of track through the air that carries Slock from one end to the other. It's built out of pieces,
## each carrying on from where the last one ended, all level at their ends, so they go together in any order:
##   Trick.new("DOUBLE LOOP!", color, start, Vector3.RIGHT, 0.0).loop(3.4, aside * 3).run(5.0).loop(3.4, aside * 2)
## Whatever slides onto its start comes out of its end (track_slock.gd does the riding): the faster in, the faster round,
## but there's always enough to get over the top. It's one-way: once he's through, a barrier comes up behind him.

enum Track { DECK, TIES, AIR }    # a solid deck, ties with gaps to see him through, or nothing but hoops to fly through

const DECK := 0.16                # how thick the deck is
const RAIL := 0.09                # ... and the rails either side of it
const RIDE := 0.55                # Slock's middle rides this far off it
const STEP := 0.25                # between samples along it
const TIE := 0.24                 # how long a tie is ...
const TIES := 0.62                # ... and how far apart they are
const HOOPS := 4.2                # ... and the hoops
const SHEER := 3.0                # how wide the bend is at the top and bottom of a sheer wall
const RAMP := 0.2                 # how much of a flight, at each end, is ramp
const PULL := 45.0                # how hard climbing slows him, and coming down speeds him up
const OVER_THE_TOP := 18.0        # the least speed he goes over the top with
const TOP_SPEED := 60.0
const REACH := 1.2                # how far past the start he's still taken on
const CATCH := 4.0                # ... and how high over it
const STOP := 0.45                # how far behind the end the barrier is: near enough that he can't be pushed off the floor by it

var title := ""                   # what's shouted when he's through ("": nothing, it's only a bend)
var color: Color
var ahead: Vector3                # the way it goes at its start ...
var leaving: Vector3              # ... and at its end
var length := 0.0                 # of the ride
var from := 0.0                   # how far along the whole track it starts
var middle: Vector3               # of all of it
var size := 0.0                   # how far across it is, whichever way that's most
var end: Vector3                  # where it comes down
var bare := false                 # no barrier behind him: there's something else there to stop him rolling back
var _deck := PackedVector3Array()
var _ups := PackedVector3Array()
var _kind := PackedByteArray()    # Track, from here on
var _rolls := PackedFloat32Array() # how far he's flipped head over heels
var _sides := PackedVector3Array()
var _ways := PackedVector3Array()
var _mids := PackedVector3Array() # where Slock's middle goes ...
var _far := PackedFloat32Array()  # ... and how far along that is
var _top := 0.0                   # how far up it takes him, over a straight line from one end to the other
var _barrier: MeshInstance3D
var _shapes: Array[Quads] = []    # its underside, deck and rails, from shape() until it's in the scene


## It starts on the floor at `start`, going `way` (flat), `s` along the whole track.
func _init(shout: String, glow: Color, start: Vector3, way: Vector3, s: float) -> void:
	title = shout
	color = glow
	ahead = way
	leaving = way
	from = s
	end = start
	_put(start, Vector3.UP, Track.DECK)


# ------------------------------------------------------------------ pieces

## Straight on, `far`.
func run(far: float) -> Trick:
	var n := ceili(far / STEP)
	for i in range(1, n + 1):
		_put(end + leaving * far * i / n, Vector3.UP, Track.DECK)
	end += leaving * far
	return self


## All the way round, coming down `aside` of where it went up (it crosses over at the top).
func loop(radius: float, aside: Vector3) -> Trick:
	var n := ceili(TAU * radius / STEP)
	for i in range(1, n + 1):
		var a := TAU * i / n
		_put(end + leaving * sin(a) * radius + Vector3.UP * (1.0 - cos(a)) * radius + aside * smoothstep(PI * 0.5, PI * 1.5, a),
			Vector3.UP * cos(a) - leaving * sin(a), Track.DECK)
	end += aside
	return self


## Rolling right over in `far`, round a line `radius` up, leaning out to `side` first, and going up (or down) `rise`.
func corkscrew(far: float, radius: float, side: Vector3, rise := 0.0) -> Trick:
	var n := ceili(far / STEP)
	for i in range(1, n + 1):
		var t := float(i) / n
		var a := TAU * t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
		_put(end + leaving * far * t + side * sin(a) * radius + Vector3.UP * ((1.0 - cos(a)) * radius + rise * t * t * (3.0 - 2.0 * t)),
			Vector3.UP * cos(a) - side * sin(a), Track.TIES)
	end += leaving * far + Vector3.UP * rise
	return self


## Straight up a sheer wall as high as `rise` (or, if that's under 0, straight down one), rounding into it and out of it.
func sheer(rise: float) -> Trick:
	var way := signf(rise)
	var r := minf(SHEER, absf(rise) * 0.5)
	var n := ceili(PI * 0.5 * r / STEP)
	for i in range(1, n + 1):
		var a := PI * 0.5 * i / n
		_put(end + leaving * sin(a) * r + Vector3.UP * way * (1.0 - cos(a)) * r, Vector3.UP * cos(a) - leaving * way * sin(a), Track.DECK)
	end += leaving * r + Vector3.UP * way * r
	var wall := absf(rise) - r * 2.0
	var m := ceili(wall / STEP)
	for i in range(1, m + 1):
		_put(end + Vector3.UP * way * wall * i / m, -leaving * way, Track.DECK)
	end += Vector3.UP * way * wall
	for i in range(1, n + 1):
		var a := PI * 0.5 * i / n
		_put(end + leaving * (1.0 - cos(a)) * r + Vector3.UP * way * sin(a) * r, Vector3.UP * sin(a) - leaving * way * cos(a), Track.DECK)
	end += leaving * r + Vector3.UP * way * r
	return self


## Round and round, `quarters` of a turn towards `side`, going up (or down) `rise`, banked. A whole number of turns comes
## out over where it went in, so follow it with a run.
func spiral(quarters: int, radius: float, side: Vector3, rise: float) -> Trick:
	var round_ := quarters * PI * 0.5
	var n := ceili(round_ * radius / STEP)
	var hub := end + side * radius
	for i in range(1, n + 1):
		var t := float(i) / n
		var a := round_ * t
		var out := leaving * sin(a) - side * cos(a)
		var lean := smoothstep(0.0, 1.0, minf(t, 1.0 - t) * round_ / 0.7) * 0.6
		_put(hub + out * radius + Vector3.UP * rise * t * t * (3.0 - 2.0 * t), (Vector3.UP - out * lean).normalized(), Track.DECK)
	end = _deck[-1]
	var way := leaving
	leaving = (way * cos(round_) + side * sin(round_)).snapped(Vector3.ONE)
	return self


## Off a ramp, through the air `high` over the straight line to somewhere `far` away, `rise` up and `aside`, and down
## another; head over heels `flips` times on the way. Or (`drop`) there's no ramp at the far end: he comes down out of the
## sky, steeply enough to clear a wall behind where he lands, and levels out as he gets there.
func flight(far: float, high: float, rise: float, flips: int, aside := Vector3.ZERO, drop := false) -> Trick:
	var n := ceili(Vector2(far, aside.length()).length() / STEP)
	for i in range(1, n + 1):
		var t := float(i) / n
		var over := t * t * (3.0 - 2.0 * t)
		var hump := 6.75 * t * t * (1.0 - t) if drop else 16.0 * t * t * (1.0 - t) * (1.0 - t)
		var roll := -TAU * flips * smoothstep(RAMP, 1.0 - RAMP, t)
		if drop and i < n:
			var climb := high * 6.75 * t * (2.0 - 3.0 * t) + rise * 6.0 * t * (1.0 - t)
			roll -= atan2(climb, Vector2(far, aside.length() * 6.0 * t * (1.0 - t)).length()) * smoothstep(1.0 - RAMP, 1.0, t)
		_put(end + leaving * far * t + aside * over + Vector3.UP * (high * hump + rise * over), Vector3.UP,
			Track.AIR if t > RAMP and (drop or t <= 1.0 - RAMP) else Track.DECK, roll)
	end += leaving * far + Vector3.UP * rise + aside
	return self


func _put(at: Vector3, up: Vector3, kind: Track, roll := 0.0) -> void:
	_deck.append(at)
	_ups.append(up)
	_kind.append(kind)
	_rolls.append(roll)


## Once all its pieces are on: work out the ride.
func measure() -> Trick:
	var low := Vector3.INF
	var high := -Vector3.INF
	var n := _deck.size()
	for i in n:
		var way := ahead if i == 0 else (leaving if i == n - 1 else (_deck[i + 1] - _deck[i - 1]).normalized())
		var side := way.cross(_ups[i]).normalized()
		_ups[i] = side.cross(way)
		_sides.append(side)
		_ways.append(way)
		_mids.append(_deck[i] + _ups[i] * RIDE)
		_far.append(0.0 if i == 0 else _far[i - 1] + _mids[i].distance_to(_mids[i - 1]))
		low = low.min(_mids[i])
		high = high.max(_mids[i])
	length = _far[-1]
	for i in n:
		_top = maxf(_top, _mids[i].y - _level(_far[i]))
	middle = (low + high) * 0.5
	size = maxf(high.x - low.x, maxf(high.y - low.y, high.z - low.z))
	return self


## The height of a straight line from one end to the other.
func _level(far: float) -> float:
	return lerpf(_mids[0].y, _mids[-1].y, clampf(far / length, 0.0, 1.0))


## The tiles (col, row) it's over, with one to spare all round.
func shadow() -> Dictionary:
	var under := {}
	for i in range(0, _deck.size(), 3):
		var t := Vector2i(roundi(_deck[i].x), roundi(-_deck[i].z))
		if not under.has(t):
			under[t] = true
	var all := {}
	for t: Vector2i in under:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				all[t + Vector2i(dx, dy)] = true
	return all


# ------------------------------------------------------------------ riding it

## Whether something at `p` (its middle) has just slid onto the start, or bounced over it.
func takes(p: Vector3) -> bool:
	var at := p - _mids[0]
	var along := at.dot(ahead)
	var off := at - ahead * along
	return along >= 0.0 and along < REACH and Vector2(off.x, off.z).length() < 0.4 and off.y > -0.4 and off.y < CATCH


## Slock `far` along it: where his middle is, and which way he's turned from how he came on.
func pose(far: float) -> Transform3D:
	var i := clampi(_far.bsearch(far) - 1, 0, _far.size() - 2)
	var t := clampf((far - _far[i]) / (_far[i + 1] - _far[i]), 0.0, 1.0)
	var turned := _frame(i).slerp(_frame(i + 1), t) * _frame(0).inverse()
	return Transform3D(turned, _mids[i].lerp(_mids[i + 1], t) + leaving * maxf(0.0, far - length))


func _frame(i: int) -> Basis:
	return Basis(_sides[i], _rolls[i]) * Basis(_sides[i], _ups[i], -_ways[i])


## What he needs to get round, if he came on at `pace`: his own speed squared, or enough to get over the top.
func energy(pace: float) -> float:
	return maxf(pace * pace, 2.0 * PULL * _top + OVER_THE_TOP * OVER_THE_TOP)


## How fast he goes `far` along it, with that. (Only its ups and downs count, not that it ends higher or lower.)
func pace_at(far: float, with: float) -> float:
	return minf(TOP_SPEED, sqrt(maxf(OVER_THE_TOP * OVER_THE_TOP, with - 2.0 * PULL * (pose(far).origin.y - _level(far)))))


## Somewhere every `apart` along the ride, for gold: [where, how far along].
func spots(apart: float) -> Array:
	var all := []
	var n := roundi(length / apart)
	for i in range(1, n):
		all.append([pose(length * i / n).origin, length * i / n])
	return all


## He's through: up comes the barrier.
func passed() -> void:
	if bare or _barrier.visible:
		return
	_barrier.visible = true
	_barrier.scale.y = 0.02
	create_tween().tween_property(_barrier, "scale:y", 1.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ building it

## One surface of its mesh, being put together a quad at a time. UV2 is what track_fly needs.
class Quads:
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var bits := PackedVector2Array()
	var triangles := PackedInt32Array()

	## Shows from the side `normal` points to; `u` is the way the texture runs across.
	func add(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, u: Vector3, v0: float, v1: float, bit: Vector2) -> void:
		var k := at.size()
		for p: Vector3 in [a, b, c, d]:
			at.append(p)
			normals.append(normal)
			tangents.append_array([u.x, u.y, u.z, 1.0])
			bits.append(bit)
		uvs.append_array([Vector2(0, v0), Vector2(0, v1), Vector2(1, v1), Vector2(1, v0)])
		if (b - a).cross(c - a).dot(normal) > 0: # Godot's front faces go clockwise
			triangles.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
		else:
			triangles.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

	func commit(mesh: ArrayMesh, look: Material, tint := Color.WHITE) -> void:
		if at.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = bits
		arrays[Mesh.ARRAY_INDEX] = triangles
		var colors := PackedColorArray()
		colors.resize(at.size())
		colors.fill(tint)
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, look)


## Work out what it looks like, once it's been measured. This is the slow bit, so it can be done on another thread, before
## it joins the scene.
func shape() -> void:
	var deck := Quads.new()
	var back := Quads.new()
	var rails := Quads.new()
	var since := TIES
	for i in _deck.size() - 1:
		var kind: Track = _kind[i + 1] as Track
		if kind == Track.AIR:
			continue
		var bit := Vector2(from + _far[i], floorf(from + _far[i]) + 1.0)
		var up := _ups[i]
		if kind == Track.DECK:
			_strip(deck, i, -0.5, 0.5, 0.004, up, bit)
			_strip(back, i, -0.5, 0.5, -DECK, -up, bit)
		else:
			since += _far[i + 1] - _far[i]
			if since >= TIES:
				since = 0.0
				_tie(back, i, bit)
		for side: float in [-1.0, 1.0]:
			var near := 0.5 * side
			var far := (0.5 + RAIL) * side
			_strip(rails, i, near, far, RAIL, up, bit)
			_strip(rails, i, near, far, -DECK, -up, bit)
			for w: float in [near, far]:
				rails.add(_point(i, w, RAIL), _point(i + 1, w, RAIL), _point(i + 1, w, -DECK), _point(i, w, -DECK),
					_sides[i] * side * (1.0 if w == far else -1.0), _ways[i], from + _far[i], from + _far[i + 1], bit)
	_shapes = [back, deck, rails]


func _ready() -> void:
	var mesh := ArrayMesh.new()
	_shapes[0].commit(mesh, TrackLook.block("cliff"))
	_shapes[1].commit(mesh, TrackLook.block("ramp"))
	_shapes[2].commit(mesh, TrackLook.glow(), color)
	_shapes.clear()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.extra_cull_margin = 30.0 # it flies in from a way off
	add_child(mi)
	if not bare:
		_build_barrier()


## A point on it at sample `i`: `across` the deck and `out` from it.
func _point(i: int, across: float, out: float) -> Vector3:
	return _deck[i] + _sides[i] * across + _ups[i] * out


func _strip(on: Quads, i: int, w0: float, w1: float, out: float, normal: Vector3, bit: Vector2) -> void:
	on.add(_point(i, w0, out), _point(i + 1, w0, out), _point(i + 1, w1, out), _point(i, w1, out), normal, _sides[i],
		from + _far[i], from + _far[i + 1], bit)


func _tie(on: Quads, i: int, bit: Vector2) -> void:
	var way := _ways[i] * TIE * 0.5
	for face in [[0.0, 0.0, -1.0, 1.0, _ups[i]], [-DECK, -DECK, -1.0, 1.0, -_ups[i]], [0.0, -DECK, -1.0, -1.0, -_ways[i]],
			[0.0, -DECK, 1.0, 1.0, _ways[i]]]:
		on.add(_point(i, -0.5, face[0]) + way * face[2], _point(i, 0.5, face[0]) + way * face[2],
			_point(i, 0.5, face[1]) + way * face[3], _point(i, -0.5, face[1]) + way * face[3], face[4], _sides[i], 0.0, 0.3, bit)


## Where its chevrons go, and which way they point: [place, how far along].
func chevrons() -> Array:
	return _along(1.7, func(kind: int) -> bool: return kind != Track.AIR, 0.02)


## ... and its hoops.
func hoops() -> Array:
	return _along(HOOPS, func(kind: int) -> bool: return kind == Track.AIR, RIDE)


func _along(apart: float, on: Callable, out: float) -> Array:
	var all := []
	var next := apart * 0.5
	for i in _deck.size():
		if _far[i] < next:
			continue
		next += apart
		if on.call(_kind[i]):
			all.append([Transform3D(Basis(_sides[i], _ups[i], -_ways[i]), _point(i, 0.0, out)), _far[i]])
	return all


## Behind him once he's through: always solid, but there's nothing to see until then.
func _build_barrier() -> void:
	var box := Vector3(0.1, 1.0, 1.0) if absf(leaving.x) > 0.5 else Vector3(1.0, 1.0, 0.1)
	var at := _deck[-1] - leaving * STOP + Vector3.UP * 0.5
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box + Vector3.UP * 3.0
	body.add_child(shape)
	body.position = at + Vector3.UP * 1.5
	add_child(body)
	_barrier = MeshInstance3D.new()
	_barrier.mesh = BoxMesh.new()
	_barrier.mesh.size = box
	var field := ShaderMaterial.new()
	field.shader = load("res://scripts/gate_barrier.gdshader")
	field.set_shader_parameter("tint", Color(1.0, 0.16, 0.1))
	_barrier.material_override = field
	_barrier.position = at
	_barrier.visible = false
	add_child(_barrier)
