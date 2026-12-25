class_name TrackCourse
extends Section
## One stage of a chase (chase.gd), built from its plan (track_plan.gd). Its floors aren't all at one height, but no two
## ever share a spot, so everything that looks things up by tile works as it does in the maze. The blocks you see each fly
## in as the track gets to them and tumble away once it's been eaten (track_fly.gdshaderinc); what Slock slides on is all
## there from the start. There's no way off it but down a vent: every wall goes on up, unseen, further
## than he can get.

const GUARD := 3.0                # how much higher than they look the walls really are
const VAULT := 1.35               # how far a tunnel's roof rises over its walls, in the middle
const VAULT_STEPS := 14
const GLASS := 0.1                # how solid the roof looks from inside
const GOLD_REACH := 0.95          # how near Slock gets the gold
const GOLD_COLOR := Color(1.0, 0.66, 0.14)
const SOUTH := 90.0               # how far the city goes back from the very start
const POP := 0.3                  # seconds for the bigger things to pop up

var plan: TrackPlan
var origin: Vector2i              # its (0, 0) tile, as the plan counts them
var vents: Array[Vent] = []
var finished := false             # all of it built
var _gold: MultiMeshInstance3D
var _spots: Array = []            # the gold left: [where, which instance]
var _power: Array = []            # [where, its node]
var _props: Array = []            # what isn't a block: [node, how far along, ... the track comes together there, whether it's up]
var _roof: StandardMaterial3D     # the tunnel's
var _city := TrackCity.new()
var _walls: MultiMeshInstance3D   # its wall blocks ...
var _wall_at := {}                # ... and which of them stands on which tile
var _shaping := -1                # the threads working out the shapes of the tricks and the city
var _fixed_faces: PackedVector3Array # the floor to slide on, but for the vents


func _init(from_plan: TrackPlan) -> void:
	super(0, 0)
	plan = from_plan


func _ready() -> void:
	_lay_tiles()
	_shaping = WorkerThreadPool.add_group_task(func(i: int) -> void:
		if i < plan.rides.size():
			plan.rides[i].shape()
		else:
			var south: float = plan.gate.z if plan.is_between() else (SOUTH if plan.s0 == 0.0 else plan.line[0][0].z)
			_city.lay_out(plan.everywhere(), south, int(plan.s1)), plan.rides.size() + 1)
	var parts: Array[Callable] = [_build_blocks, _build_collision, _build_vents, _build_lights, _build_tunnel, _build_gold, _add_swurms]
	for part in parts:
		await get_tree().process_frame
		await part.call()
	while not WorkerThreadPool.is_group_task_completed(_shaping):
		await get_tree().process_frame
	_wait_for_shapes()
	add_child(_city)
	for ride in plan.rides:
		await get_tree().process_frame
		add_child(ride)
	finished = true


func _wait_for_shapes() -> void:
	if _shaping >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_shaping)
		_shaping = -1


## It can go before it's finished (a new track's started, say): then its tricks and city aren't in the scene to go with it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_for_shapes()
		for node: Node in plan.rides + [_city]:
			if is_instance_valid(node) and node.get_parent() == null:
				node.free()


func _lay_tiles() -> void:
	var low := Vector2i(1 << 20, 1 << 20)
	var high := -low
	for lot: Dictionary in [plan.floors, plan.walls]:
		for t: Vector2i in lot:
			low = low.min(t)
			high = high.max(t)
	origin = low
	width = high.x - low.x + 1
	length = high.y - low.y + 1
	centre = -low.x
	near_edge = -low.y - 0.5
	for col in width:
		tiles.append([])
		tiles[col].resize(length)
		tiles[col].fill(VOID)
	for t: Vector2i in plan.floors:
		tiles[t.x - low.x][t.y - low.y] = FLOOR
	for t: Vector2i in plan.walls:
		tiles[t.x - low.x][t.y - low.y] = WALL
	floor_y = plan.den_y # (only the swurms go by it)


func _floor_corners(col: int, row: int) -> PackedFloat32Array:
	var t := origin + Vector2i(col, row)
	if plan.floors.has(t):
		return plan.floors[t]
	if plan.walls.has(t):
		return plan.walls[t]
	return PackedFloat32Array([0, 0, 0, 0])


## How far along the whole track `p` is, or -1 off it.
func along(p: Vector3) -> float:
	var t := tile_under(p) + origin
	if not plan.far.has(t):
		return -1.0
	var way: Vector2i = plan.ways.get(t, Vector2i.ZERO)
	return plan.far[t] + (p.x - t.x) * way.x - (p.z + t.y) * way.y


