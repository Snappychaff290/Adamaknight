class_name Projectile
extends Node2D
## A lightweight projectile: plain state + drawing. No physics body; all movement and
## overlap checks are done by ProjectileManager. Also used for thrown weapons and for
## grenades (Kind.GRENADE: weapon_id is the Throwables id).

enum State { FLYING, HELD, DEFLECTED }
enum Kind { BULLET, THROWN_WEAPON, GRENADE }

## Slow-mo circle radius at maximum slowdown, as a multiple of the bullet radius.
const SLOWMO_CIRCLE_MAX_MULT: float = 5.0

# --- Simulation state ---
var id: int = 0
var owner_id: int = -1
## Who fired it originally (ownership changes on reflects; this doesn't).
var original_owner_id: int = -1
var kind: Kind = Kind.BULLET
## Weapon that fired it (or, for a thrown weapon, the weapon itself). -1 = none.
var weapon_id: int = -1
## WeaponDef.ShotClass: how this shot is reflected (ENERGY when spawned without a weapon).
var shot_class: WeaponDef.ShotClass = WeaponDef.ShotClass.ENERGY
## Normal firing speed of this shot (physical damage scales with speed / base_speed).
var base_speed: float = 0.0
var velocity: Vector2 = Vector2.ZERO
var damage: int = 0
var radius: float = 3.0
## Downward acceleration (px/s^2).
var gravity: float = 0.0
var catchable: bool = true
var piercing: bool = false
var knockback_mult: float = 1.0
var lifetime_ticks: int = 300
## Players already hit by this piercing shot (each is hit once).
var hit_ids: Array[int] = []
var state: State = State.FLYING
var holder_id: int = -1
## Speed the projectile had when caught (throw speed is derived from it).
var caught_speed: float = 0.0
var age_ticks: int = 0
## Thrown weapons: surfaces bounced off so far.
var bounces: int = 0
## Grenades: ticks until it explodes (keeps counting while caught and held).
var fuse_left: int = 0
## Grenades: lying still on a floor (no physics until something moves it).
var resting: bool = false
## Grenades: ticks before it can bounce off a player again (no sticking inside a body).
var bump_cooldown: int = 0
## Where an ownerless shot came from (a turret): a roll shield sends it back there.
## Vector2.INF = not set.
var source_pos: Vector2 = Vector2.INF
## Reflect chain length: each shield reflect adds speed and damage.
var deflect_count: int = 0
## Set once the reflect chain is long enough for the payoff (new look, big hit).
var chain_hot: bool = false
var alive: bool = true
## How strongly this projectile triggers slow motion (1 = bullet, 0.5 = thrown weapon).
var slowmo_factor: float = 1.0

## Glowing shots carry a light + halo; non-glowing ones (pellets) are plain.
var glow: bool = true

## Every simulation field, for rollback snapshots.
const SAVED_FIELDS: Array[StringName] = [
	&"id", &"owner_id", &"original_owner_id", &"kind", &"weapon_id", &"shot_class", &"base_speed",
	&"velocity", &"damage", &"radius", &"gravity", &"catchable", &"piercing", &"knockback_mult",
	&"lifetime_ticks", &"hit_ids", &"state", &"holder_id", &"caught_speed", &"age_ticks",
	&"bounces", &"fuse_left", &"resting", &"source_pos", &"bump_cooldown", &"deflect_count",
	&"chain_hot", &"alive", &"slowmo_factor", &"glow", &"beam_length", &"position",
]


func save_state() -> Array:
	var out: Array = []
	for field: StringName in SAVED_FIELDS:
		var value: Variant = get(field)
		out.append(value.duplicate() if value is Array else value)
	return out


func load_state(data: Array) -> void:
	for i: int in SAVED_FIELDS.size():
		var value: Variant = data[i]
		set(SAVED_FIELDS[i], value.duplicate() if value is Array else value)
	if _visual != null:
		refresh_visual()


# --- Visual only ---
## If > 0 the shot is drawn as a beam this long.
var beam_length: float = 0.0
## Position at the previous sim tick (render interpolation only).
var render_prev: Vector2 = Vector2.ZERO
var _visual: Node2D
## 0..1: how slowed time is. Drives the radius circle.
var _slowmo_amount: float = 0.0
## 0..1: how much this projectile itself is causing slow motion (set by SlowMotion).
var slowmo_cause: float = 0.0
var _light: PointLight2D


func _ready() -> void:
	_visual = Node2D.new()
	_visual.draw.connect(_draw_visual)
	add_child(_visual)
	if glow:
		_visual.material = FxResources.unshaded_material()
		_light = PointLight2D.new()
		_light.texture = FxResources.light_texture()
		_light.texture_scale = 0.9 if beam_length > 0.0 else 0.6
		_light.energy = 1.1
		_visual.add_child(_light)
	refresh_visual()


func refresh_visual() -> void:
	if _light != null:
		_light.color = Palette.player_color(owner_id)
	if _visual != null:
		_visual.queue_redraw()


