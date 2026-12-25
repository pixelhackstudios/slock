class_name Slock
extends RigidBody3D
## The sliding block: physics, lined up with the tiles. The board's tilted gravity pushes it, floor friction is the
## only drag (walls have none), and walls stop it. In a corridor its centre stays on the corridor's centre line, and
## pushed towards an opening it lines up with it so it fits (tile alignment, in _integrate_forces). A ramp booster can
## push it uphill and launch it in a hop. It's always one block across, shrinking smoothly when it passes into a
## section with smaller blocks. Its look and wobble are in jelly.gd.

signal ramp_cue(cue: RampCue)     # something on a ramp worth hearing (see sounds.gd)

enum RampCue { DOWN, UP, JUMP, LAND, RESET } # sliding down, boosted up, off the top, back on the floor, put elsewhere

const HEIGHT_RATIO := 1.1         # a hair taller than the walls (which are one block tall)
const SHRINK := 0.1               # hull undersize vs a tile: stops wedging, stays grid-true
const SHRINK_SPEED := 3.0         # block sizes per second, shrinking through a gate
const MAX_SPEED := 60.0           # safety limit only, well above what gravity reaches

const FRICTION := 0.058           # floor friction coefficient (0 = ice)
const BRAKE_FRICTION := 0.8       # added at full brake: beats full tilt (tan 25° = 0.47), so it holds Slock still
const HOLE_SNAP := 14.0           # how fast it lines up with a hole it's dropping into
const ALIGN_REACH := 0.1          # tiles: this close to the centre, lining up for an opening snaps it there ...
const ALIGN_SLOW := 2.0           # ... and below this speed (tiles/s) that way, it's drawn there ...
const ALIGN_PULL := 14.0          # ... this fast (per second)

const LAUNCH_DURATION := 0.55     # seconds in the air on a ramp launch
const GUIDE_BRAKE := 20.0         # blocks/s^2: how hard a ramp guide settles it toward its stop point

var size := 1.0                   # one grid block across
var height := HEIGHT_RATIO
var grid := 1.0                   # block size of the grid it lines up with
var grid_z := 0.0                 # the z of one of that grid's tile-centre rows
var grounded := false
var on_flat := false              # on a flat floor (not a ramp)
var boost := Vector3.ZERO         # set by the ramp booster each physics frame: extra acceleration uphill
var boost_limit := 0.0            # ... until it's going this fast uphill
var brake := 0.0                  # 0..1: how hard the brake is on (the right trigger, set by the tilt rig)
var launching := false
var _boosting := false            # as of the last physics step
var _sliding := false             # likewise: being guided down a slope (not the flat at either end)
var _guiding := false
var _guide_dir := Vector3.ZERO
var _guide_stop := Vector3.ZERO
var _guide_since := 0
var _target_size := 1.0
var _hull: CollisionShape3D
var _jelly: Jelly
var _lamp: OmniLight3D
var _launch_from := Vector3.ZERO
var _launch_to := Vector3.ZERO
var _launch_t := 0.0
var _launch_peak := 0.0
var _saved_layers := Vector2i.ZERO


func _init() -> void:
	mass = 1.0
	lock_rotation = true
	continuous_cd = true
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0 # no hidden drag: floor friction is the only resistance
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0 # floor friction is applied in _integrate_forces
	physics_material_override.bounce = 0.0

	_hull = CollisionShape3D.new()
	add_child(_hull)
	_jelly = Jelly.new(Vector3.ONE)
	_jelly.body = self
	add_child(_jelly)
	if Christmas.on:
		_jelly.wear_hat()
	_lamp = OmniLight3D.new() # it lights the maze round it
	_lamp.light_color = Color(1.0, 0.12, 0.08)
	_lamp.position.y = 0.35
	add_child(_lamp)
	set_heat(0.0)
	set_size_immediate(1.0)


## Slock of Steel's look (see jelly.gd).
func set_steel(on: bool) -> void:
	_jelly.set_steel(on)


## How hot it runs, 0..1: the faster it goes, the more it glows (see rush.gd).
func set_heat(heat: float) -> void:
	_jelly.set_heat(heat)
	_lamp.light_energy = 3.0 + 3.0 * heat
	_lamp.omni_range = 4.0 + 2.0 * heat


## Snap to a block size (a new run).
func set_size_immediate(s: float) -> void:
	_target_size = s
	_apply_size(s)


## Shrink smoothly to a new block size (passing into a section with smaller blocks).
func shrink_to(s: float) -> void:
	_target_size = s


## Lock to a section's grid: its block size and the z of one of its tile-centre rows.
func set_grid(block: float, row_z: float) -> void:
	grid = block
	grid_z = row_z


func _apply_size(s: float) -> void:
	size = s
	height = s * HEIGHT_RATIO
	_hull.shape = _rounded_box(s * (1.0 - SHRINK), height, 0.08 * s)
	_jelly.scale = Vector3(s, height, s)


