class_name TrackCity
extends MultiMeshInstance3D
## The city round one stage of a chase. The game's own (night.gd) stands clear of a course that goes straight
## on; this track goes wherever it likes, so its city is laid out round it: the same megablocks, low under the track,
## crowding up beside it, and never through it or between it and the camera.

const APART := 95.0               # one block to this much ground
const SIDE := 75.0                # how far out it goes, past the furthest the track goes that way
const UNDER := 19.0               # what's under the track is at least this far down ...
const NEAR := 7.0                 # ... which is anything this close to it
const LEAN := 0.32                # beyond that, on the camera's side they can be higher the further off they are: this much a block
const TALLEST := 24.0             # over the track
const TALL := 70.0
const RISE := 1.6                 # seconds for it to come up

var _them := PackedFloat32Array()


## Lay it out round a stage, given places all over it (the last, its end), from `south`. The slow bit: it can be done on
## another thread, before it joins the scene.
func lay_out(track: PackedVector3Array, south: float, luck_seed: int) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = luck_seed
	var low := Vector3.INF
	var high := -Vector3.INF
	for p in track:
		low = low.min(p)
		high = high.max(p)
	var end := track[-1]
	low = Vector3(low.x - SIDE, 0, end.z)
	high = Vector3(high.x + SIDE, 0, south)
	for i in roundi((high.x - low.x) * (high.z - low.z) / APART):
		var size := Vector3(luck.randi_range(1, 4) * Night.GRID, TALL, luck.randi_range(1, 4) * Night.GRID)
		var at := Vector3(snappedf(luck.randf_range(low.x, high.x), Night.GRID), 0, snappedf(luck.randf_range(low.z, high.z), Night.GRID))
		# The next stage starts at the end of this one, and could go either way from there.
		var most := end.y + _over(at.z - size.z * 0.5 - end.z, false)
		var nearest := INF
		var level := end.y
		for p in track:
			var off := maxf(absf(p.x - at.x) - size.x * 0.5, absf(p.z - at.z) - size.z * 0.5)
			most = minf(most, p.y + _over(off, at.z + size.z * 0.5 < p.z))
			if off < nearest:
				nearest = off
				level = p.y
		var top := minf(most, level + luck.randf_range(-20.0, TALLEST)) - luck.randf_range(0.0, 7.0)
		_them.append_array([size.x, 0, 0, at.x, 0, size.y, 0, top - size.y * 0.5, 0, 0, size.z, at.z,
			luck.randf(), 0.0, luck.randf_range(Night.SWING.x, Night.SWING.y), 0.0])


## How high over the track something `off` from it can be, there or `beyond` it (as the camera sees it).
static func _over(off: float, beyond: bool) -> float:
	if off < NEAR:
		return -UNDER
	return TALLEST if beyond else (off - NEAR) * LEAN - 6.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var look := ShaderMaterial.new()
	look.shader = load("res://scripts/megablocks.gdshader")
	look.set_shader_parameter("snow", 1.0 if Christmas.on else 0.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = BoxMesh.new()
	multimesh.mesh.material = look
	multimesh.instance_count = _them.size() / 16
	multimesh.buffer = _them
	_them.clear()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position.y = -TALL
	create_tween().tween_property(self, "position:y", 0.0, RISE).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
