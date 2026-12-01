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
## Brief zoom-in when a shield reflects a projectile.
@export var zoom_block: float = 0.06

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
var sfx: Sfx
var _flash_tweens: Dictionary = {}
var _rng := RandomNumberGenerator.new()  # visual-only randomness
var _wall_dust_timer: float = 0.0

const DUST := Color(0.62, 0.58, 0.54)


func setup(game_world: GameWorld, shake_camera: ShakeCamera) -> void:
	world = game_world
	camera = shake_camera
	world.projectile_fired.connect(_on_fired)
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


func _ready() -> void:
	debris = Debris.new()
	debris.world = world
	add_child(debris)
	sfx = Sfx.new()
	sfx.world = world
	add_child(sfx)


# ------------------------------------------------------------------ projectiles

func _on_fired(pos: Vector2, dir: Vector2, owner_id: int) -> void:
	var c: Color = Palette.player_color(owner_id)
	_muzzle_flash(pos, dir, c)
	_light_flash(pos, c.lerp(Color.WHITE, 0.5), 3.0, 0.9, 0.06)
	Sparks.burst(self, pos, dir, c.lerp(Color.WHITE, 0.4), 5, 25.0, 110.0, 0.2)
	# Shell casing ejected up and backwards.
	var eject := Vector2(-dir.x * 50.0 + _rng.randf_range(-20.0, 20.0), _rng.randf_range(-130.0, -80.0))
	debris.add_casing(pos - dir * 6.0, eject)
	var p: Player = world.get_player(owner_id)
	if p != null:
		p.visual_gun_kick(4.0)
	_kick(-dir, kick_fire)
	sfx.play("shoot", _rng.randf_range(0.94, 1.06))


func _on_blocked(pos: Vector2, dir: Vector2, player_id: int) -> void:
	var c: Color = Palette.player_color(player_id)
	_light_flash(pos, Color(0.85, 0.93, 1.0), 3.5, 1.3, 0.2)
	Sparks.burst(self, pos, dir, Color.WHITE, 18, 70.0, 260.0)
	Sparks.burst(self, pos, dir, c, 10, 40.0, 160.0)
	RingPop.spawn(self, pos, Color.WHITE, 4.0, 26.0, 0.18)
	RingPop.spawn(self, pos, c, 2.0, 16.0, 0.26)
	_flash_player(player_id, 0.7, 0.0)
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
	sfx.play("wall", _rng.randf_range(0.9, 1.1))


# ------------------------------------------------------------------ players

func _on_player_hit(player_id: int, pos: Vector2, dir: Vector2, _damage: int) -> void:
	# Sparks fly on along the shot direction, away from the impact.
	Sparks.burst(self, pos, dir, Palette.player_color(player_id), 14, 45.0, 220.0)
	Sparks.burst(self, pos, dir, Color.WHITE, 6, 20.0, 280.0, 0.2)
	RingPop.spawn(self, pos, Color.WHITE, 2.0, 12.0, 0.1)
	_light_flash(pos, Color(1, 0.5, 0.35), 2.2, 0.8, 0.1)
	_flash_player(player_id, 1.0, flash_hold)
	var p: Player = world.get_player(player_id)
	if p != null:
		p.visual_squash(squash_hit)
	_kick(dir, kick_hit)
	sfx.play("hit")


func _on_player_died(player_id: int, pos: Vector2) -> void:
	var c: Color = Palette.player_color(player_id)
	Sparks.burst(self, pos, Vector2.UP, c, 40, 180.0, 260.0, 0.6)
	Sparks.burst(self, pos, Vector2.UP, Color.WHITE, 16, 180.0, 180.0, 0.4)
	RingPop.spawn(self, pos, c, 4.0, 40.0, 0.3)
	_light_flash(pos, c, 3.0, 1.5, 0.35)
	_kick(Vector2.UP, kick_death)
	if camera != null:
		camera.add_trauma(shake_death)
	sfx.play("death")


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
	# Dust trickling off the wall while wall-sliding.
	_wall_dust_timer -= delta
	if _wall_dust_timer > 0.0:
		return
	_wall_dust_timer = 0.07
	for p: Player in world.players:
		if p.alive and p.wall_sliding:
			var pos: Vector2 = p.global_position + Vector2(p.wall_dir * Player.BODY_SIZE.x * 0.5, -4)
			Sparks.burst(self, pos, Vector2(-p.wall_dir, -0.5), DUST, 2, 40.0, 30.0, 0.25)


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
