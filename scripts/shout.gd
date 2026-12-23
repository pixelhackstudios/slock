class_name Shout
extends Node3D
## The words the game shouts, in its own typeface (fonts/slock.ttf, drawn by art-work/font.py), out in the 3D world where
## they glow and bloom. Two kinds:
##   say()     a big word across the upper screen, and a small line under it. It slams in from the left, smeared by its
##             own speed, creeps while you read it, and shoots off to the right. The next one waits its turn.
##   points()  what you're earning, running up beside Slock: each gain bumps the number, a long run gets bigger and
##             hotter, the old numbers stream up off it, and when the run ends so does the last one.
## Child of the camera, so it's always square to the screen.

const AWAY := 12.0                # how far in front of the camera the words are
const VIEW := 40.0                # degrees: the view they're sized for (rush.gd widens it)
const BIG := 0.86                 # a big word's height, world units there
const SMALL := 0.30               # the line under it
const TOP := 1.75                 # the big word's baseline above the middle of the screen
const WIDEST := 10.5              # a longer word is shrunk to this
const IN := 0.17                  # seconds to slam in ...
const OUT := 0.16                 # ... and to shoot off
const LEAST := 0.45               # a word stays at least this long, whatever's waiting
const WAITING := 3                # words waiting at most: older ones are dropped

const RUN_GAP := 0.75             # seconds without points that end a run
const RUN_SIZE := 0.40            # the number's height
const RUN_BIG := 2500.0           # a run worth this many points is at its biggest and hottest
const STREAM_GAP := 0.13          # seconds between the old numbers streaming off it
const HEAT := [Color(1.0, 0.86, 0.45), Color(1.0, 0.6, 0.12), Color(1.0, 0.24, 0.1), Color(1.0, 0.12, 0.42)]

var target: Node3D                # what points() runs beside: Slock
var _big: Word
var _small: Word
var _born := 0.0
var _until := 0.0
var _leaving := -1.0              # when it started shooting off (-1: it hasn't)
var _queue: Array[Array] = []
var _run: Word
var _run_total := 0
var _run_last := -10.0
var _run_bump := 0.0
var _run_at := Vector2.ZERO
var _streamed := 0.0
var _streams: Array[Dictionary] = [] # old numbers on their way up
var _clock := 0.0


func _ready() -> void:
	position.z = -AWAY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_big = Word.new(3, 4)
	_small = Word.new(3)
	_run = Word.new(1)
	_run.split(0.85)
	for w: Word in [_big, _small, _run]:
		w.visible = false
		add_child(w)
	Word.make_letters()


## Shout `text`, with `sub` under it, for about `seconds`.
func say(text: String, color: Color, sub := "", seconds := 1.1) -> void:
	_queue.append([text, color, sub, seconds])
	if _queue.size() > WAITING:
		_queue.pop_front()


## `n` more points, on top of the run that's going.
func points(n: int) -> void:
	if _clock - _run_last > RUN_GAP:
		_run_total = 0
	elif _clock - _streamed > STREAM_GAP and _run.visible:
		_streamed = _clock
		_stream(0.55)
	_run_total += n
	_run_last = _clock
	_run_bump = 1.0
	_run.write("+%d" % _run_total)
	_run.visible = true


func clear() -> void:
	_queue.clear()
	_big.visible = false
	_small.visible = false
	_run.visible = false
	_run_last = -10.0
	for s in _streams:
		s.word.queue_free()
	_streams.clear()


func _process(delta: float) -> void:
	_clock += delta
	var camera := get_parent() as Camera3D
	scale = Vector3.ONE * tan(deg_to_rad(camera.fov * 0.5)) / tan(deg_to_rad(VIEW * 0.5)) # the same size however wide the view
	_show_big()
	_show_run(delta, camera)


