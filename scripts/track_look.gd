class_name TrackLook
## A chase's materials and block meshes, shared by every stage, and how far along it's come together and been
## eaten (see track_fly.gdshaderinc).

const SKIRT := 1.1                # how deep a block is under its floor

static var _blocks := {}          # texture set -> material
static var _glow: ShaderMaterial
static var _meshes := {}


## One of the maze's texture sets, on blocks that fly.
static func block(set_name: String) -> ShaderMaterial:
	if not _blocks.has(set_name):
		var like := Section._look(set_name)
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/track_block.gdshader")
		m.set_shader_parameter("albedo_map", like.albedo_texture)
		m.set_shader_parameter("normal_map", like.normal_texture)
		m.set_shader_parameter("orm_map", like.orm_texture)
		m.set_shader_parameter("tint", Vector3(like.albedo_color.r, like.albedo_color.g, like.albedo_color.b))
		if like.emission_enabled:
			m.set_shader_parameter("glow_map", like.emission_texture)
		m.set_shader_parameter("glow", Section.PIPE_GLOW)
		_blocks[set_name] = m
	return _blocks[set_name]


static func glow() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = load("res://scripts/rails.gdshader")
	return _glow


## Something that just glows, and stays put.
static func plain(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m


## Every frame: how far along it's coming together, how much of it is gone, and where Slock is.
static func set_reach(built: float, eaten: float, me: float) -> void:
	for m: ShaderMaterial in _blocks.values() + [glow()]:
		m.set_shader_parameter("built", built)
		m.set_shader_parameter("eaten", eaten)
		m.set_shader_parameter("me", me)


## A whole block of the maze's, all round, to go on its own: a "wall", a bit of "floor" or a bit of "ramp".
static func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	Section._load_kit()
	var m := ArrayMesh.new()
	if kind == "wall":
		_kit_surface(m, ["wall_cap"], "cap")
		_kit_surface(m, ["wall_edge", "wall_side"], "wall")
	else:
		_kit_surface(m, ["floor"], kind)
	var skirt := Trick.Quads.new()
	for k in 4:
		var out: Vector3 = Section.FACE_NORMALS[k]
		var u := Vector3.UP.cross(out)
		var a := out * 0.5 - u * 0.5
		var b := out * 0.5 + u * 0.5
		skirt.add(a, a + Vector3.DOWN * SKIRT, b + Vector3.DOWN * SKIRT, b, out, u, 0.0, SKIRT, Vector2.ZERO)
	skirt.add(Vector3(-0.5, -SKIRT, -0.5), Vector3(-0.5, -SKIRT, 0.5), Vector3(0.5, -SKIRT, 0.5), Vector3(0.5, -SKIRT, -0.5),
		Vector3.DOWN, Vector3.RIGHT, 0.0, 1.0, Vector2.ZERO)
	skirt.commit(m, block("cliff"))
	_meshes[kind] = m
	return m


static func _kit_surface(on: ArrayMesh, pieces: Array, look: String) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var triangles := PackedInt32Array()
	for piece: String in pieces:
		for k in (1 if pieces.size() == 1 else 4):
			var copy: Array = Section._kit[piece][k]
			for i: int in Section._triangles(piece, 1):
				triangles.append(i + at.size())
			at.append_array(copy[0])
			normals.append_array(copy[1])
			tangents.append_array(copy[2])
			uvs.append_array(copy[3])
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = triangles
	on.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	on.surface_set_material(on.get_surface_count() - 1, block(look))


## Lots of `of`, each its own block: [[place, how far along, colour, how far along the track comes together there], ...].
static func many(of: Mesh, them: Array, from: float, look: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = of
	mm.instance_count = them.size()
	for i in them.size():
		mm.set_instance_transform(i, them[i][0])
		mm.set_instance_custom_data(i, Color(them[i][1] - from, float(i % 997) + 0.5, them[i][1] - them[i][3], 0))
		mm.set_instance_color(i, them[i][2])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = look
	mi.extra_cull_margin = 30.0
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.set_instance_shader_parameter("from", from)
	return mi