func _physics_process(delta: float) -> void:
	if not is_equal_approx(size, _target_size):
		_apply_size(move_toward(size, _target_size, SHRINK_SPEED * delta))


## Sliding down a side ramp along `dir`: braked so it comes to rest no further than `stop`, then it's the
## player's again.
func guide(dir: Vector3, stop: Vector3) -> void:
	if _guiding and _guide_stop == stop:
		return
	_guiding = true
	_guide_dir = dir.normalized()
	_guide_stop = stop
	_guide_since = Time.get_ticks_msec()


## Hop from here onto the floor tile centred at `landing`, high enough to clear `clear` (a wall). No collisions
## in the air; on landing it's stopped.
func launch(landing: Vector3, clear: float) -> void:
	if launching:
		return
	launching = true
	_guiding = false
	_launch_from = global_position
	_launch_to = landing + Vector3.UP * (height * 0.5 + 0.02)
	_launch_peak = (clear + 0.15 * grid) / 0.6 # clears it over the middle of the hop (4t(1-t) >= 0.6)
	_launch_t = 0.0
	_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	custom_integrator = true
	_boosting = false
	_sliding = false
	ramp_cue.emit(RampCue.JUMP)


## A box with chamfered corners, so wall corners deflect it instead of snagging like a sharp box would.
static func _rounded_box(w: float, h: float, bevel: float) -> ConvexPolygonShape3D:
	var hx := w * 0.5
	var hy := h * 0.5
	var points := PackedVector3Array()
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				points.append(Vector3(sx * hx, sy * (hy - bevel), sz * (hx - bevel)))
				points.append(Vector3(sx * (hx - bevel), sy * hy, sz * (hx - bevel)))
				points.append(Vector3(sx * (hx - bevel), sy * (hy - bevel), sz * hx))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


func reset_to(pos: Vector3) -> void:
	if launching:
		_end_launch()
	_boosting = false
	_sliding = false
	_guiding = false
	ramp_cue.emit(RampCue.RESET)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), pos))
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	global_position = pos
	reset_physics_interpolation()


## Bounce away from `from` hard enough to slide about `tiles` grid blocks, plus a small hop (a swurm hit).
func bounce_back(from: Vector3, tiles := 3.0) -> void:
	var away := global_position - from
	away.y = 0.0
	if away.length_squared() < 1e-6:
		away = Vector3(linear_velocity.x, 0, linear_velocity.z)
	if away.length_squared() < 1e-6:
		away = Vector3.BACK
	away = away.normalized()
	# v = sqrt(2 a d): friction is the only resistance, so this slides ~tiles blocks.
	var a := maxf(0.5, FRICTION * TiltRig.FALL_GRAVITY)
	var speed := clampf(sqrt(2.0 * a * tiles * size), 2.5, 12.0)
	linear_velocity = Vector3(away.x * speed, linear_velocity.y + 2.0, away.z * speed)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var p := state.transform.origin
	var v := state.linear_velocity
	var g := state.total_gravity
	var dt := state.step
	var space := state.get_space_state()
	if launching:
		_fly(state)
		return

	_apply_guide(state, p, v)
	p = state.transform.origin
	v = state.linear_velocity

	# Ramp booster (see main.gd): speeds it uphill, up to a limit.
	var boosting := boost != Vector3.ZERO
	if boosting and Vector3(v.x, 0, v.z).dot(boost.normalized()) < boost_limit:
		v += boost * dt
	boost = Vector3.ZERO
	if boosting and not _boosting:
		ramp_cue.emit(RampCue.UP)
	_boosting = boosting

	var below := _floor_below(space, p, height * 0.5 + 0.35 * size)
	grounded = not below.is_empty()
	if not grounded and _ray(space, p, Vector3.DOWN, height * 0.5 + 1.5 * size):
		# Only briefly airborne (a bump): floor is right below, so this isn't a hole. Keep its speed.
		state.linear_velocity = v
		return
	if not grounded:
		# Centre is over a hole (or past an edge): line up with that grid square and drop straight through it.
		var target := Vector3(_snap(p.x), p.y, _snap_z(p.z))
		var pull := (target - p) * HOLE_SNAP
		state.linear_velocity = Vector3(pull.x, v.y, pull.z)
		return

	var normal: Vector3 = below.normal
	on_flat = normal.y > 0.9999 and not boosting
	var sliding := _guiding and not on_flat
	if sliding and not _sliding:
		ramp_cue.emit(RampCue.DOWN)
	_sliding = sliding

	# Tile alignment: in a corridor (walls on both sides of the tile it's on), its centre is held on the tile's centre
	# line across the corridor. Pushed mostly towards an open side, it lines up with the tile across that way, so it
	# fits the opening: snapped when it's at the centre (or reaches it this step), drawn to it when it's barely moving
	# that way.
	if on_flat:
		var centre := Vector3(_snap(p.x), p.y, _snap_z(p.z))
		var push := Vector2(g.x, g.z)
		if push.length_squared() > 1e-6:
			var sideways := absf(push.x) > absf(push.y) # pushed mostly along x: line up in z
			var way := Vector3(signf(push.x), 0, 0) if sideways else Vector3(0, 0, signf(push.y))
			if not _ray(space, centre, way, grid * 0.7):
				var off := centre.z - p.z if sideways else centre.x - p.x
				var speed := v.z if sideways else v.x
				if absf(off) <= maxf(ALIGN_REACH * grid, absf(speed) * dt):
					if sideways:
						p.z = centre.z
						v.z = 0.0
					else:
						p.x = centre.x
						v.x = 0.0
				elif absf(speed) < ALIGN_SLOW * grid:
					if sideways:
						v.z = off * ALIGN_PULL
					else:
						v.x = off * ALIGN_PULL
		if _ray(space, centre, Vector3.RIGHT, grid * 0.7) and _ray(space, centre, Vector3.LEFT, grid * 0.7):
			p.x = centre.x
			v.x = 0.0
		if _ray(space, centre, Vector3.FORWARD, grid * 0.7) and _ray(space, centre, Vector3.BACK, grid * 0.7):
			p.z = centre.z
			v.z = 0.0
		state.transform.origin = p

	# Floor friction (plus the brake), against gravity's press on the floor; the tilted gravity itself is added by the
	# physics step.
	var mu := FRICTION + brake * BRAKE_FRICTION
	var grip := mu * absf(g.dot(normal)) * dt
	var flat := Vector3(v.x, 0, v.z).move_toward(Vector3.ZERO, grip)
	# Braked to a stop, the brake holds it there if it can beat the downhill pull: the next step adds that pull before
	# it moves Slock, so cancel it ahead (otherwise it creeps downhill a step at a time).
	var downhill := g - normal * g.dot(normal)
	if brake > 0.0 and flat == Vector3.ZERO and downhill.length() * dt <= grip:
		flat = Vector3(-downhill.x, 0, -downhill.z) * dt
	# Safety limit only (keeps fast falls from tunnelling); not part of the feel.
	if flat.length() > MAX_SPEED:
		flat = flat.normalized() * MAX_SPEED
	state.linear_velocity = Vector3(flat.x, v.y, flat.z)