func _show_big() -> void:
	if _big.visible:
		var up := _clock - _born
		if _leaving < 0.0 and (_clock > _until or (not _queue.is_empty() and up > LEAST)):
			_leaving = _clock
		if _leaving >= 0.0 and _clock - _leaving > OUT:
			_big.visible = false
			_small.visible = false
	if not _big.visible:
		if _queue.is_empty():
			return
		var next: Array = _queue.pop_front()
		_big.write(next[0])
		_big.hue = next[1]
		_small.write(next[2])
		_small.hue = next[1].lerp(Color.WHITE, 0.55)
		_born = _clock
		_until = _clock + next[3]
		_leaving = -1.0
		_big.visible = true
		_small.visible = next[2] != ""
	var t := _clock - _born
	var fit := BIG * minf(1.0, WIDEST / (_big.width * BIG))
	# In: from the left, fast, smeared out and leaning into it; it stops dead and rocks back upright.
	var come := clampf(t / IN, 0.0, 1.0)
	var rush := pow(1.0 - come, 3.0)
	var rock := exp(-9.0 * maxf(0.0, t - IN)) * sin(maxf(0.0, t - IN) * 34.0) if t > IN else 0.0
	var x := -11.0 * rush + 0.22 * t
	var stretch := 1.0 + 1.5 * rush - 0.10 * rock
	var lean := 0.55 * rush - 0.22 * rock
	var grow := 1.0 + 0.55 * rush + 0.05 * rock + 0.02 * t
	var fade := clampf(come * 2.5, 0.0, 1.0)
	var smear := rush
	if _leaving >= 0.0: # out: to the right, faster and faster
		var go := clampf((_clock - _leaving) / OUT, 0.0, 1.0)
		x += 13.0 * go * go * go
		stretch += 1.8 * go * go
		lean += 0.6 * go
		fade *= 1.0 - go * go
		smear = go * go
	_big.pose(Vector3(x, TOP, 0), fit * grow, stretch, lean, fade, smear)
	_big.glint(lerpf(-1.0, _big.width + 1.5, clampf((t - IN) / 0.4, 0.0, 1.0)) - _big.width * 0.5)
	if _small.visible:
		var late := clampf((t - 0.09) / IN, 0.0, 1.0)
		var back := pow(1.0 - late, 3.0)
		var out_x := x - 0.22 * t if _leaving >= 0.0 else 0.0
		_small.pose(Vector3(9.0 * back - 0.12 * t + out_x, TOP - 0.52, 0), SMALL, 1.0 + back, 0.0,
			fade * clampf(late * 2.0, 0.0, 1.0), 0.0)


func _show_run(delta: float, camera: Camera3D) -> void:
	for s in _streams.duplicate():
		var f: float = (_clock - s.born) / s.life
		if f >= 1.0:
			s.word.queue_free()
			_streams.erase(s)
			continue
		var up := 1.0 - (1.0 - f) * (1.0 - f)
		s.word.pose(Vector3(s.at.x + 0.55 * up, s.at.y + s.rise * up, 0), s.size * (1.0 - 0.35 * f), 1.0, 0.0,
			s.alpha * (1.0 - f * f), 0.0)
	if not _run.visible or target == null:
		return
	# Up and to the right of Slock, trailing a little behind it as it moves.
	var at := camera.global_transform.affine_inverse() * target.get_global_transform_interpolated().origin
	var goal := Vector2(at.x, at.y) * (AWAY / maxf(1.0, -at.z)) / scale.x + Vector2(0.5, 0.62)
	_run_at = goal if _clock - _run_last < delta * 1.5 and _run_total <= 30 else _run_at.lerp(goal, 1.0 - exp(-14.0 * delta))
	_run_bump = lerpf(_run_bump, 0.0, 1.0 - exp(-13.0 * delta))
	_run.hue = _heat()
	_run.pose(Vector3(_run_at.x + _run.width * _run_size() * 0.5, _run_at.y, 0), _run_size() * (1.0 + 0.32 * _run_bump), 1.0,
		0.10 * _run_bump, 1.0, 0.0)
	if _clock - _run_last > RUN_GAP * 0.6: # it's over: the total goes up
		_run.visible = false
		_run_last = -10.0
		_stream(1.0)


func _hot() -> float:
	return sqrt(clampf(_run_total / RUN_BIG, 0.0, 1.0))


func _run_size() -> float:
	return RUN_SIZE * (1.0 + 0.9 * _hot())


func _heat() -> Color:
	var h := _hot() * (HEAT.size() - 1)
	return HEAT[int(h)].lerp(HEAT[mini(int(h) + 1, HEAT.size() - 1)], h - int(h))


## The number as it is now goes streaming up and away.
func _stream(alpha: float) -> void:
	var w := Word.new(0)
	w.split(0.85)
	add_child(w)
	w.write(_run.text)
	w.hue = _heat()
	_streams.append({"word": w, "born": _clock, "life": 0.5 + 0.35 * alpha, "at": Vector2(_run.position.x, _run_at.y + _run_size() * (1.3 if alpha < 1.0 else 0.0)),
		"rise": 0.9 + 0.8 * alpha, "size": _run_size() * (0.55 + 0.45 * alpha), "alpha": alpha})


