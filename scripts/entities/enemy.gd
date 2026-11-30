extends RefCounted

const GameBalance = preload("res://scripts/core/game_balance.gd")

## Lightweight pooled enemy data record (zero Node2D / SceneTree overhead).

var uid: int = 0
var alive: bool = true
var position: Vector2 = Vector2.ZERO

var kind: int = GameBalance.EnemyKind.BAT
var display_name: String = "Bat"
var max_hp: float = 2.0
var hp: float = 2.0
var move_speed: float = 108.0
var contact_damage: float = 5.0
var radius: float = 10.0
var xp_value: int = 1
var knockback_resist: float = 0.0
var ignores_separation: bool = false
var base_color: Color = Color(0.84, 0.24, 0.30)
var accent_color: Color = Color(1.0, 0.68, 0.68)
var border_color: Color = Color(0.24, 0.06, 0.09)
var is_boss: bool = false

var can_drop_chest: bool = false
var chest_can_evolve: bool = false

var knockback_vel: Vector2 = Vector2.ZERO
var hit_flash_timer: float = 0.0
var anim_phase: float = 0.0
var facing_angle: float = 0.0

# Monotonic timestamp cooldown for multi-hit periodic sources (e.g., King Bible)
var bible_immune_until: float = -10.0

# Hellhound dash state
var _dash_cooldown: float = 2.8
var _dash_telegraph: float = 0.0
var _dash_active: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT

# Blood Acolyte caster state
var _cast_cooldown: float = 2.8
var _cast_telegraph: float = 0.0
var _cast_dir: Vector2 = Vector2.RIGHT

# Dread Sovereign final boss state
var _boss_action_timer: float = 3.2
var _boss_pattern_index: int = 0
var _boss_charge_telegraph: float = 0.0
var _boss_charge_active: float = 0.0
var _boss_charge_dir: Vector2 = Vector2.RIGHT
var _boss_slam_telegraph: float = 0.0
var _boss_slam_radius: float = 148.0
var _boss_phase2: bool = false

# Pending special actions consumed by CombatArena after _step_enemies
var has_pending_events: bool = false
var pending_orb_specs: Array[Dictionary] = []
var pending_summon_phase2: int = -1 # -1 none, 0 phase1, 1 phase2
var pending_slam_dmg: float = 0.0


func setup(
	p_uid: int,
	p_kind: int,
	spawn_pos: Vector2,
	hp_mult: float,
	speed_mult: float,
	dmg_mult: float,
	player_level: int,
	xp_bonus: int,
	rng: RandomNumberGenerator
) -> void:
	uid = p_uid
	alive = true
	position = spawn_pos
	kind = p_kind

	var arch: GameBalance.EnemyArchetype = GameBalance.get_archetype(p_kind)
	display_name = arch.display_name

	if p_kind == GameBalance.EnemyKind.BOSS_ELITE:
		max_hp = arch.base_hp * float(maxi(5, player_level)) * hp_mult
	elif p_kind == GameBalance.EnemyKind.DREAD_SOVEREIGN:
		max_hp = 10500.0 + 360.0 * float(maxi(1, player_level))
	elif p_kind == GameBalance.EnemyKind.REAPER:
		max_hp = arch.base_hp * float(maxi(1, player_level))
	else:
		max_hp = arch.base_hp * hp_mult

	hp = max_hp
	move_speed = arch.base_speed * speed_mult
	contact_damage = arch.contact_damage * dmg_mult
	radius = arch.radius
	xp_value = arch.xp_value + (xp_bonus if not arch.is_boss else 0)
	knockback_resist = arch.knockback_resist
	ignores_separation = arch.ignores_separation
	base_color = arch.color
	accent_color = arch.accent_color
	border_color = arch.border_color
	is_boss = arch.is_boss

	can_drop_chest = false
	chest_can_evolve = false
	knockback_vel = Vector2.ZERO
	hit_flash_timer = 0.0
	anim_phase = rng.randf_range(0.0, TAU)
	facing_angle = 0.0
	bible_immune_until = -10.0

	_dash_cooldown = rng.randf_range(1.8, 3.2)
	_dash_telegraph = 0.0
	_dash_active = 0.0
	_dash_dir = Vector2.RIGHT

	_cast_cooldown = rng.randf_range(1.6, 3.0)
	_cast_telegraph = 0.0
	_cast_dir = Vector2.RIGHT

	_boss_action_timer = 2.6
	_boss_pattern_index = 0
	_boss_charge_telegraph = 0.0
	_boss_charge_active = 0.0
	_boss_charge_dir = Vector2.RIGHT
	_boss_slam_telegraph = 0.0
	_boss_phase2 = false

	has_pending_events = false
	if not pending_orb_specs.is_empty():
		pending_orb_specs.clear()
	pending_summon_phase2 = -1
	pending_slam_dmg = 0.0


func has_active_telegraph() -> bool:
	return _dash_telegraph > 0.0 or _cast_telegraph > 0.0 or _boss_charge_telegraph > 0.0 or _boss_slam_telegraph > 0.0


