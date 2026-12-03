class_name FxDirector
extends Node2D
## Turns GameWorld events into feedback: sparks, flashes, lights, pops, camera kicks,
## squash & stretch, debris and sounds. Visual/audio only: never writes simulation state.
## (Hitstop is simulation state and lives in GameWorld.hitstop_ticks.)

@export_group("Camera")
## Directional camera kicks in pixels (along the hit / against the shot).
@export var kick_fire: float = 1.5
@export var kick_throw: float = 2.0
@export var kick_hit: float = 4.0
@export var kick_block: float = 5.0
@export var kick_death: float = 7.0
@export var kick_land: float = 1.5
## Small random shake on top of the kick for the biggest moments.
@export var shake_block: float = 0.2
@export var shake_death: float = 0.4
## Brief zoom-in when a shield reflects a projectile. 0 = off.
@export var zoom_block: float = 0.0

@export_group("Flash")
## Seconds the victim stays fully white (about 2 frames)...
@export var flash_hold: float = 0.034
## ...then fades back over this long.
@export var flash_fade: float = 0.07
## Faint flash when the roll's shield window opens (teaches the timing).
@export var roll_window_flash: float = 0.45

@export_group("Squash & stretch")
@export var squash_land: Vector2 = Vector2(1.3, 0.7)
@export var stretch_jump: Vector2 = Vector2(0.75, 1.25)
@export var squash_hit: Vector2 = Vector2(1.35, 0.7)
@export var squash_catch: Vector2 = Vector2(1.15, 0.88)
## Landings slower than this get no squash/dust.
@export var land_min_speed: float = 90.0

var world: GameWorld
var camera: ShakeCamera
var debris: Debris
var body_parts: BodyParts
## Last hit direction per player (the death pop-apart flies that way).
var _last_hit_dir: Dictionary = {}
## Comic impact words.
## Hit words by damage tier (light < medium_hit_damage <= medium < big_hit_damage <= big).
const WORDS_LIGHT := ["BONK!", "TAP!", "PLINK!", "BIP!", "PING!"]
const WORDS_MEDIUM := ["POW!", "WHAM!", "SMACK!", "THWACK!"]
const WORDS_BIG := ["KAPOW!", "WALLOP!", "KER-SMASH!", "OOF!", "WHAMMO!"]
const WORDS_REFLECT := ["CLANG!", "TING!", "DENIED!"]
const WORDS_BOOM := ["KABOOM!", "KA-BLAM!", "BOOM!", "KRAKOOM!", "BADOOM!"]
const WORD_COLORS := [Color(1.0, 0.95, 0.75), Color(1.0, 0.88, 0.3), Color(1.0, 0.55, 0.3)]
## Comic hit words only show up sometimes: chance = word_base_chance +
## word_chance_per_damage x damage, capped at word_max_chance. Bigger hits also get
## bigger words. Explosions use explosion_word_chance.
@export var word_base_chance: float = 0.12
@export var word_chance_per_damage: float = 0.01
@export var word_max_chance: float = 0.7
@export var explosion_word_chance: float = 0.75
@export var medium_hit_damage: int = 15
## Damage at or above this is a big hit: biggest words, and dizzy stars.
@export var big_hit_damage: int = 25
var sfx: Sfx
var _flash_tweens: Dictionary = {}
var _rng := RandomNumberGenerator.new()  # visual-only randomness
var _wall_dust_timer: float = 0.0
var _charge_sfx_timer: float = 0.0

const DUST := Color(0.62, 0.58, 0.54)