## A word: its letters, a dark edge behind them so it reads over anything, and `ghosts` of itself strung out behind when
## it moves fast.
class Word extends Node3D:
	static var _face_font: Font
	static var _edge_font: Font
	const PX := 64                # the size letters are made at, in pixels: how smooth their curves are
	const CAPITAL := 0.7          # a capital's height, in ems (art-work/font.py)
	static var _letters := {}     # [character, font] -> see _letter
	static var _looks := {}       # render priority -> material: what's drawn over what

	var text := ""
	var width := 1.0              # in capital heights
	var hue := Color.WHITE
	var _face := MeshInstance3D.new()
	var _edge := MeshInstance3D.new()
	var _ghosts: Array[MeshInstance3D] = []

	## `layer`: words on a higher one are drawn over the others.
	func _init(layer: int, ghosts := 0) -> void:
		if _face_font == null:
			_face_font = load("res://fonts/slock.ttf")
			_edge_font = load("res://fonts/slock_edge.ttf") # the same letters, swollen: they line up
		for i in ghosts:
			_ghosts.append(MeshInstance3D.new())
		var first := 100 + layer * 5
		for g in _ghosts:
			_add(g, first)
		_add(_edge, first + 1)
		_add(_face, first + 2)

	func _add(part: MeshInstance3D, order: int) -> void:
		if not _looks.has(order):
			_looks[order] = ShaderMaterial.new()
			_looks[order].shader = load("res://scripts/shout.gdshader")
			_looks[order].render_priority = order
		part.material_override = _looks[order]
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)

	## `split`: how far up the colour goes (0..1); above that it's white.
	func split(at: float) -> void:
		_face.set_instance_shader_parameter("split", at)

	func write(what: String) -> void:
		if what == text:
			return
		text = what
		_face.mesh = _spell(text, _face_font)
		_edge.mesh = _spell(text, _edge_font)
		for g in _ghosts:
			g.mesh = _face.mesh
		var box := _face.mesh.get_aabb() if text != "" else AABB()
		width = maxf(0.1, box.size.x)
		_face.position = Vector3(-box.get_center().x, 0, 0)
		_edge.position = _face.position

	## `what` as one flat mesh, its baseline at y = 0. Put together from letters made once each: making them takes long
	## enough to stall a frame, and the points change many times a second.
	static func _spell(what: String, font: Font) -> ArrayMesh:
		var points := PackedVector3Array()
		var corners := PackedInt32Array()
		var x := 0.0
		for c in what:
			var letter := _letter(c, font)
			var first := points.size()
			for p: Vector3 in letter[0]:
				points.append(Vector3(p.x + x, p.y, 0))
			for k: int in letter[1]:
				corners.append(first + k)
			x += letter[2]
		var mesh := ArrayMesh.new()
		if not points.is_empty():
			var surface := []
			surface.resize(Mesh.ARRAY_MAX)
			surface[Mesh.ARRAY_VERTEX] = points
			surface[Mesh.ARRAY_INDEX] = corners
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		return mesh

	## One letter: [its points, its triangles, how far on the next one starts].
	static func _letter(c: String, font: Font) -> Array:
		var key := [c, font]
		if not _letters.has(key):
			var points := PackedVector3Array()
			var corners := PackedInt32Array()
			if c != " ":
				var m := TextMesh.new()
				m.text = c
				m.font = font
				m.font_size = PX
				m.pixel_size = 1.0 / (PX * CAPITAL)
				m.depth = 0.0
				m.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				m.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
				var made := m.get_mesh_arrays()
				corners = made[Mesh.ARRAY_INDEX]
				for p: Vector3 in made[Mesh.ARRAY_VERTEX]:
					points.append(p - Vector3(0, font.get_descent(PX) / (PX * CAPITAL), 0))
			_letters[key] = [points, corners, font.get_char_size(c.unicode_at(0), PX).x / (PX * CAPITAL)]
		return _letters[key]

	## Make every letter now (as the game loads), so none has to be made in play.
	static func make_letters() -> void:
		for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+-×!·":
			for font in [_face_font, _edge_font]:
				_letter(c, font)

	## Where it is, a capital's height, how it's drawn out, how far it leans over, how solid, and how much it's smeared.
	func pose(at: Vector3, size: float, stretch: float, lean: float, fade: float, smear: float) -> void:
		transform = Transform3D(Vector3(stretch * size, 0, 0), Vector3(lean * size, size, 0), Vector3(0, 0, size), at)
		_face.set_instance_shader_parameter("hue", hue)
		_face.set_instance_shader_parameter("fade", fade)
		_edge.set_instance_shader_parameter("hue", Color(0.012, 0.014, 0.02, 0.88))
		_edge.set_instance_shader_parameter("plain", 1.0)
		_edge.set_instance_shader_parameter("fade", fade)
		for i in _ghosts.size():
			var g := _ghosts[i]
			g.visible = smear > 0.004
			g.position = _face.position + Vector3.LEFT * smear * (i + 1) * 1.1
			g.set_instance_shader_parameter("hue", hue * 1.4)
			g.set_instance_shader_parameter("plain", 1.0)
			g.set_instance_shader_parameter("fade", fade * 0.4 / (i + 1))

	func glint(x: float) -> void:
		_face.set_instance_shader_parameter("glint", x - _face.position.x)