func step_enemy(delta: float, player_pos: Vector2, separation_force: Vector2) -> void:
	anim_phase += delta * 6.5
	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(0.0, hit_flash_timer - delta)

	var to_player: Vector2 = player_pos - position
	var dist_sq: float = to_player.length_squared()
	var dist: float = sqrt(dist_sq) if dist_sq > 0.000001 else 0.0
	var dir: Vector2 = (to_player / dist) if dist > 0.001 else Vector2.RIGHT

	var effective_speed: float = move_speed
	var desired_dir: Vector2 = dir

	if kind == GameBalance.EnemyKind.HELLHOUND:
		if _dash_active > 0.0:
			_dash_active = maxf(0.0, _dash_active - delta)
			desired_dir = _dash_dir
			effective_speed = move_speed * 2.15
		elif _dash_telegraph > 0.0:
			_dash_telegraph = maxf(0.0, _dash_telegraph - delta)
			effective_speed = move_speed * 0.12
			if _dash_telegraph <= 0.0:
				_dash_active = 0.36
		else:
			_dash_cooldown -= delta
			if _dash_cooldown <= 0.0 and dist < 270.0:
				_dash_telegraph = 0.42
				_dash_cooldown = 3.0
				_dash_dir = dir

	elif kind == GameBalance.EnemyKind.BLOOD_ACOLYTE:
		if _cast_telegraph > 0.0:
			_cast_telegraph = maxf(0.0, _cast_telegraph - delta)
			desired_dir = _cast_dir
			effective_speed = move_speed * 0.12
			if _cast_telegraph <= 0.0:
				has_pending_events = true
				pending_orb_specs.append({
					"pos": position + _cast_dir * (radius + 6.0),
					"dir": _cast_dir,
					"speed": 162.0,
					"dmg": contact_damage,
					"rad": 7.5,
					"boss": false,
				})
		else:
			_cast_cooldown -= delta
			if dist < 210.0:
				effective_speed = move_speed * 0.35
			if _cast_cooldown <= 0.0 and dist >= 110.0 and dist <= 430.0:
				_cast_telegraph = 0.65
				_cast_cooldown = 3.85
				_cast_dir = dir

	elif kind == GameBalance.EnemyKind.DREAD_SOVEREIGN:
		if not _boss_phase2 and hp <= max_hp * 0.55:
			_boss_phase2 = true
			has_pending_events = true
			pending_summon_phase2 = 1

		if _boss_charge_active > 0.0:
			_boss_charge_active = maxf(0.0, _boss_charge_active - delta)
			desired_dir = _boss_charge_dir
			effective_speed = 355.0
		elif _boss_charge_telegraph > 0.0:
			_boss_charge_telegraph = maxf(0.0, _boss_charge_telegraph - delta)
			effective_speed = 12.0
			if _boss_charge_telegraph <= 0.0:
				_boss_charge_active = 0.68
		elif _boss_slam_telegraph > 0.0:
			_boss_slam_telegraph = maxf(0.0, _boss_slam_telegraph - delta)
			effective_speed = 24.0
			if _boss_slam_telegraph <= 0.0:
				has_pending_events = true
				pending_slam_dmg = contact_damage * 1.05
		else:
			_boss_action_timer -= delta * (1.20 if _boss_phase2 else 1.0)
			if _boss_action_timer <= 0.0:
				_trigger_boss_pattern(dir)

	facing_angle = desired_dir.angle()
	var steer: Vector2 = desired_dir * effective_speed + separation_force
	position += (steer + knockback_vel) * delta
	knockback_vel = knockback_vel.move_toward(Vector2.ZERO, 920.0 * delta)


func _trigger_boss_pattern(dir_to_player: Vector2) -> void:
	_boss_action_timer = 2.85 if _boss_phase2 else 3.2
	match _boss_pattern_index % 4:
		0:
			_boss_charge_telegraph = 0.84
			_boss_charge_dir = dir_to_player
		1:
			var orb_count: int = 14 if _boss_phase2 else 10
			var offset: float = anim_phase * 0.25
			has_pending_events = true
			for i in range(orb_count):
				var a: float = offset + (TAU * float(i) / float(orb_count))
				var d: Vector2 = Vector2.from_angle(a)
				pending_orb_specs.append({
					"pos": position + d * (radius + 6.0),
					"dir": d,
					"speed": 168.0,
					"dmg": contact_damage * 0.72,
					"rad": 9.0,
					"boss": true,
				})
		2:
			_boss_slam_radius = 168.0 if _boss_phase2 else 148.0
			_boss_slam_telegraph = 0.95
		3:
			has_pending_events = true
			pending_summon_phase2 = 1 if _boss_phase2 else 0
	_boss_pattern_index += 1


func apply_hit(damage: float, impulse: Vector2) -> bool:
	if not alive:
		return false
	hp -= damage
	hit_flash_timer = 0.08
	var scaled_impulse: Vector2 = impulse * (1.0 - knockback_resist)
	knockback_vel += scaled_impulse
	if hp <= 0.0:
		alive = false
		return true
	return false