func setup(game_world: GameWorld, shake_camera: ShakeCamera) -> void:
	world = game_world
	camera = shake_camera
	world.projectile_fired.connect(_on_fired)
	world.weapon_thrown.connect(_on_weapon_thrown)
	world.player_punched.connect(_on_player_punched)
	world.player_air_kicked.connect(_on_air_kicked)
	world.beam_fired.connect(_on_beam_fired)
	world.beam_swept.connect(_on_beam_swept)
	world.weapon_exploded.connect(_on_weapon_exploded)
	world.weapon_picked_up.connect(_on_weapon_picked_up)
	world.player_disarmed.connect(_on_player_disarmed)
	world.player_staggered.connect(_on_player_staggered)
	world.chain_hit.connect(_on_chain_hit)
	world.weapon_switched.connect(_on_weapon_switched)
	world.grenade_bounced.connect(_on_grenade_bounced)
	world.weapon_reload_started.connect(_on_weapon_reload_started)
	world.weapon_dry_fired.connect(_on_weapon_dry_fired)
	world.projectile_blocked.connect(_on_blocked)
	world.player_rolled.connect(_on_rolled)
	world.projectile_grabbed.connect(_on_grabbed)
	world.projectile_thrown.connect(_on_thrown)
	world.projectile_hit_wall.connect(_on_hit_wall)
	world.player_hit.connect(_on_player_hit)
	world.player_died.connect(_on_player_died)
	world.player_respawned.connect(_on_player_respawned)
	world.player_jumped.connect(_on_jumped)
	world.player_slid.connect(_on_slid)
	world.player_wall_jumped.connect(_on_wall_jumped)
	world.player_wall_bounced.connect(_on_wall_bounced)
	world.player_landed.connect(_on_landed)
	world.player_turned.connect(_on_turned)
	world.match_won.connect(_on_match_won)
	# Controller rumble (human gamepad players only; see Rumble).
	world.player_hit.connect(func(id: int, _pos: Vector2, _dir: Vector2, damage: int) -> void:
		var k: float = clampf(float(damage) / 40.0, 0.25, 1.0)
		Rumble.player(world, id, 0.5 * k, 0.8 * k, 0.12 + 0.12 * k))
	world.projectile_blocked.connect(func(_pos: Vector2, _dir: Vector2, id: int) -> void:
		Rumble.player(world, id, 0.6, 0.25, 0.08))
	world.projectile_grabbed.connect(func(_pos: Vector2, id: int) -> void:
		Rumble.player(world, id, 0.4, 0.0, 0.06))
	world.weapon_exploded.connect(func(pos: Vector2, _owner: int) -> void:
		Rumble.near(world, pos, 140.0, 0.7, 1.0, 0.3))
	world.player_killed.connect(func(victim: int, killer: int) -> void:
		Rumble.player(world, victim, 1.0, 1.0, 0.35)
		Rumble.player(world, killer, 0.3, 0.7, 0.2))
	world.projectile_fired.connect(func(_pos: Vector2, _dir: Vector2, id: int, weapon_id: int) -> void:
		var def: WeaponDef = Weapons.get_def(weapon_id)
		if def != null and def.recoil >= 200.0:
			Rumble.player(world, id, 0.2, 0.5, 0.08))  # heavy guns kick
	world.player_wall_bounced.connect(func(id: int, _pos: Vector2, _dir: int, _speed: float) -> void:
		Rumble.player(world, id, 0.5, 0.2, 0.08))


func _ready() -> void:
	debris = Debris.new()
	debris.world = world
	add_child(debris)
	body_parts = BodyParts.new()
	body_parts.world = world
	add_child(body_parts)
	var slide_sparks := SlideSparks.new()
	slide_sparks.world = world
	add_child(slide_sparks)
	sfx = Sfx.new()
	sfx.world = world
	add_child(sfx)


# ------------------------------------------------------------------ projectiles

