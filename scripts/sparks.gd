class_name Sparks
extends Node3D
## Everything that flies off when something happens: sparks (all of them one particle system, thrown a few at a time),
## shockwave rings, and flashes of light. Looks only. Distances and speeds are in world units.

const MOST := 3000                # sparks in the air at once
const RINGS := 8                  # rings and flashes at once: the oldest is reused
const FLASHES := 5

var _bits: GPUParticles3D
var _rings: Array[MeshInstance3D] = []
var _ring_times: Array[Vector2] = [] # each ring's (age, life)
var _flashes: Array[OmniLight3D] = []
var _flash_times: Array[Vector3] = [] # each flash's (age, life, energy)
var _next_ring := 0
var _next_flash := 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_bits = GPUParticles3D.new()
	_bits.amount = MOST
	_bits.lifetime = 1.5
	_bits.fixed_fps = 0
	_bits.emitting = false
	_bits.local_coords = false
	_bits.top_level = true
	_bits.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4) # never culled
	_bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flight := ShaderMaterial.new()
	flight.shader = load("res://scripts/sparks.gdshader")
	_bits.process_material = flight
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.vertex_color_use_as_albedo = true
	look.disable_fog = true
	var bit := BoxMesh.new()
	bit.material = look
	_bits.draw_pass_1 = bit
	add_child(_bits)

	var wave := ShaderMaterial.new()
	wave.shader = load("res://scripts/ring.gdshader")
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 2.0
	flat.material = wave
	for i in RINGS:
		var ring := MeshInstance3D.new()
		ring.mesh = flat
		ring.top_level = true
		ring.visible = false
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
		_ring_times.append(Vector2.ZERO)
	for i in FLASHES:
		var light := OmniLight3D.new()
		light.top_level = true
		light.visible = false
		add_child(light)
		_flashes.append(light)
		_flash_times.append(Vector3.ZERO)


## One spark. `fall` 0 flies straight and never slows; `stretch` draws it out by that many seconds of its speed.
func spark(at: Vector3, velocity: Vector3, color: Color, life: float, thick: float, fall := 22.0, stretch := 0.035) -> void:
	_bits.emit_particle(Transform3D(Basis(), at), velocity, color, Color(life, fall, stretch, thick),
		GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR
		| GPUParticles3D.EMIT_FLAG_CUSTOM)


## `count` sparks from `at`, up to `speed` fast: every way (and upwards), or mostly along `way`.
func burst(at: Vector3, color: Color, count: int, speed: float, size := 1.0, way := Vector3.ZERO, life := 0.6) -> void:
	for i in count:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.3), randf_range(-1, 1)).normalized()
		if way != Vector3.ZERO:
			dir = (way + dir * 0.75).normalized()
		spark(at + dir * 0.15 * size, dir * speed * randf_range(0.3, 1.0), color * randf_range(0.6, 1.4),
			life * randf_range(0.5, 1.2), randf_range(0.02, 0.055) * size)


## A shockwave `radius` across, flat, at `at`.
func ring(at: Vector3, color: Color, radius: float, life := 0.5) -> void:
	var r := _rings[_next_ring]
	r.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), at)
	r.set_instance_shader_parameter("color", color)
	r.set_instance_shader_parameter("t", 0.0)
	r.visible = true
	_ring_times[_next_ring] = Vector2(0.0, life)
	_next_ring = (_next_ring + 1) % RINGS


## A flash that lights the maze round it.
func flash(at: Vector3, color: Color, energy: float, reach: float, life := 0.25) -> void:
	var light := _flashes[_next_flash]
	light.global_position = at
	light.light_color = color
	light.omni_range = reach
	light.light_energy = energy
	light.visible = true
	_flash_times[_next_flash] = Vector3(0.0, life, energy)
	_next_flash = (_next_flash + 1) % FLASHES


func _process(delta: float) -> void:
	for i in RINGS:
		if _rings[i].visible:
			_ring_times[i].x += delta
			var t := _ring_times[i].x / _ring_times[i].y
			_rings[i].visible = t < 1.0
			_rings[i].set_instance_shader_parameter("t", minf(t, 1.0))
	for i in FLASHES:
		if _flashes[i].visible:
			_flash_times[i].x += delta
			var left := 1.0 - _flash_times[i].x / _flash_times[i].y
			_flashes[i].visible = left > 0.0
			_flashes[i].light_energy = _flash_times[i].z * left * left
