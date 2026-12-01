class_name WeaponDef
extends Resource
## One weapon type. Edit the .tres files in weapons/ to tune a gun.
## Speeds are px/s, durations are ticks (60/s).

## Short name shown on the HUD.
@export var display_name: String = "GUN"
## Tint for the gun itself (held, pickup, thrown, HUD). Bullets use their owner's color.
@export var color: Color = Color.WHITE
## Drawn length of the gun barrel in pixels.
@export var gun_length: float = 6.0

@export_group("Firing")
## Holding shoot keeps firing at the cooldown rate.
@export var auto_fire: bool = false
## Minimum ticks between shots.
@export var cooldown_ticks: int = 12
## If > 0, EVERY shot must be charged: hold shoot this many ticks, then release to fire.
## Releasing early cancels the shot.
@export var charge_ticks: int = 0
## Charged weapons only: fire automatically the moment the charge is full (instead of
## on release).
@export var fire_on_full_charge: bool = false
## Velocity (px/s) added to the shooter opposite to the shot.
@export var recoil: float = 200.0
## Random spread (seeded RNG) in degrees either side of the aim.
@export var spread_degrees: float = 0.0

@export_group("Ammo")
## Rounds per clip.
@export var clip_size: int = 6
## Total clips the gun comes with (including the loaded one). When all are spent the gun
## is empty; it can still be thrown.
@export var clips: int = 3
## Ticks to reload the next clip (starts automatically when the clip runs dry).
@export var reload_ticks: int = 40

## Bullet class: decides how a shot is reflected.
## PHYSICAL: bounces off a shield like an object (mirrored around the shield's face), can
##   also be punched back, and inherits velocity from the shooter and every deflector.
## ENERGY: a shield sends it straight back toward whoever fired it.
## BEAM: instant ray; a shield throws it back out as a sweep perpendicular to its face.
enum ShotClass { PHYSICAL, ENERGY, BEAM }

@export_group("Projectile")
@export var shot_class: ShotClass = ShotClass.ENERGY
## Fraction of the shooter's velocity added to the shot (physical shots: 1).
@export var inherit_velocity: float = 0.0
## Instant beam: hits everything along its whole path the moment it is fired (no travel
## time, no projectile). Stops at walls and at an active roll shield, which reflects it.
@export var hitscan: bool = false
## Maximum length of a hitscan beam.
@export var beam_range: float = 900.0
## Glowing shots carry a light and a halo. Non-glowing shots are plain, lit by the scene.
@export var glow: bool = true
@export var shot_speed: float = 260.0
@export var shot_damage: int = 20
@export var shot_radius: float = 3.0
## Downward acceleration on the shot (px/s^2). 0 = flies straight.
@export var shot_gravity: float = 0.0
## Can be grabbed out of the air. (Every shot can be reflected by a roll shield.)
@export var catchable: bool = true
## Passes through players (hitting each once) instead of stopping at the first.
@export var piercing: bool = false
## If > 0 the shot is drawn as a beam this long instead of a round bullet.
@export var beam_length: float = 0.0
## Knockback multiplier on hit.
@export var knockback_mult: float = 1.0
## The shot expires after this many ticks.
@export var lifetime_ticks: int = 300