func _on_fired(pos: Vector2, dir: Vector2, owner_id: int, weapon_id: int) -> void:
	var c: Color = Palette.player_color(owner_id)
	var big: bool = weapon_id != Weapons.PELLET
	_muzzle_flash(pos, dir, c)
	_light_flash(pos, c.lerp(Color.WHITE, 0.5), 3.0 if big else 1.6, 0.9 if big else 0.5, 0.06)
	Sparks.burst(self, pos, dir, c.lerp(Color.WHITE, 0.4), 5 if big else 2, 25.0, 110.0, 0.2)
	var p: Player = world.get_player(owner_id)
	if p != null:
		p.visual_gun_kick(4.0 if big else 2.0)
	match weapon_id:
		Weapons.PELLET:
			# Shell casing ejected up and backwards.
			var eject := Vector2(-dir.x * 50.0 + _rng.randf_range(-20.0, 20.0), _rng.randf_range(-130.0, -80.0))
			debris.add_casing(pos - dir * 6.0, eject)
			_kick(-dir, kick_fire * 0.5)
			sfx.play("pellet", _rng.randf_range(0.92, 1.08))
		Weapons.ORB:
			RingPop.spawn(self, pos, Color(1, 0.8, 0.35), 4.0, 14.0, 0.18)
			_kick(-dir, kick_fire * 2.5)
			sfx.play("land", 0.6)
		Weapons.BEAM:
			RingPop.spawn(self, pos, Color.WHITE, 3.0, 18.0, 0.15)
			_kick(-dir, kick_fire * 3.0)
			if camera != null:
				camera.add_trauma(0.15)
			sfx.play("beam")
		_:
			_kick(-dir, kick_fire * 1.5)
			sfx.play("shoot", _rng.randf_range(0.94, 1.06))


func _on_beam_fired(from: Vector2, to: Vector2, owner_id: int) -> void:
	var c: Color = Palette.player_color(owner_id)
	BeamFlash.spawn(self, from, to, c, 4.0, 0.2)
	_light_flash(to, c.lerp(Color.WHITE, 0.5), 2.5, 0.9, 0.15)
	_light_flash(from.lerp(to, 0.5), c, 1.5, 1.4, 0.12)


func _on_beam_swept(from: Vector2, to: Vector2, owner_id: int) -> void:
	# One thin flash per tick; held longer in slow motion so the sweep doesn't flicker.
	var seconds: float = clampf(0.05 / maxf(world.time_scale, 0.05), 0.05, 0.6)
	BeamFlash.spawn(self, from, to, Palette.player_color(owner_id), 2.5, seconds)
	Sparks.burst(self, to, (from - to).normalized(), Color.WHITE, 2, 60.0, 90.0, 0.15)


func _on_air_kicked(player_id: int, kick_pos: Vector2, push_dir: Vector2) -> void:
	RingPop.spawn(self, kick_pos, Color(1, 1, 1, 0.8), 2.0, 14.0, 0.12)
	Sparks.burst(self, kick_pos, -push_dir, Color(0.85, 0.85, 0.9), 6, 60.0, 90.0, 0.2)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(Vector2(0.85, 1.15))
	sfx.play("jump", 1.35)


func _on_player_punched(player_id: int, pos: Vector2, dir: Vector2, hit_surface: bool, hit_player: bool) -> void:
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_punch()
	if hit_surface:
		# Pushing off a surface: dust + a pop where the fist landed.
		Sparks.burst(self, pos, -dir, DUST, 8, 70.0, 110.0, 0.25)
		RingPop.spawn(self, pos, Color.WHITE, 2.0, 12.0, 0.12)
		_kick(dir, 2.5)
	elif not hit_player:
		Sparks.burst(self, pos, dir, Color(1, 1, 1, 0.8), 3, 20.0, 90.0, 0.12)  # whiff swoosh
	sfx.play("punch", 1.0 if (hit_surface or hit_player) else 1.4)


func _on_weapon_thrown(pos: Vector2, dir: Vector2, _player_id: int) -> void:
	Sparks.burst(self, pos, dir, Color(0.9, 0.9, 0.9), 4, 30.0, 120.0, 0.2)
	sfx.play("throw", 0.8)