func apply_render_interpolation(alpha: float) -> void:
	if _visual != null:
		_visual.position = (render_prev - position) * (1.0 - alpha)
		if kind != Kind.BULLET or gravity != 0.0 or chain_hot:
			_visual.queue_redraw()  # spinning gun / curving trail


## Visual only. The circle grows from 1x to SLOWMO_CIRCLE_MAX_MULT x the bullet radius as time slows.
func set_slowmo_amount(amount: float) -> void:
	if absf(amount - _slowmo_amount) > 0.001 and _visual != null:
		_visual.queue_redraw()
	_slowmo_amount = amount


func _draw_visual() -> void:
	var c: Color = Palette.player_color(owner_id)
	if _slowmo_amount > 0.001:
		var r: float = radius * lerpf(1.0, SLOWMO_CIRCLE_MAX_MULT, _slowmo_amount)
		_visual.draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(c, 0.5), 1.0)

	if kind == Kind.GRENADE:
		# Tumbles while flying; its lamp blinks faster and faster as the fuse runs down.
		var period: int = 30 if fuse_left > 180 else (14 if fuse_left > 60 else 6)
		var angle: float = 0.0 if resting or state == State.HELD else age_ticks * 0.35
		_visual.draw_arc(Vector2.ZERO, radius + 3.0, 0.0, TAU, 12, Color(c, 0.55), 1.0)  # whose it is
		Throwables.draw(_visual, weapon_id, Vector2.ZERO, angle, fuse_left % period < period / 2.0)
		return

	if kind == Kind.THROWN_WEAPON:
		# The gun itself, tumbling through the air.
		var spin := Vector2.RIGHT.rotated(age_ticks * 0.45)
		var def: WeaponDef = Weapons.get_def(weapon_id)
		var half: float = (Weapons.visual_length(weapon_id) if def != null else 6.0) * 0.5 + 1.0
		_visual.draw_circle(Vector2.ZERO, radius + 2.0, Color(c, 0.3))
		Weapons.draw_gun(_visual, weapon_id, -spin * half, spin)
		return

	var speed: float = velocity.length()
	var deflected: bool = state == State.DEFLECTED
	if not glow:
		# Plain pellet: a solid dot, no halo, no light, no trail. Lit only by the scene.
		_visual.draw_circle(Vector2.ZERO, radius, c.lerp(Color.WHITE, 0.6))
		_visual.draw_circle(Vector2.ZERO, maxf(radius - 1.0, 0.5), c.lerp(Color.WHITE, 0.25))
	elif beam_length > 0.0 and state != State.HELD and speed > 1.0:
		# Beam: a long bright bar.
		var tail: Vector2 = -velocity / speed * beam_length
		_visual.draw_line(Vector2.ZERO, tail, Color(c, 0.5), radius * 2.0 + 3.0)
		_visual.draw_line(Vector2.ZERO, tail, c, radius * 2.0)
		_visual.draw_line(Vector2.ZERO, tail, Color(1, 1, 0.95), maxf(radius, 1.0))
	else:
		# Short trail behind the bullet; brighter and longer once reflected.
		if state != State.HELD and speed > 1.0:
			var back: Vector2 = -velocity / speed
			var trail: float = clampf(speed * 0.035, 5.0, 16.0) * (1.6 if deflected else 1.0)
			_visual.draw_line(Vector2.ZERO, back * trail, Color(c, 0.75 if deflected else 0.45), maxf(radius, 1.0))
			_visual.draw_line(Vector2.ZERO, back * trail * 0.6, Color(1, 1, 1, 0.9 if deflected else 0.55), 1.0)
		_visual.draw_circle(Vector2.ZERO, radius + 1.0, Color(c, 0.4))
		_visual.draw_circle(Vector2.ZERO, radius, c)
		_visual.draw_circle(Vector2.ZERO, maxf(radius - 1.5, 1.0), Color(1, 1, 0.95))
	if deflected:
		_visual.draw_arc(Vector2.ZERO, radius + 2.5, 0.0, TAU, 12, Color(1, 1, 1, 0.8), 1.0)
	if chain_hot:
		# Reflect-chain payoff look: a flickering gold double ring.
		var gold := Color(1.0, 0.85, 0.3)
		var pulse: float = 1.0 if age_ticks % 6 < 3 else 0.6
		_visual.draw_arc(Vector2.ZERO, radius + 4.0, 0.0, TAU, 16, Color(gold, pulse), 2.0)
		_visual.draw_arc(Vector2.ZERO, radius + 7.0, 0.0, TAU, 16, Color(gold, 0.4 * pulse), 1.0)
	# Reflect chain counter.
	if deflect_count >= 1:
		_visual.draw_string(ThemeDB.fallback_font, Vector2(radius + 3.0, -radius - 2.0), "x%d" % (deflect_count + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color(1, 1, 1, 0.95))
