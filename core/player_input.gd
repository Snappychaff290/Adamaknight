class_name PlayerInput
extends RefCounted
## One tick of input for one player. Players read ONLY this, never the Input singleton.
## Plain data on purpose: it can come from local devices, AI, a replay, or the network,
## and is trivially serializable (move, aim, held_mask, pressed_mask) for rollback.

const JUMP: int = 1
const SHOOT: int = 2
const ROLL: int = 4
const GRAB: int = 8
## Cycle to the next weapon in the inventory.
const SWITCH: int = 16
## Throw the current weapon.
const THROW: int = 32

## Movement axes, each in [-1, 1] (+y is down).
var move: Vector2 = Vector2.ZERO
## Normalized aim direction.
var aim: Vector2 = Vector2.RIGHT
## Raw gamepad left stick (zero when not using a pad). Lets the sim tell stick movement
## apart from keyboard movement, e.g. for the post-jump "left stick aims" window.
var pad_move: Vector2 = Vector2.ZERO
## True when `aim` came from a stick (gamepad) rather than the mouse: stronger aim assist.
var aim_is_stick: bool = false

var jump_held: bool = false
var jump_pressed: bool = false
var shoot_held: bool = false
var shoot_pressed: bool = false
var roll_held: bool = false
var roll_pressed: bool = false
var grab_held: bool = false
var grab_pressed: bool = false
var switch_held: bool = false
var switch_pressed: bool = false
var throw_held: bool = false
var throw_pressed: bool = false


func set_buttons(held: int, pressed: int) -> void:
	jump_held = (held & JUMP) != 0
	shoot_held = (held & SHOOT) != 0
	roll_held = (held & ROLL) != 0
	grab_held = (held & GRAB) != 0
	switch_held = (held & SWITCH) != 0
	throw_held = (held & THROW) != 0
	jump_pressed = (pressed & JUMP) != 0
	shoot_pressed = (pressed & SHOOT) != 0
	roll_pressed = (pressed & ROLL) != 0
	grab_pressed = (pressed & GRAB) != 0
	switch_pressed = (pressed & SWITCH) != 0
	throw_pressed = (pressed & THROW) != 0


func held_mask() -> int:
	return _mask(jump_held, shoot_held, roll_held, grab_held, switch_held, throw_held)


func pressed_mask() -> int:
	return _mask(jump_pressed, shoot_pressed, roll_pressed, grab_pressed, switch_pressed, throw_pressed)


func copy() -> PlayerInput:
	var c := PlayerInput.new()
	c.move = move
	c.aim = aim
	c.pad_move = pad_move
	c.aim_is_stick = aim_is_stick
	c.set_buttons(held_mask(), pressed_mask())
	return c


## OR the "just pressed" flags of `other` into this input (used to keep presses made
## during hitstop / slow motion so they are not lost).
func merge_presses_from(other: PlayerInput) -> void:
	set_buttons(held_mask(), pressed_mask() | other.pressed_mask())


func clear_presses() -> void:
	set_buttons(held_mask(), 0)


func equals(other: PlayerInput) -> bool:
	return move == other.move and aim == other.aim and pad_move == other.pad_move \
		and aim_is_stick == other.aim_is_stick \
		and held_mask() == other.held_mask() and pressed_mask() == other.pressed_mask()


static func _mask(j: bool, s: bool, r: bool, g: bool, w: bool, t: bool) -> int:
	return (JUMP if j else 0) | (SHOOT if s else 0) | (ROLL if r else 0) \
		| (GRAB if g else 0) | (SWITCH if w else 0) | (THROW if t else 0)
