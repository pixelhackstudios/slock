extends SceneTree
## Exports the game's world for the website (website/public/world/), built by the game's own code so the site shows
## exactly what the game draws:
##   section-<i>.glb   each section's visible mesh, its materials swapped for plain ones named after their texture set
##                     (the site puts the textures back on)
##   world.json        what the site needs to dress and play each section: the layout, the tiles and their floor
##                     heights, where the pellets, pickups, swurms, gate and booster chevrons are
##                     (`loose`: the walls of the first section that Slock of Steel goes through; its mesh has floor there)
##   block.glb         one wall block, to stand in those places until it's smashed
##   stage.glb         the ledge the logo stands on (intro.gd)
##   jelly.glb         the rounded block Slock and the swurms are made of
##   textures/         the maze's textures as WebP, at web sizes
##   models/           copies of the pickups, gate, chevron, logo and controller (models/*.glb)
## and the lettering (website/public/slock.ttf).
##
## From the repository root, with Godot 4.7:
##   godot --path . --script website/tools/export_world.gd -- [seed] [sections]
## then run `npm run world` in website/ to compress the meshes.

const OUT := "res://website/public/world"
const TEXTURE_SIZES := {"floor": 1024, "cap": 1024, "wall": 512, "cliff": 512, "ramp": 512, "pen": 512}
const MODELS := ["clock", "key", "steel", "clear_dots", "close_traps", "slug_pack", "extra_slug", "slug", "gate", "chevron",
	"logo", "controller"]
const LOOSE: Array[Vector2i] = [Vector2i(21, 11), Vector2i(22, 11), Vector2i(23, 11), Vector2i(25, 11), Vector2i(27, 11)]

var run_seed := 20261005
var count := 6
var stage: Section
var block: Section


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		run_seed = int(args[0])
	if args.size() > 1:
		count = int(args[1])
	seed(run_seed) # the powerups' kinds are picked at random as they're placed
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "/textures"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "/models"))
	var sections: Array[Section] = []
	for i in count:
		var s := Section.new(i, run_seed)
		if i > 0:
			s.near_edge = sections[-1].near_edge - Section.length_of(i - 1)
		root.add_child(s)
		sections.append(s)
	var row := func(ends: String, middle: String) -> String: return ends + middle.repeat(39) + ends
	stage = _made([row.call("#", "#"), row.call("#", "#"), row.call("#", "#"), row.call("#", "."), row.call("#", "_")])
	block = _made(["_____", "_____", "__#__", "_____", "_____"])
	_export.call_deferred(sections)


func _made(layout: Array) -> Section:
	var s := Section.new(0, 0)
	s.given_layout.assign(layout)
	root.add_child(s)
	return s


func _export(sections: Array[Section]) -> void:
	while not (sections + [stage, block]).all(func(s: Section) -> bool: return s.built):
		await process_frame
	var world := {"seed": run_seed, "sections": sections.map(_describe), "loose": []}
	world.stage = {"items": _describe(stage).items, "rows": range(5).map(func(i: int) -> float: return stage.row_z(i))}
	for t in LOOSE:
		if not sections[0].blast_wall(t):
			push_error("%s isn't an inner wall: pick other ones for this seed" % t)
		world.loose.append([t.x, t.y])
	for i in 30: # (its mesh is made again in the background)
		await process_frame
	for s in sections:
		_write_mesh(s, "section-%d" % s.index)
	_write_mesh(stage, "stage")
	_write_mesh(block, "block", ["cap", "wall"], -block.tile_centre(Vector2i(2, 2)))
	var f := FileAccess.open(OUT + "/world.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(world))
	f.close()
	_write_jelly()
	_write_textures()
	for name in MODELS:
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://models/%s.glb" % name),
			ProjectSettings.globalize_path(OUT + "/models/%s.glb" % name))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://fonts/slock.ttf"), ProjectSettings.globalize_path(OUT + "/../slock.ttf"))
	print("exported %d sections (seed %d) to %s" % [sections.size(), run_seed, ProjectSettings.globalize_path(OUT)])
	quit()


