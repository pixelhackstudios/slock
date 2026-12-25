class_name Christmas
extends MultiMeshInstance3D
## Christmas: all December and New Year's Day, by the computer's calendar, Slock wears a Santa hat and it snows over the
## city. It comes back by itself every year. This is the snow (snow.gdshader), wherever the camera is; the hat's in here
## too. It's only for show.

const FLAKES := 1500

static var on := _in_season()


static func _in_season() -> bool:
	var today := Time.get_date_dict_from_system()
	return today.month == Time.MONTH_DECEMBER or (today.month == Time.MONTH_JANUARY and today.day == 1)


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 25
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	var look := ShaderMaterial.new()
	look.shader = load("res://scripts/snow.gdshader")
	multimesh.mesh.material = look
	multimesh.instance_count = FLAKES
	for i in FLAKES:
		multimesh.set_instance_transform(i, Transform3D())
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6) # it's always round the camera
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## The Santa hat (models/santa_hat.glb), standing on its origin. Its cloth folds over whichever way the wind blows it.
class Hat extends Node3D:
	const STIFFNESS := 130.0      # how fast the cloth goes where the wind sends it ...
	const DAMPING := 11.0         # ... and how soon it settles
	const DROOP := 0.62           # how far over it hangs when there's no wind (1: right over)
	const GALE := 14.0            # the speed that blows it right over, in its own sizes a second
	const TIP := 0.2              # how far the whole hat tips back in that, radians
	const FLUTTER := 0.07         # how much the cloth flaps in it

	var _lean := Vector2(DROOP, 0)
	var _speed := Vector2.ZERO
	var _way := Vector2.RIGHT     # the way it was last blown: it hangs that way when it stops
	var _looks: Array[ShaderMaterial] = []

	func _init() -> void:
		var model: Node3D = load("res://models/santa_hat.glb").instantiate()
		add_child(model)
		var shader: Shader = load("res://scripts/santa_hat.gdshader")
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var given: BaseMaterial3D = part.mesh.surface_get_material(0)
			var look := ShaderMaterial.new()
			look.shader = shader
			look.set_shader_parameter("color", given.albedo_color)
			look.set_shader_parameter("fur", 1.0 if given.resource_name == "fur" else 0.0)
			part.material_override = look
			_looks.append(look)

	## It's moving at `velocity` (x and z, its own sizes a second): the wind blows it back.
	func blow(velocity: Vector2, delta: float) -> void:
		var wind := minf(velocity.length() / GALE, 1.0)
		if wind > 0.05:
			_way = -velocity.normalized()
		hang(_way * lerpf(DROOP, 1.0, wind), delta)
		rotation = Vector3(_lean.y, 0, -_lean.x) * TIP * wind
		var flap := _way.orthogonal() * sin(Time.get_ticks_msec() * 0.028) * FLUTTER * wind
		for look in _looks:
			look.set_shader_parameter("lean", _lean + flap)

	## The cloth goes over to `lean` (x and z; 1 is right over), in its own time.
	func hang(lean: Vector2, delta: float) -> void:
		delta = minf(delta, 1.0 / 30.0)
		_speed += (STIFFNESS * (lean - _lean) - DAMPING * _speed) * delta
		_lean = (_lean + _speed * delta).limit_length(1.15)
		for look in _looks:
			look.set_shader_parameter("lean", _lean)