func _on_weapon_exploded(pos: Vector2, owner_id: int) -> void:
	var c: Color = Palette.player_color(owner_id)
	RingPop.spawn(self, pos, Color.WHITE, 4.0, 34.0, 0.2)
	RingPop.spawn(self, pos, Color(1.0, 0.7, 0.3), 2.0, 26.0, 0.3)
	Sparks.burst(self, pos, Vector2.UP, Color(1.0, 0.75, 0.35), 26, 180.0, 240.0, 0.5)
	Sparks.burst(self, pos, Vector2.UP, c, 10, 180.0, 160.0, 0.4)
	_light_flash(pos, Color(1.0, 0.75, 0.45), 3.5, 1.6, 0.25)
	debris.add_blast_mark(pos, 14.0)
	debris.add_chunks(pos, Vector2.UP, 14, 260.0, 80.0)
	if _rng.randf() < explosion_word_chance:
		ComicText.spawn(self, pos + Vector2(0, -6), _pick(WORDS_BOOM), Color(1.0, 0.55, 0.2), 16, 0.9)
	_kick(Vector2.UP, 5.0)
	if camera != null:
		camera.add_trauma(0.3)
	sfx.play("explode")


func _on_weapon_picked_up(player_id: int, pos: Vector2, weapon_id: int) -> void:
	var item_col: Color = PickupManager.item_color(weapon_id)
	var picker: Player = world.get_player(player_id)
	if picker != null and not PickupManager.is_throwable(weapon_id):
		picker.visual_gun_wobble()
	RingPop.spawn(self, pos, item_col, 10.0, 3.0, 0.12)
	Sparks.burst(self, pos, Vector2.UP, item_col, 8, 180.0, 70.0, 0.3)
	_flash_player(player_id, 0.35, 0.0)
	sfx.play("pickup")


func _on_player_staggered(player_id: int, pos: Vector2) -> void:
	DamageNumber.spawn(self, pos + Vector2(0, -10), "STAGGER", Color(1, 0.9, 0.3), 8, 1.0)
	RingPop.spawn(self, pos, Color(1, 0.9, 0.3), 4.0, 20.0, 0.25)
	_flash_player(player_id, 1.0, flash_hold * 2.0)
	sfx.play("dry", 0.5)


## Reflect-chain payoff hit: the biggest impact in the game short of a kill.
func _on_chain_hit(pos: Vector2, chain: int) -> void:
	var gold := Color(1.0, 0.85, 0.3)
	RingPop.spawn(self, pos, Color.WHITE, 4.0, 40.0, 0.25)
	RingPop.spawn(self, pos, gold, 3.0, 28.0, 0.35)
	Sparks.burst(self, pos, Vector2.UP, gold, 30, 180.0, 260.0, 0.5)
	_light_flash(pos, gold, 4.0, 1.8, 0.3)
	DamageNumber.spawn(self, pos + Vector2(0, -16), "x%d CHAIN!" % chain, gold, 10, 1.1)
	if camera != null:
		camera.add_trauma(0.45)
	sfx.play("reflect", 0.8)


func _on_player_disarmed(_player_id: int, pos: Vector2) -> void:
	RingPop.spawn(self, pos, Color(1, 1, 1, 0.9), 3.0, 16.0, 0.15)
	Sparks.burst(self, pos, Vector2.UP, Color(0.9, 0.9, 0.95), 6, 90.0, 120.0, 0.25)
	sfx.play("dry", 0.7)


func _on_grenade_bounced(pos: Vector2, normal: Vector2) -> void:
	Sparks.burst(self, pos, normal, Color(0.85, 0.85, 0.8), 3, 70.0, 60.0, 0.15)
	sfx.play("dry", _rng.randf_range(1.2, 1.5))


func _on_weapon_switched(_player_id: int) -> void:
	sfx.play("switch")


func _on_weapon_reload_started(_player_id: int) -> void:
	sfx.play("reload")


func _on_weapon_dry_fired(_player_id: int) -> void:
	sfx.play("dry")