## A section's visible mesh (its strips) as <file>.glb, moved by `shift`; only its `sets` (texture sets), if given.
func _write_mesh(s: Section, file: String, sets := [], shift := Vector3.ZERO) -> void:
	var names := {Section._brink_look(): "brink"} # material -> texture set
	for set_name in Section._looks:
		names[Section._looks[set_name]] = set_name
	var plain := {} # texture set -> a plain material with its name
	var holder := Node3D.new()
	holder.name = file
	for strip: MeshInstance3D in s._strips:
		var mesh := ArrayMesh.new()
		for i in strip.mesh.get_surface_count():
			var set_name: String = names[strip.mesh.surface_get_material(i)]
			if not sets.is_empty() and set_name not in sets:
				continue
			var k := mesh.get_surface_count()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, strip.mesh.surface_get_arrays(i))
			if not plain.has(set_name):
				var m := StandardMaterial3D.new()
				m.resource_name = set_name
				plain[set_name] = m
			mesh.surface_set_material(k, plain[set_name])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = shift
		if mesh.get_surface_count() > 0:
			holder.add_child(mi)
	_write_glb(holder, OUT + "/%s.glb" % file)


func _write_glb(node: Node, path: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(node, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("couldn't write %s (%d)" % [path, err])
	node.free()


func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _describe(s: Section) -> Dictionary:
	var floors := [] # [col][row]: floor height at the near-left, near-right, far-right and far-left corners
	for col in s.width:
		var column := []
		for row in s.length:
			var f := s._floor_corners(col, row)
			column.append([snappedf(f[0], 0.0001), snappedf(f[1], 0.0001), snappedf(f[2], 0.0001), snappedf(f[3], 0.0001)])
		floors.append(column)
	var items := [] # pellets, power pellets, clocks, keys and powerups
	for key: Vector2i in s.pellets:
		var kind: String = Section.Eaten.keys()[s.pellets[key]].to_lower()
		var c := s.tile_centre(key)
		items.append({"tile": [key.x, key.y], "kind": kind, "at": _v3(Vector3(c.x, s._heights[key], c.z))})
	var chevrons := []
	for child in s.get_children():
		if child is Node3D and child.scene_file_path == "res://models/chevron.glb":
			var b: Basis = child.basis
			chevrons.append({"at": _v3(child.position), "basis": _v3(b.x) + _v3(b.y) + _v3(b.z)})
	var homes := []
	for h in s.swurm_homes:
		homes.append([h.x, h.y])
	return {
		"index": s.index, "tile": s.tile, "floor": s.floor_y, "prevFloor": s._prev_floor, "nearEdge": s.near_edge,
		"width": s.width, "length": s.length, "centre": s.centre, "mazeLeft": s.maze_left, "mazeRight": s.maze_right,
		"mazeStart": s.maze_start, "side": [s._side.x, s._side.y, s._side.z], "layout": s.layout,
		"tiles": s.tiles.duplicate(true), "levels": s.levels, "floors": floors,
		"start": _v3(s.start_position(Slock.HEIGHT_RATIO * s.tile)), "exit": _v3(s.tile_centre(s.exit_tile())),
		"landing": [s.landing_tile().x, s.landing_tile().y],
		"items": items, "chevrons": chevrons, "swurmHomes": homes,
		"swurms": MazeGen.swurm_count(s.index), "swurmSpeed": MazeGen.swurm_speed(s.index),
	}


## The rounded block (models/SlockJelly.fbx) as jelly.glb.
func _write_jelly() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "jelly"
	var mesh: Mesh = Jelly.mesh().duplicate()
	for k in mesh.get_surface_count():
		mesh.surface_set_material(k, StandardMaterial3D.new())
	mi.mesh = mesh
	var holder := Node3D.new()
	holder.add_child(mi)
	_write_glb(holder, OUT + "/jelly.glb")


## The maze's textures (textures/maze/<set>_<map>.png) as WebP: albedo, normal and ORM (and the pen's glow).
func _write_textures() -> void:
	for set_name in TEXTURE_SIZES:
		var size: int = TEXTURE_SIZES[set_name]
		for map in ["albedo", "normal", "orm", "emission"]:
			var src := ProjectSettings.globalize_path("res://textures/maze/%s_%s.png" % [set_name, map])
			if not FileAccess.file_exists(src):
				continue
			var img := Image.load_from_file(src)
			img.convert(Image.FORMAT_RGB8)
			if img.get_width() != size:
				img.resize(size, size, Image.INTERPOLATE_LANCZOS)
			img.save_webp(ProjectSettings.globalize_path(OUT + "/textures/%s_%s.webp" % [set_name, map]), true, 0.9)