## The booster under `p`: [which way it pushes, how fast it gets him], or nothing.
func booster(p: Vector3) -> Array:
	var t := tile_under(p) + origin
	return [TrackPlan._flat(plan.ways[t]), plan.boosts[t]] if plan.boosts.has(t) and plan.ways.has(t) else []


## The last safe place to be put back at, no further than `s` along: [where, how far along].
func rest_before(s: float) -> Array:
	var best: Array = plan.rests[0]
	for rest: Array in plan.rests:
		if rest[1] > s:
			break
		best = rest
	return [tile_centre(best[0] - origin), best[1]]


## The camera at `s` along.
func view_at(s: float) -> Array:
	var view: Array = plan.views[0][1]
	for v: Array in plan.views:
		if v[0] > s:
			break
		view = v[1]
	return view


func is_crawlable(t: Vector2i) -> bool:
	return tile_at(t.x, t.y) == FLOOR and plan.den.has_point(t + origin)


## What slugs and Slock of Steel can break: the blocks inside a mini maze or the tunnel, but not the walls round it.
func is_inner_wall(t: Vector2i) -> bool:
	if tile_at(t.x, t.y) != WALL:
		return false
	for maze in plan.mazes:
		if maze.area.grow(-1).has_point(t + origin):
			return true
	return plan.burrow != null and plan.burrow.area.grow(-1).has_point(t + origin)


# ------------------------------------------------------------------ what you see

## The glowing pipes' colour: amber to start with, and round the rainbow as the track goes on.
static func pipe_color(s: float) -> Color:
	return Color.from_hsv(fposmod(0.076 + s / 2400.0, 1.0), 0.72, 1.0)


func _build_blocks() -> void:
	var lots := {"wall": [], "floor": [], "ramp": []}
	for lot: Dictionary in [plan.walls, plan.floors]:
		for t: Vector2i in lot:
			if plan.holes.has(t):
				continue
			var f: PackedFloat32Array = lot[t]
			var kind := "wall" if lot == plan.walls else "floor"
			if kind == "floor" and (plan.boosts.has(t) or not (is_equal_approx(f[0], f[1]) and is_equal_approx(f[1], f[2]))):
				kind = "ramp"
			if kind == "wall":
				_wall_at[t] = lots[kind].size()
			lots[kind].append(_block(t, f))
	for kind: String in lots:
		await get_tree().process_frame
		if not lots[kind].is_empty():
			var blocks := TrackLook.many(TrackLook.mesh(kind), lots[kind], plan.s0)
			add_child(blocks)
			if kind == "wall":
				_walls = blocks


## The block on tile `t` (as the plan counts them), as TrackLook.many wants it.
func _block(t: Vector2i, f: PackedFloat32Array) -> Array:
	var s: float = plan.far[t]
	return [_placement(t.x - origin.x, t.y - origin.y, f), s, pipe_color(s), plan.soon.get(t, s)]


## Walls have been broken: their blocks go, and there's floor there instead.
func _rebuild_strips_near(changed: Array) -> void:
	for tile_: Vector2i in changed:
		var t := tile_ + origin
		var block := _block(t, plan.walls[t])
		_walls.multimesh.set_instance_transform(_wall_at[t], Transform3D(Basis().scaled(Vector3.ZERO), block[0].origin))
		add_child(TrackLook.many(TrackLook.mesh("floor"), [block], plan.s0))


## The chevrons and the hoops.
func _build_lights() -> void:
	var model := Section.model("chevron", false)
	var chevron: Mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	model.free()
	var arrows := []
	for arrow: Array in plan.arrows:
		arrows.append([arrow[0], arrow[1], Color(1.0, 0.6, 0.2), arrow[-1]])
	var hoops := []
	for ride in plan.rides:
		for arrow: Array in ride.chevrons():
			arrows.append([arrow[0], ride.from + arrow[1], ride.color.lightened(0.45), ride.from + arrow[1]])
		for hoop: Array in ride.hoops():
			hoops.append([hoop[0] * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), ride.from + hoop[1], ride.color * 1.5, ride.from + hoop[1]])
	_add_glow(chevron, arrows)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.45
	ring.outer_radius = 1.65
	ring.rings = 40
	ring.ring_segments = 8
	_add_glow(ring, hoops)


func _add_glow(mesh: Mesh, them: Array) -> MultiMeshInstance3D:
	if them.is_empty():
		return null
	var mi := TrackLook.many(mesh, them, plan.s0, TrackLook.glow())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## The tunnel's roof: a vault over its walls, dark from outside and glass once Slock's in it, held up by glowing ribs.