func _on_blocked(pos: Vector2, dir: Vector2, player_id: int) -> void:
	var c: Color = Palette.player_color(player_id)
	_light_flash(pos, Color(0.85, 0.93, 1.0), 3.5, 1.3, 0.2)
	Sparks.burst(self, pos, dir, Color.WHITE, 18, 70.0, 260.0)
	Sparks.burst(self, pos, dir, c, 10, 40.0, 160.0)
	RingPop.spawn(self, pos, Color.WHITE, 4.0, 26.0, 0.18)
	RingPop.spawn(self, pos, c, 2.0, 16.0, 0.26)
	_flash_player(player_id, 0.7, 0.0)
	ComicText.spawn(self, pos, _pick(WORDS_REFLECT), Color(0.75, 0.9, 1.0), 11, 0.6)
	_kick(dir, kick_block)
	if camera != null:
		camera.add_trauma(shake_block)
		camera.add_zoom_punch(zoom_block)
	sfx.play("reflect")


func _on_grabbed(pos: Vector2, player_id: int) -> void:
	_light_flash(pos, Color(1, 0.9, 0.4), 1.8, 0.6, 0.1)
	Sparks.burst(self, pos, Vector2.UP, Color(1, 0.9, 0.4), 8, 180.0, 80.0, 0.25)
	RingPop.spawn(self, pos, Color(1, 0.9, 0.4), 8.0, 3.0, 0.1)  # shrinking: "snap to hand"
	_flash_player(player_id, 0.5, 0.0)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(squash_catch)
	sfx.play("grab")


func _on_thrown(pos: Vector2, dir: Vector2, player_id: int) -> void:
	_light_flash(pos, Palette.player_color(player_id), 2.0, 0.6, 0.1)
	Sparks.burst(self, pos, dir, Color(1, 0.9, 0.4), 8, 30.0, 160.0, 0.25)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_gun_kick(3.0)
	_kick(-dir, kick_throw)
	sfx.play("throw")


func _on_hit_wall(pos: Vector2, normal: Vector2) -> void:
	Sparks.burst(self, pos, normal, Color(1.0, 0.7, 0.35), 7, 60.0, 120.0, 0.25)
	RingPop.spawn(self, pos, Color(1.0, 0.8, 0.5), 1.0, 7.0, 0.1)
	_light_flash(pos, Color(1.0, 0.6, 0.3), 1.2, 0.4, 0.08)
	debris.add_mark(pos)
	if _rng.randf() < 0.5:
		debris.add_chunks(pos + normal, normal, 1, 120.0, 60.0)
	sfx.play("wall", _rng.randf_range(0.9, 1.1))


# ------------------------------------------------------------------ players

func _on_player_hit(player_id: int, pos: Vector2, dir: Vector2, damage: int) -> void:
	DamageNumber.spawn(self, pos, str(damage), Color(1, 0.95, 0.8) if damage < 30 else Color(1, 0.6, 0.3), 8 if damage < 30 else 10)
	# Sparks fly on along the shot direction, away from the impact.
	Sparks.burst(self, pos, dir, Palette.player_color(player_id), 14, 45.0, 220.0)
	Sparks.burst(self, pos, dir, Color.WHITE, 6, 20.0, 280.0, 0.2)
	RingPop.spawn(self, pos, Color.WHITE, 2.0, 12.0, 0.1)
	_light_flash(pos, Color(1, 0.5, 0.35), 2.2, 0.8, 0.1)
	_flash_player(player_id, 1.0, flash_hold)
	_last_hit_dir[player_id] = dir
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(squash_hit)
		if damage >= big_hit_damage:
			p.visual_dizzy(0.9)  # seeing stars
	_hit_word(pos, damage)
	_kick(dir, kick_hit)
	sfx.play("hit")