## The side-ramp guide (see guide()): cap the speed along it so it can still stop by the stop point, and at the
## stop point halt it there. Ends there, or once it has stopped or turned off on its own.
func _apply_guide(state: PhysicsDirectBodyState3D, p: Vector3, v: Vector3) -> void:
	if not _guiding:
		return
	var d := (_guide_stop - p).dot(_guide_dir)
	var along := Vector3(v.x, 0, v.z).dot(_guide_dir)
	if d <= 0.0:
		if along > 0.0:
			state.linear_velocity = v - _guide_dir * along
		state.transform.origin = p + _guide_dir * d # click back onto the stop point
		_guiding = false
	elif along <= 0.01 and Time.get_ticks_msec() - _guide_since > 200:
		_guiding = false
	else:
		var most := sqrt(2.0 * GUIDE_BRAKE * grid * d)
		if along > most:
			state.linear_velocity = v - _guide_dir * (along - most)


## One step of a launch: a fixed arc from where it took off to the landing tile.
func _fly(state: PhysicsDirectBodyState3D) -> void:
	_launch_t = minf(1.0, _launch_t + state.step / LAUNCH_DURATION)
	var p := _launch_from.lerp(_launch_to, _launch_t) + Vector3.UP * (_launch_peak * 4.0 * _launch_t * (1.0 - _launch_t))
	state.linear_velocity = (p - state.transform.origin) / state.step # so the jelly sways with the hop
	state.transform.origin = p
	if _launch_t >= 1.0:
		state.linear_velocity = Vector3.ZERO
		_touch_down.call_deferred()


func _touch_down() -> void:
	if launching and _launch_t >= 1.0: # not put somewhere else meanwhile
		_end_launch()
		ramp_cue.emit(RampCue.LAND)


func _end_launch() -> void:
	launching = false
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y
	custom_integrator = false
	linear_velocity = Vector3.ZERO


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, dist: float) -> bool:
	return not _cast(space, from, dir, dist).is_empty()


## The floor within `dist` below `from` (its normal is the floor's slope), or empty over a hole.
func _floor_below(space: PhysicsDirectSpaceState3D, from: Vector3, dist: float) -> Dictionary:
	return _cast(space, from, Vector3.DOWN, dist)


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, dist: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist)
	q.exclude = [get_rid()]
	return space.intersect_ray(q)


func _snap(value: float) -> float:
	return roundf(value / grid) * grid


func _snap_z(z: float) -> float:
	return grid_z + roundf((z - grid_z) / grid) * grid