func _build_tunnel() -> void:
	var b := plan.burrow
	if b == null:
		return
	var count := roundi(b.rows / 2.75)
	var deep := float(b.rows) / count
	var mesh := vault(deep)
	for k in count:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(b.first.x, b.y, -b.first.y + 0.5 - deep * k)
		_add_prop(mi, b.s + deep * (k + 0.5), b.s + deep * (k + 0.5))
	_roof = mesh.surface_get_material(0)


## One piece of a tunnel's roof, `deep` along it.
static func vault(deep: float) -> ArrayMesh:
	var skin := Trick.Quads.new()
	var rib := Trick.Quads.new()
	for i in VAULT_STEPS:
		var p := _vault(PI * i / VAULT_STEPS)
		var q := _vault(PI * (i + 1) / VAULT_STEPS)
		var out := (q - p).cross(Vector3.BACK).normalized() * (1.0 if (q - p).cross(Vector3.BACK).dot(p - Vector3.UP) > 0.0 else -1.0)
		var bump := out * 0.07
		var back := Vector3.FORWARD * deep
		var thick := Vector3.FORWARD * 0.1
		skin.add(p, q, q + back, p + back, out, Vector3.BACK, 0.0, 1.0, Vector2.ZERO)
		rib.add(p + bump, q + bump, q + bump + thick, p + bump + thick, out, Vector3.BACK, 0.0, 1.0, Vector2.ZERO)
		rib.add(p, q, q + bump, p + bump, Vector3.BACK, Vector3.RIGHT, 0.0, 1.0, Vector2.ZERO)
	var roof := StandardMaterial3D.new()
	roof.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	roof.albedo_color = Color(0.05, 0.065, 0.1)
	roof.metallic = 0.4
	roof.roughness = 0.22
	roof.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := ArrayMesh.new()
	skin.commit(mesh, roof)
	rib.commit(mesh, TrackLook.plain(Color(0.1, 1.5, 1.4)))
	return mesh


## A point on the vault's arch, `angle` round it from its right foot.
static func _vault(angle: float) -> Vector3:
	return Vector3(cos(angle) * 2.5, 1.0 + sin(angle) * VAULT, 0)


## Something that isn't a block, `s` along, to pop up when the track gets as far as `soon`.
func _add_prop(node: Node3D, s: float, soon: float) -> void:
	node.visible = false
	add_child(node)
	_props.append([node, s, soon, false])


func _build_gold() -> void:
	var them := []
	for i in plan.gold.size():
		_spots.append([plan.gold[i][0], i])
		them.append([Transform3D(Basis(), plan.gold[i][0]), plan.gold[i][1], GOLD_COLOR, plan.gold[i][-1] if plan.gold[i].size() > 2 else plan.gold[i][1]])
	var ball := SphereMesh.new()
	ball.radius = GOLD_RADIUS
	ball.height = GOLD_RADIUS * 2.0
	ball.radial_segments = 14
	ball.rings = 7
	_gold = _add_glow(ball, them)
	for spot: Array in plan.power:
		var orb := MeshInstance3D.new()
		orb.mesh = SphereMesh.new()
		orb.mesh.radius = POWER_RADIUS
		orb.mesh.height = POWER_RADIUS * 2.0
		orb.material_override = orb_look(ORB_LOOKS[Eaten.POWER][3])
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.position = spot[0]
		var lamp := OmniLight3D.new()
		lamp.light_color = ORB_LOOKS[Eaten.POWER][3]
		lamp.light_energy = 2.0
		lamp.omni_range = 4.0
		orb.add_child(lamp)
		_add_prop(orb, spot[1], spot[2])
		_power.append([spot[0], orb])


func _add_swurms() -> void:
	for home in plan.homes:
		var swurm := Swurm.new(self, home - origin)
		swurm.tiles_per_second = MazeGen.swurm_speed(mini(plan.level, 12))
		add_child(swurm)
		swurm.visible = false
		swurms.append(swurm)


# ------------------------------------------------------------------ collision

func _build_collision() -> void:
	_floor_body = StaticBody3D.new()
	_wall_body = StaticBody3D.new()
	_wall_body.physics_material_override = PhysicsMaterial.new()
	_wall_body.physics_material_override.friction = 0.0
	_floor_shape = CollisionShape3D.new()
	_floor_shape.shape = ConcavePolygonShape3D.new()
	_floor_shape.shape.backface_collision = true
	_floor_body.add_child(_floor_shape)
	var wall := func(c: int, r: int) -> bool: return tiles[c][r] == WALL
	for row in length:
		for run in _runs_along_row(row, wall):
			if run[1] > run[0]:
				_wall_slab(run[0], run[1], row, row)
	for col in width:
		for run in _runs_along_col(col, wall):
			if run[1] > run[0] or not _wall_slabs.has(Vector2i(col, run[0])):
				_wall_slab(col, col, run[0], run[1])
	add_child(_floor_body)
	add_child(_wall_body)


