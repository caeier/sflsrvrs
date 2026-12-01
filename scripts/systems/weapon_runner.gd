extends Node2D

const GameBalance = preload("res://scripts/core/game_balance.gd")
const ItemCatalog = preload("res://scripts/core/item_catalog.gd")
const EnemyScript = preload("res://scripts/entities/enemy.gd")
const PlayerScript = preload("res://scripts/entities/player.gd")
const SpatialGridScript = preload("res://scripts/systems/spatial_grid.gd")

## Executes and renders all 11 Vampire Survivors weapons and their 11 evolutions.
## Uses SpatialGrid queries, pooled projectiles, deferred AoE resolution, and 360-degree auto-aim.

signal damage_requested(enemy_index: int, dmg: float, impulse: Vector2, is_crit: bool, source_weapon: String)
signal heal_requested(amount: float)
signal sfx_requested(sound_id: String, pitch: float, vol_db: float)


class WeaponProj extends RefCounted:
	var weapon_id: String = ""
	var mode: String = "linear" # linear, gravity, boomerang, bounce
	var pos: Vector2 = Vector2.ZERO
	var prev_pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var base_dir: Vector2 = Vector2.RIGHT
	var accel: Vector2 = Vector2.ZERO
	var damage: float = 10.0
	var radius: float = 8.0
	var pierce_left: int = 1
	var max_pierce: int = 1
	var lifetime: float = 1.5
	var max_life: float = 1.5
	var rotation: float = 0.0
	var spin: float = 0.0
	var knockback: float = 120.0
	var crit_chance: float = 0.0
	var is_evolved: bool = false
	var explodes_on_bounce: bool = false
	var has_reversed: bool = false
	var bounce_cd: float = 0.0
	var share_cast_heal: bool = false
	var hit_ids: Dictionary = {}


class PendingShot extends RefCounted:
	var weapon_id: String = ""
	var delay: float = 0.0
	var speed: float = 460.0
	var dmg: float = 10.0
	var radius: float = 7.0
	var pierce: int = 1
	var lifetime: float = 1.6
	var knockback: float = 135.0
	var spread_angle: float = 0.0
	var is_evolved: bool = false


class QueuedExplosion extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var damage: float = 20.0
	var radius: float = 60.0


class SlashArc extends RefCounted:
	var origin: Vector2 = Vector2.ZERO
	var angle: float = 0.0
	var reach: float = 114.0
	var half_arc: float = 0.62
	var life: float = 0.16
	var max_life: float = 0.16
	var is_evolved: bool = false
	var seed_val: int = 1


class PendingWhipSwing extends RefCounted:
	var delay: float = 0.08
	var angle: float = 0.0
	var reach: float = 94.0
	var half_arc: float = 0.62
	var dmg: float = 10.0
	var crit_chance: float = 0.2
	var evo: bool = false
	var speed_mult: float = 1.0
	var dur_mult: float = 1.0


class GroundZone extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var drop_timer: float = 0.20
	var drop_max: float = 0.20
	var radius: float = 52.0
	var spawn_radius: float = 52.0
	var max_radius: float = 84.0
	var damage: float = 10.0
	var tick_timer: float = 0.0
	var life: float = 2.0
	var max_life: float = 2.0
	var is_evolved: bool = false


class LightningBolt extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 52.0
	var life: float = 0.24
	var max_life: float = 0.24
	var is_evolved: bool = false
	var jag_seed: int = 1


class PendingThunder extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 52.0
	var damage: float = 65.0
	var delay: float = 0.22


class ExplosionFlash extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 60.0
	var life: float = 0.24
	var max_life: float = 0.24


# Pre-allocated unit/base geometry arrays (drawn via draw_set_transform for zero GC!)
static var _knife_blade_pts: PackedVector2Array = PackedVector2Array([
	Vector2(1.9, 0.0), Vector2(0.15, -0.45), Vector2(-0.55, -0.45),
	Vector2(-0.55, 0.45), Vector2(0.15, 0.45),
])
static var _knife_guard_pts: PackedVector2Array = PackedVector2Array([
	Vector2(-0.45, -0.80), Vector2(-0.72, -0.80), Vector2(-0.72, 0.80), Vector2(-0.45, 0.80),
])
static var _axe_blade_pts: PackedVector2Array = PackedVector2Array([
	Vector2(-0.20, -0.25), Vector2(0.65, -0.95), Vector2(1.05, -0.45),
	Vector2(1.05, 0.45), Vector2(0.65, 0.95), Vector2(-0.20, 0.25),
])
static var _scythe_blade_pts: PackedVector2Array = PackedVector2Array([
	Vector2(-0.25, -0.95), Vector2(0.85, -0.75), Vector2(1.15, -0.05),
	Vector2(0.80, 0.72), Vector2(0.15, 0.98), Vector2(0.50, 0.45),
	Vector2(0.55, -0.15), Vector2(0.20, -0.58),
])
static var _cross_star_pts: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -1.05), Vector2(0.26, -0.26), Vector2(1.05, 0.0), Vector2(0.26, 0.26),
	Vector2(0.0, 1.05), Vector2(-0.26, 0.26), Vector2(-1.05, 0.0), Vector2(-0.26, -0.26),
])
static var _rune_poly_pts: PackedVector2Array = PackedVector2Array([
	Vector2(1.30, 0.0), Vector2(0.0, 0.72), Vector2(-1.30, 0.0), Vector2(0.0, -0.72),
])
static var _rune_outline_pts: PackedVector2Array = PackedVector2Array([
	Vector2(1.30, 0.0), Vector2(0.0, 0.72), Vector2(-1.30, 0.0), Vector2(0.0, -0.72), Vector2(1.30, 0.0),
])
static var _comet_tail_pts: PackedVector2Array = PackedVector2Array([
	Vector2(0.25, -0.85), Vector2(-2.5, 0.0), Vector2(0.25, 0.85),
])
static var _wand_tail_pts: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -0.78), Vector2(-3.2, 0.0), Vector2(0.0, 0.78),
])
static var _heaven_sword_pts: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -1.08), Vector2(0.20, -0.22), Vector2(0.95, -0.10), Vector2(0.24, 0.16),
	Vector2(0.0, 0.96), Vector2(-0.24, 0.16), Vector2(-0.95, -0.10), Vector2(-0.20, -0.22),
])

var ground_canvas: Node2D = null
var _player_ref: PlayerScript = null

var _cooldowns: Dictionary = {}
var _projs: Array[WeaponProj] = []
var _proj_pool: Array[WeaponProj] = []
var _pending_shots: Array[PendingShot] = []
var _pending_whips: Array[PendingWhipSwing] = []
var _queued_explosions: Array[QueuedExplosion] = []

var _slashes: Array[SlashArc] = []
var _zones: Array[GroundZone] = []
var _lightnings: Array[LightningBolt] = []
var _pending_thunders: Array[PendingThunder] = []
var _explosions: Array[ExplosionFlash] = []
var _vis_cand_indices: PackedInt32Array = PackedInt32Array()
var _slash_rib: PackedVector2Array = PackedVector2Array()
var _slash_cols: PackedColorArray = PackedColorArray()
var _whip_rib: PackedVector2Array = PackedVector2Array()
var _whip_cols: PackedColorArray = PackedColorArray()
var _bolt_pts: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

var _bible_active: bool = false
var _bible_timer: float = 0.0
var _bible_angle: float = 0.0
var _bible_vis_alpha: float = 0.0

var _garlic_pulse_anim: float = 0.0
var _garlic_rune_angle: float = 0.0
var _soul_eater_kills: int = 0
var _soul_eater_bonus: float = 0.0
var _whip_cast_heal_used: bool = false
var _whip_heal_cooldown_until: float = -10.0
var _sim_time: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	ensure_ground_canvas()


func ensure_ground_canvas() -> Node2D:
	if ground_canvas == null:
		ground_canvas = Node2D.new()
		ground_canvas.draw.connect(_draw_ground_fx)
	return ground_canvas


func reset(seed_value: int = 0) -> void:
	for p in _projs:
		_recycle_proj(p)
	_projs.clear()
	_cooldowns.clear()
	_pending_shots.clear()
	_pending_whips.clear()
	_queued_explosions.clear()
	_slashes.clear()
	_zones.clear()
	_lightnings.clear()
	_pending_thunders.clear()
	_explosions.clear()
	_bible_active = false
	_bible_timer = 0.0
	_bible_angle = 0.0
	_bible_vis_alpha = 0.0
	_garlic_pulse_anim = 0.0
	_garlic_rune_angle = 0.0
	_soul_eater_kills = 0
	_soul_eater_bonus = 0.0
	_whip_cast_heal_used = false
	_whip_heal_cooldown_until = -10.0
	_sim_time = 0.0
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	queue_redraw()
	if ground_canvas != null:
		ground_canvas.queue_redraw()


func notify_enemy_killed(source_weapon: String, is_garlic_evolved: bool = false) -> void:
	if source_weapon == "garlic" and is_garlic_evolved:
		_soul_eater_kills += 1
		_soul_eater_bonus = minf(45.0, float(_soul_eater_kills) * 0.15)
		if _soul_eater_kills % 10 == 0:
			heal_requested.emit(1.0)