func _on_player_died(player_id: int, pos: Vector2) -> void:
	var c: Color = Palette.player_color(player_id)
	var victim: Player = world.get_player(player_id)
	if victim != null:
		body_parts.pop(victim, _last_hit_dir.get(player_id, Vector2.UP))
		_last_hit_dir.erase(player_id)
	Sparks.burst(self, pos, Vector2.UP, c, 40, 180.0, 260.0, 0.6)
	Sparks.burst(self, pos, Vector2.UP, Color.WHITE, 16, 180.0, 180.0, 0.4)
	RingPop.spawn(self, pos, c, 4.0, 40.0, 0.3)
	_light_flash(pos, c, 3.0, 1.5, 0.35)
	_kick(Vector2.UP, kick_death)
	if camera != null:
		camera.add_trauma(shake_death)
	sfx.play("death")


## Maybe a comic word for a hit: the more damage, the likelier, bigger and louder.
func _hit_word(pos: Vector2, damage: int) -> void:
	var chance: float = minf(word_base_chance + word_chance_per_damage * damage, word_max_chance)
	if _rng.randf() >= chance:
		return
	var tier: int = 0
	if damage >= big_hit_damage:
		tier = 2
	elif damage >= medium_hit_damage:
		tier = 1
	var words: Array = [WORDS_LIGHT, WORDS_MEDIUM, WORDS_BIG][tier]
	var size: int = [10, 12, 15][tier]
	ComicText.spawn(self, pos + Vector2(0, -10), _pick(words), WORD_COLORS[tier], size, 0.6 + 0.15 * tier)


func _pick(words: Array) -> String:
	return words[_rng.randi_range(0, words.size() - 1)]


func _on_player_respawned(player_id: int, pos: Vector2) -> void:
	Sparks.burst(self, pos, Vector2.UP, Palette.player_color(player_id), 16, 180.0, 90.0, 0.4)


func _on_rolled(player_id: int, pos: Vector2, dir: int) -> void:
	Sparks.burst(self, pos + Vector2(0, 7), Vector2(-dir, -0.4), DUST, 6, 30.0, 70.0, 0.25)
	_flash_player(player_id, roll_window_flash, 0.0)
	sfx.play("roll")


func _on_wall_jumped(player_id: int, wall_pos: Vector2, away_dir: int) -> void:
	Sparks.burst(self, wall_pos, Vector2(away_dir, -0.2), DUST, 7, 50.0, 80.0, 0.25)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(stretch_jump)
	sfx.play("jump", 1.1)


func _on_wall_bounced(player_id: int, wall_pos: Vector2, away_dir: int, speed: float) -> void:
	var strength: float = clampf(speed / 600.0, 0.5, 1.5)
	var c: Color = Palette.player_color(player_id).lerp(Color.WHITE, 0.5)
	RingPop.spawn(self, wall_pos, Color.WHITE, 3.0, 22.0 * strength, 0.22)
	RingPop.spawn(self, wall_pos, c, 2.0, 14.0 * strength, 0.3)
	Sparks.burst(self, wall_pos, Vector2(away_dir, 0), Color.WHITE, 12, 80.0, 180.0 * strength, 0.3)
	_light_flash(wall_pos, c, 2.0, 0.8, 0.12)
	_kick(Vector2(away_dir, -1), 3.0 * strength)
	sfx.play("land", 1.4)


func _process(delta: float) -> void:
	_charge_sounds(delta)
	# Dust trickling off the wall while wall-sliding.
	_wall_dust_timer -= delta
	if _wall_dust_timer > 0.0:
		return
	_wall_dust_timer = 0.07
	for p: Player in world.players:
		if p.alive and p.wall_sliding:
			var pos: Vector2 = p.global_position + Vector2(p.wall_dir * Player.BODY_SIZE.x * 0.5, -4)
			Sparks.burst(self, pos, Vector2(-p.wall_dir, -0.5), DUST, 2, 40.0, 30.0, 0.25)


## Charge-up cue: blips that rise in pitch (and speed up) as a charge weapon fills.
func _charge_sounds(delta: float) -> void:
	_charge_sfx_timer -= delta
	if _charge_sfx_timer > 0.0:
		return
	for p: Player in world.players:
		var def: WeaponDef = p.current_weapon()
		if not p.alive or def == null or def.charge_ticks <= 0 or p.charge <= 0:
			continue
		if p.charge >= def.charge_ticks:
			continue  # fully charged: silent, the glow shows it's ready
		var ratio: float = float(p.charge) / float(def.charge_ticks)
		sfx.play("charge", lerpf(0.7, 2.2, ratio))
		_charge_sfx_timer = lerpf(0.09, 0.04, ratio)
		return


