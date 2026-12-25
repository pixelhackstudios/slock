class_name TrackSlock
extends Slock
## Slock, for a game with chases in it (chase.gd): once he slides onto a trick (trick.gd), it carries him to the other end.
## Until there's a course for him to do that on he's just the same as ever.

signal boarded(trick: Trick)      # onto a trick ...
signal rode(trick: Trick)         # ... and out of the other end of it

const PICK_UP := 170.0            # how fast a trick gets him up to the speed it takes, blocks/s each second
const SETTLE := 1.2               # how far along it he's drawn in to the middle of it

var course: TrackCourse
var riding: Trick
var up := Vector3.UP              # which way the top of him points
var _far := 0.0                   # how far along it he is ...
var _pace := 0.0                  # ... how fast ...
var _energy := 0.0                # ... and what he has to get round with
var _was: Vector3                 # where he was a moment ago
var _off: Vector3                 # how far from the middle of it he came on (from a bounce, say)


func _physics_process(delta: float) -> void:
	super(delta)
	if riding != null:
		_turn(riding.pose(_far).basis)
	elif course != null and not launching:
		for trick in course.plan.rides:
			if trick.takes(global_position):
				_get_on(trick)
				break


func _turn(to: Basis) -> void:
	up = to.y
	_jelly.quaternion = to.get_rotation_quaternion()


func _get_on(trick: Trick) -> void:
	riding = trick
	_far = (global_position - trick.pose(0.0).origin).dot(trick.ahead)
	_pace = maxf(0.0, linear_velocity.dot(trick.ahead))
	_energy = trick.energy(_pace)
	_was = global_position
	_off = global_position - trick.pose(_far).origin
	_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	custom_integrator = true
	on_flat = false
	grounded = false
	ramp_cue.emit(RampCue.UP)
	boarded.emit(trick)


## How far along the whole track he is, while he's riding.
func ridden() -> float:
	return riding.from + _far


## Off whatever he's riding, solid and the right way up again.
func get_off() -> void:
	if riding == null:
		return
	riding = null
	_turn(Basis())
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y
	custom_integrator = false


func reset_to(pos: Vector3) -> void:
	get_off()
	super(pos)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if riding == null:
		super(state)
		return
	var due := riding.pace_at(_far, _energy)
	_pace = due if _pace > due else move_toward(_pace, due, PICK_UP * state.step)
	_far += _pace * state.step
	var p := riding.pose(_far).origin + _off * exp(-_far / SETTLE)
	state.linear_velocity = (p - _was) / state.step # so the jelly sways with it
	state.transform.origin = p
	_was = p
	if _far >= riding.length:
		_come_off.call_deferred()


func _come_off() -> void:
	if riding == null or _far < riding.length: # put somewhere else meanwhile
		return
	var trick := riding
	get_off()
	linear_velocity = trick.leaving * _pace
	trick.passed()
	ramp_cue.emit(RampCue.JUMP) # (the slide fades out)
	rode.emit(trick)