func step_weapons(
	delta: float,
	player: PlayerScript,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript = null,
	elapsed_time: float = -1.0
) -> void:
	_player_ref = player
	if elapsed_time >= 0.0:
		_sim_time = elapsed_time
	else:
		_sim_time += delta

	var might: float = player.get_might()
	var cd_mult: float = player.get_cooldown_mult()
	var area_mult: float = player.get_area_mult()
	var speed_mult: float = player.get_speed_mult()
	var dur_mult: float = player.get_duration_mult()
	var bonus_amt: int = player.get_bonus_amount()
	var luck: float = player.get_luck()

	for w_id_var in player.weapon_order:
		var w_id: String = str(w_id_var)
		var lvl: int = int(player.weapons.get(w_id, 0))
		if lvl <= 0:
			continue
		var evo: bool = bool(player.evolved_weapons.get(w_id, false))
		_step_single_weapon(delta, w_id, lvl, evo, player, enemies, grid, might, cd_mult, area_mult, speed_mult, dur_mult, bonus_amt, luck)

	_step_pending_shots(delta, player, enemies, grid)
	_step_pending_whips(delta, player, enemies, grid)
	_step_projs(delta, player, enemies, grid)
	_resolve_queued_explosions(enemies, grid)
	_step_slashes(delta, player)
	_step_zones(delta, player, enemies, grid)
	_step_lightnings(delta, enemies, grid)
	_step_explosions(delta)

	if _garlic_pulse_anim > 0.0:
		_garlic_pulse_anim = maxf(0.0, _garlic_pulse_anim - delta * 2.5)
	_garlic_rune_angle = fmod(_garlic_rune_angle + delta * 0.55, TAU)

	queue_redraw()
	if ground_canvas != null:
		ground_canvas.queue_redraw()


func _acquire_proj() -> WeaponProj:
	if not _proj_pool.is_empty():
		var p: WeaponProj = _proj_pool.pop_back()
		p.hit_ids.clear()
		p.has_reversed = false
		p.explodes_on_bounce = false
		p.bounce_cd = 0.0
		p.share_cast_heal = false
		p.crit_chance = 0.0
		p.accel = Vector2.ZERO
		p.spin = 0.0
		p.rotation = 0.0
		p.hit_ids = {}
		return p
	return WeaponProj.new()


func _recycle_proj(p: WeaponProj) -> void:
	if _proj_pool.size() < 256:
		p.hit_ids.clear()
		_proj_pool.append(p)


func _step_single_weapon(
	delta: float,
	w_id: String,
	lvl: int,
	evo: bool,
	player: PlayerScript,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	might: float,
	cd_mult: float,
	area_mult: float,
	speed_mult: float,
	dur_mult: float,
	bonus_amt: int,
	luck: float
) -> void:
	if w_id == "king_bible":
		_step_king_bible(delta, lvl, evo, player, enemies, grid, might, cd_mult, area_mult, speed_mult, dur_mult, bonus_amt)
		return

	var rem: float = float(_cooldowns.get(w_id, 0.12)) - delta
	if rem > 0.0:
		_cooldowns[w_id] = rem
		return

	match w_id:
		"magic_wand":
			var target_idx: int = _nearest_enemy_idx(player.position, enemies, grid, 640.0)
			if target_idx == -1:
				_cooldowns[w_id] = 0.08
				return
			var cd: float = (0.145 / (1.0 + 0.35 * float(bonus_amt))) if evo else (0.95 if lvl >= 3 else 1.15)
			_cooldowns[w_id] = cd * cd_mult
			var amt: int = 1 if evo else (_wand_amount(lvl) + bonus_amt)
			var dmg: float = (26.0 if evo else _wand_damage(lvl)) * might
			var pierce: int = 3 if evo else (2 if lvl >= 7 else 1)
			var spd: float = (520.0 if evo else 460.0) * speed_mult
			var rad: float = (8.0 if evo else 7.0) * area_mult
			var dir_w: Vector2 = (enemies[target_idx].position - player.position).normalized()
			_spawn_single_linear("magic_wand", player.position, dir_w, spd, dmg, rad, pierce, 2.0, 135.0, evo)
			for s_i in range(1, amt):
				_queue_pending_shot("magic_wand", float(s_i) * 0.045, spd, dmg, rad, pierce, 2.0, 135.0, 0.0, evo)
			sfx_requested.emit("shoot", 1.0, -2.5)

		"whip":
			var cd_w: float = (1.05 if evo else 1.30) * cd_mult
			_cooldowns[w_id] = cd_w
			var sides: int = (2 if (evo or lvl >= 2) else 1) + bonus_amt
			var dmg_w: float = (62.0 if evo else (12.0 + float(maxi(0, lvl - 2)) * 5.5)) * might
			var w_area: float = area_mult * (1.28 if evo else (1.20 if lvl >= 6 else (1.10 if lvl >= 4 else 1.0)))
			var reach: float = 94.0 * w_area
			var crit_ch: float = clampf((0.38 if evo else 0.22) * luck, 0.0, 0.85)
			_whip_cast_heal_used = false
			var base_angle: float = _pick_whip_hybrid_primary_angle(player, enemies, grid, 620.0)
			var sec_angle: float = _pick_whip_secondary_angle(player, enemies, grid, base_angle, 360.0)
			_trigger_whip_slash(player, enemies, grid, base_angle, reach, 0.62, dmg_w, crit_ch, evo, true, speed_mult, dur_mult, true)
			for s_idx in range(1, sides):
				var angle_s: float = sec_angle
				var stagger_d: float = 0.08
				if s_idx >= 2:
					var fan_step: int = int(floor(float(s_idx) * 0.5))
					var sign_f: float = 1.0 if (s_idx % 2 == 0) else -1.0
					angle_s = base_angle + sign_f * float(fan_step) * 0.78
					stagger_d = 0.14 + float(s_idx - 2) * 0.06
				var pws := PendingWhipSwing.new()
				pws.delay = stagger_d
				pws.angle = angle_s
				pws.reach = reach
				pws.half_arc = 0.62
				pws.dmg = dmg_w
				pws.crit_chance = crit_ch
				pws.evo = evo
				pws.speed_mult = speed_mult
				pws.dur_mult = dur_mult
				_pending_whips.append(pws)
			sfx_requested.emit("slash_whoosh", 1.15 if evo else 1.0, -2.0)

		"knife":
			var cd_k: float = ((0.13 / (1.0 + 0.35 * float(bonus_amt))) if evo else maxf(0.52, 0.82 - float(lvl) * 0.03)) * cd_mult
			_cooldowns[w_id] = cd_k
			var amt_k: int = 1 if evo else (_knife_amount(lvl) + bonus_amt)
			var dmg_k: float = (17.0 if evo else _knife_damage(lvl)) * might
			var pierce_k: int = 4 if evo else (3 if lvl >= 7 else (2 if lvl >= 5 else 1))
			var spd_k: float = 650.0 * speed_mult
			var rad_k: float = 6.0 * area_mult
			var target_k_idx: int = _nearest_enemy_idx(player.position, enemies, grid, 650.0)
			var dir_k: Vector2 = (enemies[target_k_idx].position - player.position).normalized() if target_k_idx != -1 else player.facing_dir.normalized()
			if dir_k.length_squared() < 0.01:
				dir_k = Vector2.RIGHT
			_spawn_single_linear("knife", player.position, dir_k, spd_k, dmg_k, rad_k, pierce_k, 1.85, 115.0, evo)
			for s_i in range(1, amt_k):
				var spread_k: float = (float(s_i) - float(amt_k - 1) * 0.5) * 0.045
				_queue_pending_shot("knife", float(s_i) * 0.038, spd_k, dmg_k, rad_k, pierce_k, 1.85, 115.0, spread_k, evo)
			sfx_requested.emit("blade_flick", 1.12 if evo else 1.0, -4.5)

		"axe":
			var cd_a: float = (3.1 if evo else 3.8) * cd_mult
			_cooldowns[w_id] = cd_a
			var amt_a: int = (8 if evo else _axe_amount(lvl)) + bonus_amt
			var dmg_a: float = (95.0 if evo else _axe_damage(lvl)) * might
			var pierce_a: int = 999 if evo else (7 if lvl >= 7 else (5 if lvl >= 4 else 3))
			for i in range(amt_a):
				var p: WeaponProj = _acquire_proj()
				p.weapon_id = "axe"
				p.pos = player.position
				p.prev_pos = player.position
				if evo:
					p.mode = "linear"
					var angle: float = TAU * float(i) / float(amt_a)
					p.vel = Vector2.from_angle(angle) * (360.0 * speed_mult)
					p.lifetime = 2.8 * dur_mult
				else:
					p.mode = "gravity"
					var sym_off: float = float(i) - float(amt_a - 1) * 0.5
					var vx: float = (_rng.randf_range(-55.0, 55.0) + sym_off * 44.0) * speed_mult
					p.vel = Vector2(vx, -460.0 * speed_mult)
					p.accel = Vector2(0.0, 680.0 * speed_mult * speed_mult)
					p.lifetime = 2.8 * dur_mult
				p.max_life = p.lifetime
				p.damage = dmg_a
				p.radius = (20.0 if evo else 14.5) * area_mult
				p.pierce_left = pierce_a
				p.max_pierce = pierce_a
				p.spin = 9.0
				p.knockback = 180.0
				p.is_evolved = evo
				_projs.append(p)
			sfx_requested.emit("heavy_heave", 1.15 if evo else 0.95, -2.0)

		"cross":
			var target_c_idx: int = _nearest_enemy_idx(player.position, enemies, grid, 620.0)
			var dir_c: Vector2 = (enemies[target_c_idx].position - player.position).normalized() if target_c_idx != -1 else player.facing_dir
			if dir_c.length_squared() < 0.01:
				dir_c = Vector2.RIGHT
			var cd_c: float = (1.75 if evo else 2.20) * cd_mult
			_cooldowns[w_id] = cd_c
			var amt_c: int = (3 if evo else (3 if lvl >= 7 else (2 if lvl >= 4 else 1))) + bonus_amt
			var dmg_c: float = (78.0 if evo else (14.0 + float(_cross_dmg_steps(lvl)) * 10.0)) * might
			var c_spd: float = (1.5 if lvl >= 6 else (1.25 if lvl >= 3 else 1.0)) * speed_mult * (1.25 if evo else 1.0)
			var c_area: float = (1.25 if lvl >= 6 else (1.10 if lvl >= 3 else 1.0)) * area_mult * (1.30 if evo else 1.0)
			for i in range(amt_c):
				var spread: float = (float(i) - float(amt_c - 1) * 0.5) * 0.22
				var d := Vector2.from_angle(dir_c.angle() + spread)
				var p: WeaponProj = _acquire_proj()
				p.weapon_id = "cross"
				p.mode = "boomerang"
				p.pos = player.position
				p.prev_pos = player.position
				p.base_dir = d
				p.vel = d * (450.0 * c_spd)
				p.accel = -d * (350.0 * c_spd)
				p.damage = dmg_c
				p.radius = 15.0 * c_area
				p.pierce_left = 999
				p.max_pierce = 999
				p.lifetime = 3.4 * dur_mult
				p.max_life = p.lifetime
				p.spin = 11.5
				p.knockback = 135.0
				p.crit_chance = (0.35 * luck) if evo else 0.0
				p.is_evolved = evo
				_projs.append(p)
			sfx_requested.emit("blade_flick", 0.84, -3.5)

		"fire_wand":
			var f_target_idx: int = _pick_random_visible_enemy_idx(player.position, enemies, grid, 620.0, 360.0)
			if f_target_idx == -1:
				_cooldowns[w_id] = 0.15
				return
			var cd_f: float = (2.25 if evo else 2.85) * cd_mult
			_cooldowns[w_id] = cd_f
			var amt_f: int = (3 if evo else (3 if lvl >= 5 else (2 if lvl >= 3 else 1))) + bonus_amt
			var dmg_f: float = (128.0 if evo else _fire_wand_damage(lvl)) * might
			var pierce_f: int = 999 if evo else 1
			var dir_f: Vector2 = (enemies[f_target_idx].position - player.position).normalized()
			_spawn_fan_projectiles("fire_wand", player.position, dir_f, amt_f, 0.16, 320.0 * speed_mult, dmg_f, (16.5 if evo else 11.0) * area_mult, pierce_f, 3.2, evo)
			sfx_requested.emit("flame_cast", 1.12 if evo else 0.98, -2.5)

		"garlic":
			var cd_g: float = (0.74 if evo else maxf(0.88, 1.15 - 0.08 * float(int((lvl - 1) / 2.0)))) * cd_mult
			_cooldowns[w_id] = cd_g
			var rad_g: float = _garlic_radius(lvl, evo) * area_mult
			var dmg_g: float = (_garlic_damage(lvl, evo) + (_soul_eater_bonus if evo else 0.0)) * might
			_garlic_pulse_anim = 1.0
			_query_circle_indices(enemies, grid, player.position, rad_g)
			for idx in _vis_cand_indices:
				var e: EnemyScript = enemies[idx]
				if not e.alive:
					continue
				var diff: Vector2 = e.position - player.position
				var max_r: float = rad_g + e.radius
				var d_sq: float = diff.length_squared()
				if d_sq <= max_r * max_r:
					var kdir: Vector2 = (diff / sqrt(d_sq)) if d_sq > 0.001 else Vector2.RIGHT
					damage_requested.emit(idx, dmg_g, kdir * (165.0 if evo else 145.0), false, "garlic")

		"santa_water":
			var cd_sw: float = (3.4 if evo else 4.4) * cd_mult
			_cooldowns[w_id] = cd_sw
			var amt_sw: int = (4 if evo else _santa_amount(lvl)) + bonus_amt
			var dmg_sw: float = (52.0 if evo else _santa_damage(lvl)) * might
			var dur_sw: float = (3.6 if evo else _santa_duration(lvl)) * dur_mult
			var area_sw: float = (1.85 if evo else _santa_area(lvl)) * area_mult
			for _i in range(amt_sw):
				var z := GroundZone.new()
				var off := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(65.0, 220.0)
				z.pos = player.position + off
				z.drop_timer = 0.22
				z.drop_max = 0.22
				z.spawn_radius = 48.0 * area_sw
				z.radius = z.spawn_radius
				z.max_radius = z.spawn_radius * 1.60
				z.damage = dmg_sw
				z.life = dur_sw
				z.max_life = dur_sw
				z.is_evolved = evo
				_zones.append(z)

		"lightning_ring":
			var l_count: int = _fill_visible_living_candidates(player.position, enemies, grid, 600.0, 340.0)
			if l_count <= 0:
				_cooldowns[w_id] = 0.25
				return
			var cd_l: float = (2.7 if evo else 3.6) * cd_mult
			_cooldowns[w_id] = cd_l
			var amt_l: int = (5 if evo else _lightning_amount(lvl)) + bonus_amt
			var dmg_l: float = (88.0 if evo else _lightning_damage(lvl)) * might
			var area_l: float = (3.4 if evo else _lightning_area(lvl)) * area_mult
			var rad_l: float = 44.0 * area_l
			var strike_positions: Array[Vector2] = []
			for _i in range(amt_l):
				var target_idx: int = _vis_cand_indices[_rng.randi_range(0, l_count - 1)]
				strike_positions.append(enemies[target_idx].position)
			for strike_pos in strike_positions:
				_strike_lightning(strike_pos, rad_l, dmg_l, evo, enemies, grid)
				if evo:
					var pt := PendingThunder.new()
					pt.pos = strike_pos
					pt.radius = rad_l * 1.08
					pt.damage = dmg_l
					pt.delay = 0.22
					_pending_thunders.append(pt)
			sfx_requested.emit("thunder_zap", 1.12 if evo else 0.96, -3.0)

		"runetracer":
			var cd_r: float = (2.3 if evo else 2.85) * cd_mult
			_cooldowns[w_id] = cd_r
			var amt_r: int = (3 if evo else (3 if lvl >= 7 else (2 if lvl >= 4 else 1))) + bonus_amt
			var dmg_r: float = (54.0 if evo else _runetracer_damage(lvl)) * might
			var dur_r: float = (3.2 if evo else _runetracer_duration(lvl)) * dur_mult
			var spd_r: float = (1.4 if lvl >= 5 else (1.2 if lvl >= 2 else 1.0)) * speed_mult * (1.25 if evo else 1.0)
			for _i in range(amt_r):
				var d := Vector2.from_angle(_rng.randf_range(0.0, TAU))
				var p: WeaponProj = _acquire_proj()
				p.weapon_id = "runetracer"
				p.mode = "bounce"
				p.pos = player.position
				p.prev_pos = player.position
				p.vel = d * (340.0 * spd_r)
				p.damage = dmg_r
				p.radius = (15.0 if evo else 11.0) * area_mult
				p.pierce_left = 999
				p.max_pierce = 999
				p.lifetime = dur_r
				p.max_life = dur_r
				p.spin = 7.0
				p.knockback = 100.0
				p.is_evolved = evo
				p.explodes_on_bounce = evo
				_projs.append(p)
			sfx_requested.emit("shoot", 1.22, -3.2)