func _on_slid(_player_id: int, feet_pos: Vector2, dir: int) -> void:
	Sparks.burst(self, feet_pos, Vector2(-dir, -0.3), DUST, 8, 25.0, 90.0, 0.3)
	sfx.play("roll", 0.8)


func _on_jumped(player_id: int, feet_pos: Vector2) -> void:
	Sparks.burst(self, feet_pos, Vector2.DOWN, DUST, 5, 70.0, 50.0, 0.22)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(stretch_jump)
	sfx.play("jump")


func _on_landed(player_id: int, feet_pos: Vector2, fall_speed: float) -> void:
	if fall_speed < land_min_speed:
		return
	var strength: float = clampf(fall_speed / 400.0, 0.3, 1.0)
	Sparks.burst(self, feet_pos, Vector2.LEFT, DUST, 4, 25.0, 70.0 * strength, 0.22)
	Sparks.burst(self, feet_pos, Vector2.RIGHT, DUST, 4, 25.0, 70.0 * strength, 0.22)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(Vector2.ONE.lerp(squash_land, strength))
	_kick(Vector2.DOWN, kick_land * strength)
	sfx.play("land", lerpf(1.2, 0.85, strength))


func _on_turned(_player_id: int, feet_pos: Vector2, dir: int) -> void:
	# Skid dust thrown ahead of the old direction of travel.
	Sparks.burst(self, feet_pos, Vector2(-dir, -0.5), DUST, 5, 25.0, 80.0, 0.22)


func _on_match_won(_player_id: int) -> void:
	sfx.play("win")


# ------------------------------------------------------------------ helpers

func _kick(dir: Vector2, pixels: float) -> void:
	if camera != null:
		camera.add_kick(dir, pixels)


## `amount` 1 = fully white. Holds for `hold` seconds, then fades.
func _flash_player(player_id: int, amount: float, hold: float) -> void:
	var p: Player = world.get_player(player_id)
	if p == null or p.sprite == null:
		return
	var mat := p.sprite.material as ShaderMaterial
	if mat == null:
		return
	if _flash_tweens.has(player_id):
		(_flash_tweens[player_id] as Tween).kill()
	mat.set_shader_parameter("flash", amount)
	var tw: Tween = create_tween()
	if hold > 0.0:
		tw.tween_interval(hold)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("flash", v), amount, 0.0, flash_fade)
	_flash_tweens[player_id] = tw


## Oversized muzzle flash: a bright cone + core that lives for about 2 frames.
func _muzzle_flash(pos: Vector2, dir: Vector2, color: Color) -> void:
	var cone := Polygon2D.new()
	cone.polygon = PackedVector2Array([Vector2(-2, 0), Vector2(1, -5), Vector2(15, 0), Vector2(1, 5)])
	cone.color = color.lerp(Color.WHITE, 0.6)
	cone.position = pos
	cone.rotation = dir.angle()
	cone.material = FxResources.unshaded_material()
	add_child(cone)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([Vector2(-1, 0), Vector2(1, -2.5), Vector2(8, 0), Vector2(1, 2.5)])
	core.color = Color.WHITE
	core.use_parent_material = true
	cone.add_child(core)
	get_tree().create_timer(0.035).timeout.connect(cone.queue_free)


func _light_flash(pos: Vector2, color: Color, energy: float, scale_mult: float, duration: float) -> void:
	var l := PointLight2D.new()
	l.texture = FxResources.light_texture()
	l.color = color
	l.energy = energy
	l.texture_scale = scale_mult
	l.position = pos
	add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, "energy", 0.0, duration)
	tw.tween_callback(l.queue_free)
