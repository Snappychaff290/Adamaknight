class_name PlayerInput
extends RefCounted
## One tick of input for one player. Players read ONLY this, never the Input singleton.
## Plain data on purpose: it can come from local devices, AI, a replay, or the network,
## and is trivially serializable (move, aim, held_mask, pressed_mask) for rollback.

const JUMP: int = 1
const SHOOT: int = 2
const ROLL: int = 4
const GRAB: int = 8
## Equip fists (punch).
const EQUIP_FISTS: int = 16
## Throw the current weapon.
const THROW: int = 32
## Equip the carried gun / the carried throwables (grenades).
const EQUIP_GUN: int = 64
const EQUIP_THROWABLE: int = 128
const EQUIP_MASK: int = EQUIP_FISTS | EQUIP_GUN | EQUIP_THROWABLE
## Interact: swap the gun in hand for one on the ground (doors in the hub).
const INTERACT: int = 256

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
var equip_fists_pressed: bool = false
var equip_gun_pressed: bool = false
var equip_throwable_pressed: bool = false
## Held state of the three equip buttons (only kept so masks round-trip).
var _equip_held: int = 0
var throw_held: bool = false
var throw_pressed: bool = false
var interact_held: bool = false
var interact_pressed: bool = false


func set_buttons(held: int, pressed: int) -> void:
	jump_held = (held & JUMP) != 0
	shoot_held = (held & SHOOT) != 0
	roll_held = (held & ROLL) != 0
	grab_held = (held & GRAB) != 0
	_equip_held = held & EQUIP_MASK
	throw_held = (held & THROW) != 0
	interact_held = (held & INTERACT) != 0
	jump_pressed = (pressed & JUMP) != 0
	shoot_pressed = (pressed & SHOOT) != 0
	roll_pressed = (pressed & ROLL) != 0
	grab_pressed = (pressed & GRAB) != 0
	equip_fists_pressed = (pressed & EQUIP_FISTS) != 0
	equip_gun_pressed = (pressed & EQUIP_GUN) != 0
	equip_throwable_pressed = (pressed & EQUIP_THROWABLE) != 0
	throw_pressed = (pressed & THROW) != 0
	interact_pressed = (pressed & INTERACT) != 0


func held_mask() -> int:
	return _mask(jump_held, shoot_held, roll_held, grab_held, throw_held) | _equip_held \
		| (INTERACT if interact_held else 0)


func pressed_mask() -> int:
	return _mask(jump_pressed, shoot_pressed, roll_pressed, grab_pressed, throw_pressed) \
		| (EQUIP_FISTS if equip_fists_pressed else 0) | (EQUIP_GUN if equip_gun_pressed else 0) \
		| (EQUIP_THROWABLE if equip_throwable_pressed else 0) | (INTERACT if interact_pressed else 0)


## Compact form for the network: [move.x, move.y, aim.x, aim.y, pad.x, pad.y, stick, held, pressed].
func to_array() -> Array:
	return [move.x, move.y, aim.x, aim.y, pad_move.x, pad_move.y, aim_is_stick, held_mask(), pressed_mask()]


static func from_array(a: Array) -> PlayerInput:
	var inp := PlayerInput.new()
	if a.size() < 9:
		return inp
	inp.move = Vector2(a[0], a[1])
	inp.aim = Vector2(a[2], a[3])
	inp.pad_move = Vector2(a[4], a[5])
	inp.aim_is_stick = a[6]
	inp.set_buttons(a[7], a[8])
	return inp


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


static func _mask(j: bool, s: bool, r: bool, g: bool, t: bool) -> int:
	return (JUMP if j else 0) | (SHOOT if s else 0) | (ROLL if r else 0) \
		| (GRAB if g else 0) | (THROW if t else 0)