## One box as tall as the whole stretch, so along a ramp there's nothing to snag on where its slope changes.
func _slab(body: StaticBody3D, col0: int, col1: int, row0: int, row1: int) -> CollisionShape3D:
	var low := INF
	var high := -INF
	for col in range(col0, col1 + 1):
		for row in range(row0, row1 + 1):
			for y in _floor_corners(col, row):
				low = minf(low, y)
				high = maxf(high, y + 1.0 + GUARD)
	var a := tile_centre(Vector2i(col0, row0))
	var b := tile_centre(Vector2i(col1, row1))
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(col1 - col0 + 1, high - low, row1 - row0 + 1)
	cs.position = Vector3((a.x + b.x) * 0.5, (low + high) * 0.5, (a.z + b.z) * 0.5)
	body.add_child(cs)
	return cs


# ------------------------------------------------------------------ vents

func _build_vents() -> void:
	for t: Vector2i in plan.holes:
		var hole: TrackPlan.Hole = plan.holes[t]
		var vent := Vent.new(t - origin, hole.late, hole.broken, minf(1.0 + 0.07 * (plan.level - 1), 2.0))
		vent.position = tile_centre(vent.tile)
		_add_prop(vent, plan.far[t], plan.soon[t])
		vents.append(vent)
	_floor_faces = PackedVector3Array()
	for col in width:
		for row in length:
			if tiles[col][row] != VOID and not plan.holes.has(origin + Vector2i(col, row)):
				_add_floor_faces(col, row)
	_fixed_faces = _floor_faces
	_refloor()


## The floor as it is now: over a vent that's shut, it's all one with the rest, so there's no edge to bump over.
func _refloor() -> void:
	_floor_faces = _fixed_faces.duplicate()
	for vent in vents:
		tiles[vent.tile.x][vent.tile.y] = VOID if vent.open else FLOOR
		if not vent.open:
			_add_floor_faces(vent.tile.x, vent.tile.y)
	_floor_shape.shape.set_faces(_floor_faces)


# ------------------------------------------------------------------ as it goes

## Every physics frame: open and shut the vents.
func work_vents(now: float, delta: float) -> void:
	var changed := false
	for vent in vents:
		changed = vent.tick(now, delta) or changed
	if changed:
		_refloor()


## Every frame: what isn't a block pops up when the track gets to it, and drops away once it's eaten (until the giant
## swurm's sent back). The tunnel's roof clears while Slock's in it.
func keep_up(built: float, eaten: float, slock: Vector3, delta: float) -> void:
	for prop: Array in _props:
		var up: bool = prop[2] < built - 13.0 and prop[1] > eaten
		var node = prop[0] # (a power pellet may have been eaten)
		if up == prop[3] or not is_instance_valid(node):
			continue
		prop[3] = up
		var tween: Tween = node.create_tween()
		if up:
			node.visible = true
			node.scale = Vector3.ONE * 0.01
			tween.tween_property(node, "scale", Vector3.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			tween.tween_property(node, "scale", Vector3.ONE * 0.01, POP)
			tween.tween_callback(node.hide)
	if _roof != null:
		var inside := plan.burrow.area.grow(1).has_point(tile_under(slock) + origin)
		_roof.albedo_color.a = lerpf(_roof.albedo_color.a, GLASS if inside else 1.0, 1.0 - exp(-9.0 * delta))


## Take whatever gold is in Slock's reach at `p`. Returns how much.
func take_gold(p: Vector3) -> int:
	var n := 0
	for i in range(_spots.size() - 1, -1, -1):
		if _spots[i][0].distance_squared_to(p) < GOLD_REACH * GOLD_REACH:
			_gold.multimesh.set_instance_transform(_spots[i][1], Transform3D(Basis().scaled(Vector3.ZERO), _spots[i][0]))
			_spots.remove_at(i)
			n += 1
	return n


## Take a power pellet, if there's one at `p`.
func take_power(p: Vector3) -> bool:
	for i in _power.size():
		if _power[i][0].distance_to(p) < GOLD_REACH:
			_power[i][1].queue_free()
			_power.remove_at(i)
			return true
	return false