func _queue_pending_shot(
	w_id: String,
	delay: float,
	speed: float,
	dmg: float,
	radius: float,
	pierce: int,
	lifetime: float,
	knockback: float,
	spread_angle: float,
	evo: bool
) -> void:
	var ps := PendingShot.new()
	ps.weapon_id = w_id
	ps.delay = delay
	ps.speed = speed
	ps.dmg = dmg
	ps.radius = radius
	ps.pierce = pierce
	ps.lifetime = lifetime
	ps.knockback = knockback
	ps.spread_angle = spread_angle
	ps.is_evolved = evo
	_pending_shots.append(ps)


func _step_pending_shots(delta: float, player: PlayerScript, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	for i in range(_pending_shots.size() - 1, -1, -1):
		var ps: PendingShot = _pending_shots[i]
		ps.delay -= delta
		if ps.delay > 0.0:
			continue
		var target_idx: int = _nearest_enemy_idx(player.position, enemies, grid, 650.0)
		var dir := Vector2.RIGHT
		if target_idx != -1:
			dir = (enemies[target_idx].position - player.position).normalized()
		elif player.facing_dir.length_squared() > 0.01:
			dir = player.facing_dir.normalized()
		if absf(ps.spread_angle) > 0.001:
			dir = Vector2.from_angle(dir.angle() + ps.spread_angle)
		_spawn_single_linear(ps.weapon_id, player.position, dir, ps.speed, ps.dmg, ps.radius, ps.pierce, ps.lifetime, ps.knockback, ps.is_evolved)
		_pending_shots[i] = _pending_shots[_pending_shots.size() - 1]
		_pending_shots.pop_back()


func _step_pending_whips(delta: float, player: PlayerScript, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	for i in range(_pending_whips.size() - 1, -1, -1):
		var pws: PendingWhipSwing = _pending_whips[i]
		pws.delay -= delta
		if pws.delay > 0.0:
			continue
		_trigger_whip_slash(
			player, enemies, grid, pws.angle, pws.reach, pws.half_arc,
			pws.dmg, pws.crit_chance, pws.evo, true, pws.speed_mult, pws.dur_mult, true
		)
		_pending_whips[i] = _pending_whips[_pending_whips.size() - 1]
		_pending_whips.pop_back()


func _step_king_bible(
	delta: float,
	lvl: int,
	evo: bool,
	player: PlayerScript,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	might: float,
	cd_mult: float,
	area_mult: float,
	speed_mult: float,
	dur_mult: float,
	bonus_amt: int
) -> void:
	if evo:
		_bible_active = true
	else:
		_bible_timer -= delta
		if _bible_timer <= 0.0:
			_bible_active = not _bible_active
			_bible_timer = (3.0 * dur_mult) if _bible_active else (3.0 * cd_mult)

	var target_alpha: float = 1.0 if _bible_active else 0.0
	_bible_vis_alpha = move_toward(_bible_vis_alpha, target_alpha, delta * 5.0)
	if not _bible_active:
		return

	var spin_spd: float = (4.8 if evo else (3.5 if lvl >= 6 else (3.0 if lvl >= 3 else 2.5))) * speed_mult
	_bible_angle = fmod(_bible_angle + spin_spd * delta, TAU)

	var params: Dictionary = _get_bible_params(lvl, evo, area_mult, bonus_amt)
	var count: int = int(params["count"])
	var orbit_r: float = float(params["orbit_r"])
	var hit_r: float = float(params["hit_r"])
	var dmg_b: float = (40.0 if evo else (30.0 if lvl >= 7 else (20.0 if lvl >= 4 else 10.0))) * might

	for i in range(count):
		var theta: float = _bible_angle + (TAU * float(i) / float(count))
		var bpos: Vector2 = player.position + Vector2.from_angle(theta) * orbit_r
		_query_circle_indices(enemies, grid, bpos, hit_r)
		for idx in _vis_cand_indices:
			var e: EnemyScript = enemies[idx]
			if not e.alive or _sim_time < e.bible_immune_until:
				continue
			var max_r: float = hit_r + e.radius
			if bpos.distance_squared_to(e.position) <= max_r * max_r:
				e.bible_immune_until = _sim_time + 0.32
				var kdir: Vector2 = (e.position - player.position).normalized()
				damage_requested.emit(idx, dmg_b, kdir * 165.0, false, "king_bible")


func _get_bible_params(lvl: int, evo: bool, area_mult: float, bonus_amt: int) -> Dictionary:
	var count: int = (6 if evo else _bible_amount(lvl)) + bonus_amt
	var area_b: float = (1.65 if evo else (1.50 if lvl >= 6 else (1.25 if lvl >= 3 else 1.0))) * area_mult
	var orbit_r: float = 88.0 * area_b
	var hit_r: float = 16.0 * area_b
	return {
		"count": count,
		"area_b": area_b,
		"orbit_r": orbit_r,
		"hit_r": hit_r,
	}


func _pick_whip_hybrid_primary_angle(player: PlayerScript, enemies: Array[EnemyScript], grid: SpatialGridScript, max_range: float) -> float:
	# 1. Auto-peel immediate close threats inside 145 px (saves kiting players)
	var close_idx: int = _nearest_enemy_idx(player.position, enemies, grid, 145.0)
	if close_idx != -1:
		return (enemies[close_idx].position - player.position).angle()

	# 2. If moving forward with close space clear, slice densest forward cluster in +/-65 deg cone
	var fwd_dir: Vector2 = player.facing_dir.normalized() if player.facing_dir.length_squared() > 0.01 else Vector2.RIGHT
	if player.last_velocity.length_squared() > 4.0:
		var best_fwd_angle: float = fwd_dir.angle()
		var best_fwd_score: float = -1.0
		_query_circle_indices(enemies, grid, player.position, 340.0)
		for idx in _vis_cand_indices:
			var e: EnemyScript = enemies[idx]
			if not e.alive:
				continue
			var diff: Vector2 = e.position - player.position
			var d_sq: float = diff.length_squared()
			if d_sq < 0.01 or d_sq > 340.0 * 340.0:
				continue
			var ang: float = diff.angle()
			if absf(angle_difference(ang, fwd_dir.angle())) <= 1.13:
				var score: float = 1.0 / (0.4 + sqrt(d_sq) * 0.01)
				if score > best_fwd_score:
					best_fwd_score = score
					best_fwd_angle = ang
		if best_fwd_score > 0.0:
			return best_fwd_angle

	# 3. 360-degree nearest threat fallback
	var any_idx: int = _nearest_enemy_idx(player.position, enemies, grid, max_range)
	if any_idx != -1:
		return (enemies[any_idx].position - player.position).angle()
	return fwd_dir.angle()


func _pick_whip_secondary_angle(
	player: PlayerScript,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	primary_angle: float,
	max_range: float
) -> float:
	var best_idx: int = -1
	var best_d_sq: float = max_range * max_range
	_query_circle_indices(enemies, grid, player.position, max_range)
	for idx in _vis_cand_indices:
		var e: EnemyScript = enemies[idx]
		if not e.alive:
			continue
		var diff: Vector2 = e.position - player.position
		var d_sq: float = diff.length_squared()
		if d_sq > best_d_sq or d_sq < 0.01:
			continue
		if absf(angle_difference(diff.angle(), primary_angle)) >= 0.85:
			best_d_sq = d_sq
			best_idx = idx
	if best_idx != -1:
		return (enemies[best_idx].position - player.position).angle()
	return primary_angle + PI


func _trigger_whip_slash(
	player: PlayerScript,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	angle_rad: float,
	reach: float,
	half_arc: float,
	dmg: float,
	crit_chance: float,
	evo: bool,
	spawn_wave: bool = true,
	speed_mult: float = 1.0,
	dur_mult: float = 1.0,
	share_cast_heal: bool = false
) -> void:
	if not share_cast_heal:
		_whip_cast_heal_used = false

	var slash := SlashArc.new()
	slash.origin = player.position
	slash.angle = angle_rad
	slash.reach = minf(168.0, maxf(96.0, reach * 1.15))
	slash.half_arc = half_arc
	slash.is_evolved = evo
	slash.seed_val = _rng.randi()
	_slashes.append(slash)

	var swing_hits: Dictionary = {}
	_query_circle_indices(enemies, grid, player.position, reach + 6.0)
	for idx in _vis_cand_indices:
		var e: EnemyScript = enemies[idx]
		if not e.alive:
			continue
		var diff: Vector2 = e.position - player.position
		var d_sq: float = diff.length_squared()
		var max_r: float = reach + e.radius
		if d_sq > max_r * max_r:
			continue
		var dist: float = sqrt(d_sq)
		var ang_pad: float = atan2(e.radius, maxf(18.0, dist))
		if absf(angle_difference(diff.angle(), angle_rad)) <= half_arc + ang_pad:
			swing_hits[e.uid] = true
			var is_crit: bool = _rng.randf() < crit_chance
			var final_dmg: float = dmg * (2.0 if is_crit else 1.0)
			if evo and is_crit and not _whip_cast_heal_used:
				_whip_cast_heal_used = true
				if _sim_time >= _whip_heal_cooldown_until:
					_whip_heal_cooldown_until = _sim_time + 2.0
					heal_requested.emit(4.0)
			var kdir: Vector2 = (diff / maxf(1.0, dist))
			damage_requested.emit(idx, final_dmg, kdir * 150.0, is_crit, "whip")

	if spawn_wave:
		var dir: Vector2 = Vector2.from_angle(angle_rad)
		var spd_s: float = lerpf(1.0, speed_mult, 0.55)
		var dur_s: float = lerpf(1.0, dur_mult, 0.50)
		var wave_spd: float = (440.0 if evo else 375.0) * spd_s
		var wave_life: float = (0.62 if evo else 0.54) * dur_s
		var p: WeaponProj = _acquire_proj()
		p.weapon_id = "whip_wave"
		p.mode = "wave"
		p.pos = player.position + dir * 38.0
		p.prev_pos = p.pos
		p.base_dir = dir
		p.vel = dir * wave_spd
		p.accel = -dir * (190.0 * spd_s)
		p.damage = dmg
		p.radius = minf(60.0, (42.0 if evo else 33.0) * (reach / 94.0))
		p.pierce_left = 999
		p.max_pierce = 999
		p.lifetime = wave_life
		p.max_life = wave_life
		p.rotation = angle_rad
		p.knockback = 120.0
		p.crit_chance = crit_chance
		p.is_evolved = evo
		p.share_cast_heal = share_cast_heal
		p.hit_ids = swing_hits
		_projs.append(p)


func _spawn_single_linear(
	w_id: String,
	origin: Vector2,
	dir: Vector2,
	speed: float,
	dmg: float,
	rad: float,
	pierce: int,
	life: float,
	knockback: float,
	evo: bool
) -> void:
	var p: WeaponProj = _acquire_proj()
	p.weapon_id = w_id
	p.mode = "linear"
	p.pos = origin
	p.prev_pos = origin
	p.vel = dir * speed
	p.damage = dmg
	p.radius = rad
	p.pierce_left = pierce
	p.max_pierce = pierce
	p.lifetime = life
	p.max_life = life
	p.rotation = dir.angle()
	p.knockback = knockback
	p.is_evolved = evo
	_projs.append(p)


func _spawn_fan_projectiles(
	w_id: String,
	origin: Vector2,
	dir: Vector2,
	count: int,
	spread_rad: float,
	speed: float,
	dmg: float,
	rad: float,
	pierce: int,
	life: float,
	evo: bool
) -> void:
	var base_a: float = dir.angle()
	var start_a: float = base_a - spread_rad * float(count - 1) * 0.5
	for i in range(count):
		var d := Vector2.from_angle(start_a + spread_rad * float(i))
		_spawn_single_linear(w_id, origin, d, speed, dmg, rad, pierce, life, 135.0, evo)


func _step_projs(delta: float, player: PlayerScript, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	for i in range(_projs.size() - 1, -1, -1):
		var p: WeaponProj = _projs[i]
		p.prev_pos = p.pos
		p.vel += p.accel * delta
		p.pos += p.vel * delta
		p.rotation += p.spin * delta
		p.lifetime -= delta
		if p.bounce_cd > 0.0:
			p.bounce_cd -= delta

		if p.mode == "boomerang":
			if not p.has_reversed and p.vel.dot(p.base_dir) < 0.0:
				p.has_reversed = true
				p.hit_ids.clear()
			if p.has_reversed and p.pos.distance_squared_to(player.position) > 780.0 * 780.0:
				p.lifetime = 0.0
		elif p.mode == "bounce":
			var rel: Vector2 = p.pos - player.position
			var bounced: bool = false
			if rel.x < -610.0 and p.vel.x < 0.0:
				p.vel.x = -p.vel.x
				p.pos.x = player.position.x - 610.0
				bounced = true
			elif rel.x > 610.0 and p.vel.x > 0.0:
				p.vel.x = -p.vel.x
				p.pos.x = player.position.x + 610.0
				bounced = true
			if rel.y < -340.0 and p.vel.y < 0.0:
				p.vel.y = -p.vel.y
				p.pos.y = player.position.y - 340.0
				bounced = true
			elif rel.y > 340.0 and p.vel.y > 0.0:
				p.vel.y = -p.vel.y
				p.pos.y = player.position.y + 340.0
				bounced = true
			if bounced and p.bounce_cd <= 0.0:
				p.bounce_cd = 0.14
				p.hit_ids.clear()
				if p.explodes_on_bounce:
					var ex := QueuedExplosion.new()
					ex.pos = p.pos
					ex.damage = p.damage * 0.72
					ex.radius = 72.0
					_queued_explosions.append(ex)

		if p.lifetime <= 0.0:
			_recycle_proj(p)
			_projs[i] = _projs[_projs.size() - 1]
			_projs.pop_back()
			continue

		var pad: float = p.radius + SpatialGridScript.MAX_REGULAR_RADIUS
		var min_p := Vector2(minf(p.prev_pos.x, p.pos.x) - pad, minf(p.prev_pos.y, p.pos.y) - pad)
		var max_p := Vector2(maxf(p.prev_pos.x, p.pos.x) + pad, maxf(p.prev_pos.y, p.pos.y) + pad)
		_query_aabb_indices(enemies, grid, min_p, max_p)

		var consumed: bool = false
		var check_hit_map: bool = p.max_pierce > 1
		var is_wave: bool = p.mode == "wave"
		var wave_perp := Vector2(-p.base_dir.y, p.base_dir.x)
		var wing_off: float = p.radius * 0.56
		for e_idx in _vis_cand_indices:
			var e: EnemyScript = enemies[e_idx]
			if not e.alive:
				continue
			if check_hit_map and p.hit_ids.has(e.uid):
				continue
			var hit_ok: bool = false
			if is_wave:
				var wr: float = 13.0 + e.radius
				hit_ok = _segment_intersects_circle(p.prev_pos, p.pos, e.position, wr) \
					or _segment_intersects_circle(p.prev_pos + wave_perp * wing_off, p.pos + wave_perp * wing_off, e.position, wr) \
					or _segment_intersects_circle(p.prev_pos - wave_perp * wing_off, p.pos - wave_perp * wing_off, e.position, wr)
			else:
				hit_ok = _segment_intersects_circle(p.prev_pos, p.pos, e.position, p.radius + e.radius)
			if hit_ok:
				if check_hit_map:
					p.hit_ids[e.uid] = true
				var is_crit: bool = (p.crit_chance > 0.0) and (_rng.randf() < p.crit_chance)
				var final_dmg: float = p.damage * (2.0 if is_crit else 1.0)
				if is_wave and p.is_evolved and is_crit and not _whip_cast_heal_used:
					_whip_cast_heal_used = true
					if _sim_time >= _whip_heal_cooldown_until:
						_whip_heal_cooldown_until = _sim_time + 2.0
						heal_requested.emit(4.0)
				var kdir: Vector2 = p.vel.normalized() if p.vel.length_squared() > 1.0 else Vector2.RIGHT
				var src_w: String = "whip" if is_wave else p.weapon_id
				damage_requested.emit(e_idx, final_dmg, kdir * p.knockback, is_crit, src_w)
				if p.explodes_on_bounce:
					var ex_hit := QueuedExplosion.new()
					ex_hit.pos = p.pos
					ex_hit.damage = p.damage * 0.45
					ex_hit.radius = 72.0
					_queued_explosions.append(ex_hit)
				p.pierce_left -= 1
				if p.pierce_left <= 0:
					consumed = true
					break
		if consumed:
			_recycle_proj(p)
			_projs[i] = _projs[_projs.size() - 1]
			_projs.pop_back()


func _resolve_queued_explosions(enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	if _queued_explosions.is_empty():
		return
	for ex in _queued_explosions:
		var fl := ExplosionFlash.new()
		fl.pos = ex.pos
		fl.radius = ex.radius
		_explosions.append(fl)
		_query_circle_indices(enemies, grid, ex.pos, ex.radius)
		for idx in _vis_cand_indices:
			var e: EnemyScript = enemies[idx]
			if not e.alive:
				continue
			var max_r: float = ex.radius + e.radius
			var diff: Vector2 = e.position - ex.pos
			var d_sq: float = diff.length_squared()
			if d_sq <= max_r * max_r:
				var kdir: Vector2 = (diff / sqrt(d_sq)) if d_sq > 0.001 else Vector2.RIGHT
				damage_requested.emit(idx, ex.damage, kdir * 90.0, false, "runetracer")
	_queued_explosions.clear()


func _step_slashes(delta: float, player: PlayerScript) -> void:
	for i in range(_slashes.size() - 1, -1, -1):
		var s: SlashArc = _slashes[i]
		s.origin = player.position
		s.life -= delta
		if s.life <= 0.0:
			_slashes[i] = _slashes[_slashes.size() - 1]
			_slashes.pop_back()


func _step_zones(delta: float, player: PlayerScript, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	for i in range(_zones.size() - 1, -1, -1):
		var z: GroundZone = _zones[i]
		if z.drop_timer > 0.0:
			z.drop_timer = maxf(0.0, z.drop_timer - delta)
			continue
		z.life -= delta
		if z.life <= 0.0:
			_zones[i] = _zones[_zones.size() - 1]
			_zones.pop_back()
			continue
		if z.is_evolved:
			var to_p: Vector2 = player.position - z.pos
			if to_p.length_squared() > 4.0:
				z.pos += to_p.normalized() * 84.0 * delta
			z.radius = minf(z.max_radius, z.radius + 16.0 * delta)
		z.tick_timer -= delta
		if z.tick_timer <= 0.0:
			z.tick_timer = 0.42
			_query_circle_indices(enemies, grid, z.pos, z.radius)
			for idx in _vis_cand_indices:
				var e: EnemyScript = enemies[idx]
				if not e.alive:
					continue
				var max_r: float = z.radius + e.radius
				if e.position.distance_squared_to(z.pos) <= max_r * max_r:
					damage_requested.emit(idx, z.damage, Vector2.ZERO, false, "santa_water")


func _strike_lightning(pos: Vector2, rad: float, dmg: float, evo: bool, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	var lb := LightningBolt.new()
	lb.pos = pos
	lb.radius = rad
	lb.is_evolved = evo
	lb.jag_seed = _rng.randi()
	_lightnings.append(lb)

	_query_circle_indices(enemies, grid, pos, rad)
	for idx in _vis_cand_indices:
		var e: EnemyScript = enemies[idx]
		if not e.alive:
			continue
		var diff: Vector2 = e.position - pos
		var max_r: float = rad + e.radius
		var d_sq: float = diff.length_squared()
		if d_sq <= max_r * max_r:
			var kdir: Vector2 = (diff / sqrt(d_sq)) if d_sq > 0.001 else Vector2.RIGHT
			damage_requested.emit(idx, dmg, kdir * 90.0, false, "lightning_ring")


func _step_lightnings(delta: float, enemies: Array[EnemyScript], grid: SpatialGridScript) -> void:
	for i in range(_lightnings.size() - 1, -1, -1):
		_lightnings[i].life -= delta
		if _lightnings[i].life <= 0.0:
			_lightnings[i] = _lightnings[_lightnings.size() - 1]
			_lightnings.pop_back()

	for i in range(_pending_thunders.size() - 1, -1, -1):
		var pt: PendingThunder = _pending_thunders[i]
		pt.delay -= delta
		if pt.delay <= 0.0:
			_strike_lightning(pt.pos, pt.radius, pt.damage, true, enemies, grid)
			_pending_thunders[i] = _pending_thunders[_pending_thunders.size() - 1]
			_pending_thunders.pop_back()


func _step_explosions(delta: float) -> void:
	for i in range(_explosions.size() - 1, -1, -1):
		_explosions[i].life -= delta
		if _explosions[i].life <= 0.0:
			_explosions[i] = _explosions[_explosions.size() - 1]
			_explosions.pop_back()


func _nearest_enemy_idx(origin: Vector2, enemies: Array[EnemyScript], grid: SpatialGridScript, max_range: float) -> int:
	if grid != null:
		return grid.find_nearest_index(origin, max_range, enemies)
	var best_idx: int = -1
	var best_d_sq: float = max_range * max_range
	for i in range(enemies.size()):
		var e: EnemyScript = enemies[i]
		if not e.alive:
			continue
		var d_sq: float = origin.distance_squared_to(e.position)
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best_idx = i
	return best_idx


func _query_circle_indices(enemies: Array[EnemyScript], grid: SpatialGridScript, center: Vector2, radius: float) -> void:
	if grid != null:
		grid.query_circle(center, radius)
		_vis_cand_indices.resize(grid.result_count)
		for i in range(grid.result_count):
			_vis_cand_indices[i] = grid.result_buf[i]
		return
	var count: int = enemies.size()
	_vis_cand_indices.resize(count)
	for i in range(count):
		_vis_cand_indices[i] = i


func _query_aabb_indices(enemies: Array[EnemyScript], grid: SpatialGridScript, min_p: Vector2, max_p: Vector2) -> void:
	if grid != null:
		grid.query_aabb(min_p, max_p)
		_vis_cand_indices.resize(grid.result_count)
		for i in range(grid.result_count):
			_vis_cand_indices[i] = grid.result_buf[i]
		return
	var count: int = enemies.size()
	_vis_cand_indices.resize(count)
	for i in range(count):
		_vis_cand_indices[i] = i


func _fill_visible_living_candidates(
	origin: Vector2,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	hx: float,
	hy: float
) -> int:
	if grid != null:
		grid.query_aabb(origin - Vector2(hx, hy), origin + Vector2(hx, hy))
		var out_c: int = 0
		if _vis_cand_indices.size() < grid.result_count:
			_vis_cand_indices.resize(grid.result_count)
		for i in range(grid.result_count):
			var idx: int = grid.result_buf[i]
			var e: EnemyScript = enemies[idx]
			if e.alive and absf(e.position.x - origin.x) <= hx and absf(e.position.y - origin.y) <= hy:
				_vis_cand_indices[out_c] = idx
				out_c += 1
		return out_c

	if _vis_cand_indices.size() < enemies.size():
		_vis_cand_indices.resize(enemies.size())
	var n: int = 0
	for i in range(enemies.size()):
		var e: EnemyScript = enemies[i]
		if e.alive and absf(e.position.x - origin.x) <= hx and absf(e.position.y - origin.y) <= hy:
			_vis_cand_indices[n] = i
			n += 1
	return n


func _pick_random_visible_enemy_idx(
	origin: Vector2,
	enemies: Array[EnemyScript],
	grid: SpatialGridScript,
	hx: float,
	hy: float
) -> int:
	var vis_c: int = _fill_visible_living_candidates(origin, enemies, grid, hx, hy)
	if vis_c > 0:
		return _vis_cand_indices[_rng.randi_range(0, vis_c - 1)]
	return _nearest_enemy_idx(origin, enemies, grid, 1200.0)


func _segment_intersects_circle(a: Vector2, b: Vector2, center: Vector2, r: float) -> bool:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 0.0001:
		return a.distance_squared_to(center) <= r * r
	var t: float = clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
	var closest: Vector2 = a + ab * t
	return closest.distance_squared_to(center) <= r * r


func _draw_ground_fx() -> void:
	if ground_canvas == null or _player_ref == null:
		return
	var cam_pos: Vector2 = _player_ref.position
	var cull_hx: float = 840.0
	var cull_hy: float = 540.0

	# 1. Garlic / Soul Eater ground aura
	var glvl: int = int(_player_ref.weapons.get("garlic", 0))
	if glvl > 0:
		var gevo: bool = bool(_player_ref.evolved_weapons.get("garlic", false))
		var grad: float = _garlic_radius(glvl, gevo) * _player_ref.get_area_mult()
		var gcol := Color(0.95, 0.72, 0.28) if gevo else Color(0.55, 0.85, 0.98)
		var g_alpha: float = 0.14 + _garlic_pulse_anim * 0.22
		ground_canvas.draw_circle(cam_pos, grad, Color(gcol.r, gcol.g, gcol.b, g_alpha * 0.26))
		ground_canvas.draw_arc(cam_pos, grad, 0.0, TAU, 28, Color(gcol.r, gcol.g, gcol.b, g_alpha + 0.16), 1.8)
		if _garlic_pulse_anim > 0.02:
			var wave_r: float = grad * (1.0 - _garlic_pulse_anim * 0.22)
			ground_canvas.draw_arc(cam_pos, wave_r, 0.0, TAU, 22, Color(gcol.r, gcol.g, gcol.b, _garlic_pulse_anim * 0.40), 2.2)
		for seg in range(6):
			var a0: float = _garlic_rune_angle + (TAU * float(seg) / 6.0)
			ground_canvas.draw_arc(cam_pos, grad * 0.68, a0, a0 + 0.42, 4, Color(gcol.r, gcol.g, gcol.b, 0.24), 1.4)

	# 2. Santa Water / La Borra ground puddles
	for z in _zones:
		if z.drop_timer > 0.0:
			continue
		if absf(z.pos.x - cam_pos.x) > cull_hx + z.radius or absf(z.pos.y - cam_pos.y) > cull_hy + z.radius:
			continue
		var alpha: float = clampf(z.life / maxf(0.01, z.max_life), 0.0, 1.0)
		var fade_in: float = clampf((z.max_life - z.life) * 6.0, 0.25, 1.0)
		var a_fin: float = minf(alpha, fade_in)
		var zcol := Color(1.0, 0.78, 0.28) if z.is_evolved else Color(0.28, 0.78, 0.98)
		ground_canvas.draw_circle(z.pos, z.radius, Color(zcol.r, zcol.g, zcol.b, 0.18 * a_fin))
		ground_canvas.draw_arc(z.pos, z.radius, 0.0, TAU, 22, Color(zcol.r, zcol.g, zcol.b, 0.54 * a_fin), 2.0)
		var ripple_r: float = z.radius * (0.35 + fmod((z.max_life - z.life) * 1.4, 0.55))
		ground_canvas.draw_arc(z.pos, ripple_r, 0.0, TAU, 14, Color(zcol.r, zcol.g, zcol.b, 0.30 * a_fin), 1.4)


func _draw() -> void:
	var has_cam: bool = _player_ref != null
	var cam_pos: Vector2 = _player_ref.position if has_cam else Vector2.ZERO
	var cull_hx: float = 840.0
	var cull_hy: float = 560.0
	var xform_dirty: bool = false

	# 1. Falling Santa Water flask droplets
	for z in _zones:
		if z.drop_timer > 0.0:
			if has_cam and (absf(z.pos.x - cam_pos.x) > cull_hx or absf(z.pos.y - cam_pos.y) > cull_hy):
				continue
			var t_d: float = clampf(z.drop_timer / maxf(0.01, z.drop_max), 0.0, 1.0)
			var dcol := Color(1.0, 0.80, 0.30) if z.is_evolved else Color(0.36, 0.86, 1.0)
			var drop_pos: Vector2 = z.pos + Vector2(0.0, -t_d * 180.0)
			draw_arc(z.pos, z.spawn_radius * (1.0 - t_d * 0.4), 0.0, TAU, 14, Color(dcol.r, dcol.g, dcol.b, 0.22), 1.2)
			draw_line(drop_pos, drop_pos + Vector2(0.0, -14.0), Color(dcol.r, dcol.g, dcol.b, 0.45), 2.2)
			draw_circle(drop_pos, 5.5, dcol)
			draw_circle(drop_pos, 2.5, Color.WHITE)

	# 2. King Bible / Unholy Vespers orbiting grimoires (translucent covers + damped visual scaling)
	if has_cam and _bible_vis_alpha > 0.02 and int(_player_ref.weapons.get("king_bible", 0)) > 0:
		var blvl: int = int(_player_ref.weapons.get("king_bible", 0))
		var bevo: bool = bool(_player_ref.evolved_weapons.get("king_bible", false))
		var params: Dictionary = _get_bible_params(blvl, bevo, _player_ref.get_area_mult(), _player_ref.get_bonus_amount())
		var bcount: int = int(params["count"])
		var barea: float = float(params["area_b"])
		var orbit_r: float = float(params["orbit_r"])
		var vis_barea: float = lerpf(1.0, barea, 0.52)
		var bcover := Color(0.28, 0.05, 0.14, 0.72 * _bible_vis_alpha) if bevo else Color(0.08, 0.18, 0.34, 0.68 * _bible_vis_alpha)
		var bedge := Color(1.0, 0.74, 0.24, 0.92 * _bible_vis_alpha) if bevo else Color(0.32, 0.84, 1.0, 0.90 * _bible_vis_alpha)
		var bpage := Color(0.95, 0.90, 0.78, 0.45 * _bible_vis_alpha)
		draw_arc(cam_pos, orbit_r, 0.0, TAU, 32, Color(bedge.r, bedge.g, bedge.b, 0.08 * _bible_vis_alpha), 1.1)
		var sz := Vector2(20.0, 25.0) * (vis_barea * (0.72 + 0.28 * _bible_vis_alpha))
		var r_rect := Rect2(-sz * 0.5, sz)
		for i in range(bcount):
			var theta: float = _bible_angle + (TAU * float(i) / float(bcount))
			var bpos: Vector2 = cam_pos + Vector2.from_angle(theta) * orbit_r
			draw_set_transform(bpos, theta + PI * 0.5, Vector2.ONE)
			xform_dirty = true
			draw_rect(r_rect, bcover)
			draw_rect(r_rect, bedge, false, 1.7)
			draw_line(Vector2(-sz.x * 0.22, -sz.y * 0.40), Vector2(-sz.x * 0.22, sz.y * 0.40), bpage, 1.3)
			draw_line(Vector2(sz.x * 0.10, -sz.y * 0.20), Vector2(sz.x * 0.10, sz.y * 0.20), bedge, 1.2)
			draw_line(Vector2(-sz.x * 0.04, -sz.y * 0.05), Vector2(sz.x * 0.24, -sz.y * 0.05), bedge, 1.2)
		if xform_dirty:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			xform_dirty = false

	# 3. Feathered translucent Whip / Bloody Tear close crescent lashes
	var segs: int = 18
	var rib_size: int = (segs + 1) * 2
	if _slash_rib.size() != rib_size:
		_slash_rib.resize(rib_size)
		_slash_cols.resize(rib_size)
	for s in _slashes:
		if has_cam and (absf(s.origin.x - cam_pos.x) > cull_hx + s.reach or absf(s.origin.y - cam_pos.y) > cull_hy + s.reach):
			continue
		var t_s: float = clampf(s.life / maxf(0.01, s.max_life), 0.0, 1.0)
		var ease_t: float = t_s * t_s
		var prog: float = 1.0 - t_s
		var sweep_r: float = s.reach * (0.86 + 0.14 * prog)
		var max_thick: float = (23.0 if s.is_evolved else 16.5) * (0.65 + 0.35 * t_s)
		var start_a: float = s.angle - s.half_arc
		var end_a: float = s.angle + s.half_arc
		var outer_col := Color(0.95, 0.14, 0.28, 0.38 * ease_t) if s.is_evolved else Color(0.44, 0.90, 1.0, 0.34 * ease_t)
		var inner_col := Color(outer_col.r, outer_col.g, outer_col.b, 0.0)
		var rim_col := Color(1.0, 0.80, 0.32, 0.88 * ease_t) if s.is_evolved else Color(0.92, 0.98, 1.0, 0.86 * ease_t)
		var wake_col := Color(0.98, 0.28, 0.38, 0.24 * t_s) if s.is_evolved else Color(0.50, 0.88, 1.0, 0.20 * t_s)
		for k in range(segs + 1):
			var u: float = float(k) / float(segs)
			var a: float = lerpf(start_a, end_a, u)
			var n_dir: Vector2 = Vector2.from_angle(a)
			var taper: float = pow(maxf(0.0, sin(u * PI)), 0.78)
			var serr: float = sin(u * PI * 7.0) * 2.2 * ease_t if s.is_evolved else 0.0
			var r_out: float = sweep_r + serr * taper
			var thickness: float = maxf(1.5, max_thick * taper)
			var r_in: float = maxf(4.0, r_out - thickness)
			var back_idx: int = rib_size - 1 - k
			_slash_rib[k] = s.origin + n_dir * r_out
			_slash_cols[k] = outer_col
			_slash_rib[back_idx] = s.origin + n_dir * r_in
			_slash_cols[back_idx] = inner_col
		draw_polygon(_slash_rib, _slash_cols)
		draw_arc(s.origin, sweep_r - max_thick * 0.45, start_a + 0.12, end_a - 0.12, 10, wake_col, 1.2)
		draw_arc(s.origin, sweep_r, start_a, end_a, segs, rim_col, 2.0 * ease_t + 0.8)
		for m in range(3):
			var mu: float = 0.25 + 0.25 * float(m) + float((s.seed_val >> (m * 4)) & 7) * 0.015
			var ma: float = lerpf(start_a, end_a, clampf(mu, 0.08, 0.92))
			var mr: float = sweep_r + (4.0 + float(m) * 3.5) * prog
			draw_circle(s.origin + Vector2.from_angle(ma) * mr, 1.6 * ease_t + 0.4, rim_col)

	# 4. Projectiles (pre-baked transforms + reusable scratch buffers -> zero per-proj array allocation!)
	var wsegs: int = 10
	var wrib_size: int = (wsegs + 1) * 2
	if _whip_rib.size() != wrib_size:
		_whip_rib.resize(wrib_size)
		_whip_cols.resize(wrib_size)
	for p in _projs:
		if has_cam and (absf(p.pos.x - cam_pos.x) > cull_hx or absf(p.pos.y - cam_pos.y) > cull_hy):
			continue
		var fade_alpha: float = clampf(p.lifetime / 0.22, 0.0, 1.0) if p.lifetime < 0.22 else 1.0
		var pcol := Color(1.0, 0.80, 0.26, fade_alpha) if p.is_evolved else Color(0.45, 0.90, 1.0, fade_alpha)
		match p.weapon_id:
			"whip_wave":
				var wt_a: float = clampf(p.lifetime / maxf(0.05, p.max_life), 0.0, 1.0)
				var wr: float = p.radius * 1.15
				var w_thick: float = (14.5 if p.is_evolved else 10.5) * (0.72 + 0.28 * wt_a)
				var w_fill := Color(0.95, 0.16, 0.28, 0.36 * fade_alpha) if p.is_evolved else Color(0.42, 0.90, 1.0, 0.32 * fade_alpha)
				var w_clear := Color(w_fill.r, w_fill.g, w_fill.b, 0.0)
				var w_rim := Color(1.0, 0.80, 0.34, 0.88 * fade_alpha) if p.is_evolved else Color(0.92, 0.98, 1.0, 0.84 * fade_alpha)
				var w_wake := Color(0.98, 0.28, 0.36, 0.28 * fade_alpha) if p.is_evolved else Color(0.45, 0.88, 1.0, 0.24 * fade_alpha)
				var wcenter := Vector2(-p.radius * 0.92, 0.0)
				for k in range(wsegs + 1):
					var u: float = float(k) / float(wsegs)
					var a: float = lerpf(-0.72, 0.72, u)
					var n_dir: Vector2 = Vector2.from_angle(a)
					var taper: float = pow(maxf(0.0, sin(u * PI)), 0.82)
					var r_in: float = maxf(2.0, wr - maxf(1.5, w_thick * taper))
					var bidx: int = wrib_size - 1 - k
					_whip_rib[k] = wcenter + n_dir * wr
					_whip_cols[k] = w_fill
					_whip_rib[bidx] = wcenter + n_dir * r_in
					_whip_cols[bidx] = w_clear
				draw_set_transform(p.pos, p.rotation, Vector2.ONE)
				xform_dirty = true
				draw_polygon(_whip_rib, _whip_cols)
				draw_arc(wcenter, wr - w_thick * 0.55, -0.58, 0.58, 6, w_wake, 1.2)
				draw_arc(wcenter, wr, -0.72, 0.72, wsegs, w_rim, 2.2 * wt_a + 0.9)
			"magic_wand":
				var d_mw: Vector2 = p.vel.normalized() if p.vel.length_squared() > 1.0 else Vector2.RIGHT
				draw_set_transform(p.pos, d_mw.angle(), Vector2(p.radius, p.radius))
				draw_colored_polygon(_wand_tail_pts, Color(pcol.r, pcol.g, pcol.b, 0.30 * fade_alpha))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				xform_dirty = false
				draw_circle(p.pos, p.radius * 0.92, Color(pcol.r, pcol.g, pcol.b, 0.78 * fade_alpha))
				draw_circle(p.pos, p.radius * 0.44, Color(1.0, 1.0, 1.0, 0.94 * fade_alpha))
			"knife":
				var kn_col := Color(1.0, 0.84, 0.34, 0.86 * fade_alpha) if p.is_evolved else Color(0.92, 0.97, 1.0, 0.84 * fade_alpha)
				draw_set_transform(p.pos, p.vel.angle(), Vector2(p.radius, p.radius))
				xform_dirty = true
				draw_line(Vector2(-2.2, 0.0), Vector2(-0.4, 0.0), Color(pcol.r, pcol.g, pcol.b, 0.30 * fade_alpha), 0.30)
				draw_colored_polygon(_knife_blade_pts, kn_col)
				draw_colored_polygon(_knife_guard_pts, Color(0.96, 0.72, 0.24, 0.85 * fade_alpha))
				draw_line(Vector2(-0.45, 0.0), Vector2(1.75, 0.0), Color(1.0, 1.0, 1.0, 0.75 * fade_alpha), 0.16)
			"fire_wand":
				var fcol := Color(1.0, 0.30, 0.10, 0.84 * fade_alpha) if p.is_evolved else Color(1.0, 0.46, 0.14, 0.82 * fade_alpha)
				var fhalo := Color(1.0, 0.16, 0.06, 0.20 * fade_alpha) if p.is_evolved else Color(1.0, 0.32, 0.10, 0.18 * fade_alpha)
				var d_fw: Vector2 = p.vel.normalized() if p.vel.length_squared() > 1.0 else Vector2.RIGHT
				draw_set_transform(p.pos, d_fw.angle(), Vector2(p.radius, p.radius))
				draw_colored_polygon(_comet_tail_pts, Color(1.0, 0.24, 0.08, 0.34 * fade_alpha))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				xform_dirty = false
				draw_circle(p.pos, p.radius * 1.24, fhalo)
				draw_circle(p.pos, p.radius * 0.94, fcol)
				draw_circle(p.pos + d_fw * (p.radius * 0.22), p.radius * 0.44, Color(1.0, 0.90, 0.56, 0.92 * fade_alpha))
			"axe":
				var ax_scl: float = lerpf(p.radius, minf(p.radius, 22.0), 0.35)
				draw_set_transform(p.pos, p.rotation, Vector2(ax_scl, ax_scl))
				xform_dirty = true
				draw_line(Vector2(0.0, -0.82), Vector2(0.0, 0.82), Color(0.24, 0.28, 0.36, 0.68 * fade_alpha), 0.13)
				if p.is_evolved:
					draw_colored_polygon(_scythe_blade_pts, Color(0.94, 0.22, 0.32, 0.78 * fade_alpha))
					draw_arc(Vector2.ZERO, 0.95, -0.9, 1.2, 6, Color(1.0, 0.86, 0.40, 0.94 * fade_alpha), 0.14)
				else:
					draw_colored_polygon(_axe_blade_pts, Color(0.38, 0.86, 1.0, 0.78 * fade_alpha))
					draw_line(Vector2(0.98, -0.45), Vector2(0.98, 0.45), Color(0.94, 0.98, 1.0, 0.92 * fade_alpha), 0.14)
				draw_arc(Vector2.ZERO, 1.06, -0.5, 0.5, 5, Color(pcol.r, pcol.g, pcol.b, 0.24 * fade_alpha), 0.10)
			"cross":
				var cscl: float = clampf(p.radius, 10.0, 30.0) * (0.78 + 0.22 * fade_alpha)
				draw_set_transform(p.pos, p.rotation, Vector2(cscl, cscl))
				xform_dirty = true
				if p.is_evolved:
					draw_colored_polygon(_heaven_sword_pts, Color(1.0, 0.84, 0.34, 0.78 * fade_alpha))
					draw_line(Vector2(0.0, -0.96), Vector2(0.0, 0.84), Color(1.0, 0.98, 0.90, 0.90 * fade_alpha), 0.12)
					draw_line(Vector2(-0.78, -0.10), Vector2(0.78, -0.10), Color(1.0, 0.95, 0.80, 0.72 * fade_alpha), 0.10)
					draw_arc(Vector2.ZERO, 0.92, 0.0, TAU, 14, Color(1.0, 0.88, 0.45, 0.24 * fade_alpha), 0.09)
				else:
					draw_colored_polygon(_cross_star_pts, Color(0.45, 0.90, 1.0, 0.78 * fade_alpha))
					draw_circle(Vector2.ZERO, 0.28, Color(1.0, 1.0, 1.0, 0.92 * fade_alpha))
			"runetracer":
				if xform_dirty:
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var rfill := Color(0.95, 0.54, 0.16, 0.40 * fade_alpha) if p.is_evolved else Color(0.28, 0.80, 1.0, 0.38 * fade_alpha)
				var rrim := Color(1.0, 0.86, 0.36, 0.94 * fade_alpha) if p.is_evolved else Color(0.74, 0.96, 1.0, 0.94 * fade_alpha)
				var rdir: Vector2 = p.vel.normalized() if p.vel.length_squared() > 1.0 else Vector2.RIGHT
				draw_line(p.pos - rdir * 26.0, p.pos, Color(rrim.r, rrim.g, rrim.b, 0.26 * fade_alpha), p.radius * 0.42)
				draw_set_transform(p.pos, p.rotation, Vector2(p.radius, p.radius))
				xform_dirty = true
				draw_colored_polygon(_rune_poly_pts, rfill)
				draw_polyline(_rune_outline_pts, rrim, 0.15)
				draw_line(Vector2(-0.85, 0.0), Vector2(0.85, 0.0), Color(1.0, 1.0, 1.0, 0.70 * fade_alpha), 0.10)

	if xform_dirty:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 5. Thunder Loop pre-strike rings
	for pt in _pending_thunders:
		if has_cam and (absf(pt.pos.x - cam_pos.x) > cull_hx or absf(pt.pos.y - cam_pos.y) > cull_hy):
			continue
		var ring_a: float = clampf(1.0 - pt.delay / 0.22, 0.2, 1.0)
		draw_arc(pt.pos, pt.radius, 0.0, TAU, 16, Color(1.0, 0.86, 0.36, 0.42 * ring_a), 1.3)

	# 6. Lightning strikes (delicate translucent ground ring + crisp high-contrast forked bolt)
	for lb in _lightnings:
		if has_cam and (absf(lb.pos.x - cam_pos.x) > cull_hx or absf(lb.pos.y - cam_pos.y) > cull_hy + 260.0):
			continue
		var a_l: float = clampf(lb.life / lb.max_life, 0.0, 1.0)
		var lcol := Color(1.0, 0.84, 0.34, a_l) if lb.is_evolved else Color(0.55, 0.92, 1.0, a_l)
		draw_circle(lb.pos, lb.radius, Color(lcol.r, lcol.g, lcol.b, 0.07 * a_l))
		draw_arc(lb.pos, lb.radius, 0.0, TAU, 16, Color(lcol.r, lcol.g, lcol.b, 0.64 * a_l), 1.5)
		var top_pt := lb.pos + Vector2(float((lb.jag_seed % 30) - 15), -260.0)
		var mid1 := lb.pos + Vector2(float(((lb.jag_seed >> 3) % 36) - 18), -150.0)
		var mid2 := lb.pos + Vector2(float(((lb.jag_seed >> 6) % 36) - 18), -65.0)
		var branch := mid1 + Vector2(float(((lb.jag_seed >> 9) % 44) - 22), 55.0)
		_bolt_pts[0] = top_pt
		_bolt_pts[1] = mid1
		_bolt_pts[2] = mid2
		_bolt_pts[3] = lb.pos
		draw_polyline(_bolt_pts, Color(lcol.r, lcol.g, lcol.b, 0.52 * a_l), 3.4 * a_l + 0.8)
		draw_polyline(_bolt_pts, Color(1.0, 0.98, 0.95, 0.94 * a_l), 1.4 * a_l + 0.4)
		draw_line(mid1, branch, Color(lcol.r, lcol.g, lcol.b, 0.56 * a_l), 1.5 * a_l)

	# 7. Rune explosions (NO FUTURE translucent shockwave)
	for ex in _explosions:
		if has_cam and (absf(ex.pos.x - cam_pos.x) > cull_hx + ex.radius or absf(ex.pos.y - cam_pos.y) > cull_hy + ex.radius):
			continue
		var ae: float = clampf(ex.life / ex.max_life, 0.0, 1.0)
		var rad_e: float = ex.radius * (1.22 - ae * 0.45)
		draw_circle(ex.pos, rad_e * 0.85, Color(1.0, 0.62, 0.20, 0.10 * ae))
		draw_arc(ex.pos, rad_e * 0.58, 0.0, TAU, 14, Color(1.0, 0.88, 0.46, 0.34 * ae), 1.2)
		draw_arc(ex.pos, rad_e, 0.0, TAU, 16, Color(1.0, 0.78, 0.30, 0.78 * ae), 2.2)


# Exact per-level lookup helpers
func _wand_amount(lvl: int) -> int:
	return 4 if lvl >= 6 else (3 if lvl >= 4 else (2 if lvl >= 2 else 1))

func _wand_damage(lvl: int) -> float:
	return 30.0 if lvl >= 8 else (20.0 if lvl >= 5 else 10.0)

func _knife_amount(lvl: int) -> int:
	if lvl >= 8: return 6
	if lvl >= 6: return 5
	if lvl >= 4: return 4
	if lvl >= 3: return 3
	if lvl >= 2: return 2
	return 1

func _knife_damage(lvl: int) -> float:
	return 16.5 if lvl >= 7 else (11.5 if lvl >= 3 else 6.5)

func _axe_amount(lvl: int) -> int:
	return 3 if lvl >= 5 else (2 if lvl >= 2 else 1)

func _axe_damage(lvl: int) -> float:
	if lvl >= 8: return 80.0
	if lvl >= 6: return 60.0
	if lvl >= 3: return 40.0
	return 20.0

func _cross_dmg_steps(lvl: int) -> int:
	var s: int = 0
	if lvl >= 2: s += 1
	if lvl >= 5: s += 1
	if lvl >= 8: s += 1
	return s

func _bible_amount(lvl: int) -> int:
	if lvl >= 8: return 4
	if lvl >= 5: return 3
	if lvl >= 2: return 2
	return 1

func _fire_wand_damage(lvl: int) -> float:
	if lvl >= 8: return 90.0
	if lvl >= 7: return 75.0
	if lvl >= 6: return 60.0
	if lvl >= 4: return 45.0
	if lvl >= 2: return 30.0
	return 20.0

func _garlic_radius(lvl: int, evo: bool) -> float:
	if evo: return 145.0
	var mult: float = 1.0
	if lvl >= 2: mult += 0.40
	if lvl >= 4: mult += 0.20
	if lvl >= 6: mult += 0.20
	if lvl >= 8: mult += 0.20
	return 72.0 * mult

func _garlic_damage(lvl: int, evo: bool) -> float:
	if evo: return 24.0
	var dmg: float = 5.0
	if lvl >= 2: dmg += 2.0
	if lvl >= 3: dmg += 1.0
	if lvl >= 4: dmg += 2.0
	if lvl >= 5: dmg += 1.0
	if lvl >= 6: dmg += 2.0
	if lvl >= 7: dmg += 1.0
	if lvl >= 8: dmg += 2.0
	return dmg

func _santa_amount(lvl: int) -> int:
	if lvl >= 6: return 4
	if lvl >= 4: return 3
	if lvl >= 2: return 2
	return 1

func _santa_damage(lvl: int) -> float:
	if lvl >= 7: return 40.0
	if lvl >= 5: return 30.0
	if lvl >= 3: return 20.0
	return 10.0

func _santa_duration(lvl: int) -> float:
	var d: float = 2.0
	if lvl >= 3: d += 0.5
	if lvl >= 5: d += 0.3
	if lvl >= 7: d += 0.3
	return d

func _santa_area(lvl: int) -> float:
	var a: float = 1.0
	if lvl >= 2: a += 0.20
	if lvl >= 4: a += 0.20
	if lvl >= 6: a += 0.20
	if lvl >= 8: a += 0.20
	return a

func _lightning_amount(lvl: int) -> int:
	if lvl >= 8: return 5
	if lvl >= 6: return 4
	if lvl >= 4: return 3
	if lvl >= 2: return 2
	return 1

func _lightning_damage(lvl: int) -> float:
	if lvl >= 7: return 60.0
	if lvl >= 5: return 44.0
	if lvl >= 3: return 32.0
	return 20.0

func _lightning_area(lvl: int) -> float:
	var a: float = 1.0
	if lvl >= 3: a += 1.0
	if lvl >= 5: a += 0.5
	if lvl >= 7: a += 0.5
	return a

func _runetracer_damage(lvl: int) -> float:
	var d: float = 10.0
	if lvl >= 2: d += 5.0
	if lvl >= 3: d += 5.0
	if lvl >= 5: d += 5.0
	if lvl >= 6: d += 5.0
	return d

func _runetracer_duration(lvl: int) -> float:
	var dur: float = 2.25
	if lvl >= 3: dur += 0.3
	if lvl >= 6: dur += 0.3
	if lvl >= 8: dur += 0.5
	return dur
