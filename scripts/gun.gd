class_name Gun
extends Node3D
## Slock's slugs (slug.gd): aiming one, firing it, and seeing it home. While you aim, the game is frozen: tilting picks one
## of the four ways along the grid, and a see-through red block marks what the slug would hit. Whoever has it (main.gd,
## lesson.gd) keeps count of the slugs, and calls `look` every frame while aiming and `fly` every physics step.

signal hit(what: Slug.Hit, swurm: Swurm) # a slug landed: in a swurm (which one), a wall, or nothing

const GREY := Color(0.45, 0.48, 0.55)

var aiming := false
var on_target := false            # aiming at something it would hit
var _way := Vector2i(0, 1)        # the way picked (on the grid: +y is up the course)
var _flying: Array[Slug] = []
var _mark := MeshInstance3D.new() # over what the slug would hit
var _slock: Slock
var _rig: TiltRig
var _rush: Rush
var _shout: Shout


func _init(slock: Slock, rig: TiltRig, rush: Rush, shout: Shout) -> void:
	_slock = slock
	_rig = rig
	_rush = rush
	_shout = shout
	_mark.mesh = BoxMesh.new()
	_mark.mesh.material = Section._glass(Color(1.0, 0.08, 0.08, 0.45), Color(0.7, 0.0, 0.0), 0.2)
	_mark.sorting_offset = 0.2 # over a swurm in the same place, which is see-through too
	_mark.visible = false
	add_child(_mark)


func aim(here: Section) -> void:
	_set_aiming(true)
	look(here)


## Back out: the slug stays in the store.
func stop() -> void:
	_set_aiming(false)


## Stop aiming, and forget any slugs in the air (a new run).
func clear() -> void:
	for slug in _flying:
		slug.queue_free()
	_flying.clear()
	stop()


func in_the_air() -> bool:
	return not _flying.is_empty()


func _set_aiming(on: bool) -> void:
	aiming = on
	get_tree().paused = on
	_rig.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_PAUSABLE # tilt still works
	_mark.visible = false
	on_target = false


## Point it the way the board's tilted, and mark what it would hit.
func look(here: Section) -> void:
	if _rig.tilt.length() >= 0.25:
		_way = _rig.grid_step()
	var target := _target(here)
	on_target = not target.is_empty()
	_mark.visible = on_target
	if on_target:
		_mark.position = target[0]
		_mark.mesh.size = Vector3.ONE * target[1] * 1.08


## The first swurm or inner wall within the slug's range along the aim, walking the grid out from Slock's tile:
## [centre, size], or empty. Outer walls and a locked gate stop the search (they can't be shot).
func _target(here: Section) -> Array:
	var from := here.tile_under(_slock.global_position)
	for i in range(1, Slug.RANGE + 1):
		var t := from + _way * i
		for swurm in here.swurms:
			if swurm.visible and here.tile_under(swurm.head_position()) == t:
				return [swurm.head_position(), here.tile]
		if here.tile_at(t.x, t.y) == Section.WALL:
			if here.is_inner_wall(t):
				return [here.tile_centre(t) + Vector3.UP * here.tile * 0.5, here.tile]
			return []
		if t == here.exit_tile() and not here.gate_open():
			return []
	return []


func fire(here: Section) -> void:
	stop()
	var dir := Vector3(_way.x, 0, -_way.y)
	var slug := Slug.fire(_slock.global_position, dir, here)
	slug.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(slug)
	_flying.append(slug)
	_rush.fired(_slock.global_position, dir)


func fly(delta: float) -> void:
	for slug: Slug in _flying.duplicate():
		var what := slug.step(delta)
		match what:
			Slug.Hit.FLYING:
				_rush.slug_flies(slug.position, slug.dir)
				continue
			Slug.Hit.WALL:
				_rush.wall_smashed(slug.position)
				_shout.say("BREACHED!", Main.SLUG_GOLD, "", 0.9)
			Slug.Hit.MISS:
				_shout.say("MISS", GREY, "", 0.6)
		_flying.erase(slug)
		slug.queue_free()
		hit.emit(what, slug.swurm_hit)
