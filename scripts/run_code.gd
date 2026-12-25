class_name RunCode
## A run's maze as a code short enough to read out: five letters and numbers for the run's seed, and a sixth that catches
## most slips in copying it. Whoever starts a run with the same code gets the same maze, floor after floor, and the same
## powerups in the same order (the swurms still go where they like). A change to maze_gen.gd changes what every code gives.

const SIGNS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ" # no I, L, O or U: too like others
const LENGTH := 6
const SEEDS := 1 << 25            # seeds are 1 up to this


## The code for a run with this seed.
static func of(seed: int) -> String:
	var code := ""
	for i in LENGTH - 1:
		code = SIGNS[(seed >> (5 * i)) & 31] + code
	return code + _check(code)


## The seed a code stands for, or 0 if it isn't one. It doesn't mind small letters, spaces or dashes, or an O for a 0.
static func seed_of(text: String) -> int:
	var code := tidy(text)
	if code.length() != LENGTH or _check(code.left(-1)) != code[-1]:
		return 0
	var seed := 0
	for c in code.left(-1):
		seed = seed * 32 + SIGNS.find(c)
	return seed


## What was typed, as it's written in a code: anything that couldn't be in one is left out.
static func tidy(text: String) -> String:
	var code := ""
	for c in text.to_upper().replace("O", "0").replace("I", "1").replace("L", "1"):
		if SIGNS.contains(c):
			code += c
	return code


static func _check(first: String) -> String:
	var sum := 7
	for i in first.length():
		sum += SIGNS.find(first[i]) * (2 * i + 3)
	return SIGNS[sum % 32]
