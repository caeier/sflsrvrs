extends RefCounted

## Vampire Survivors-aligned balance formulas, 11 enemy archetypes, boss definitions,
## and synchronized 15:00 wave schedule.

const BASE_PLAYER_SPEED: float = 140.0
const STAGE_FINAL_BOSS_TIME: float = 900.0 # 15:00
const EVOLUTION_UNLOCK_TIME: float = 300.0 # 5:00 (plus 1:00 glowing bat chest exception)
const MAX_GROUND_GEMS: int = 400

enum EnemyKind {
	BAT,
	ZOMBIE,
	SKELETON,
	GHOUL,
	MUDMAN,
	BRIAR_SENTINEL,
	BLOOD_ACOLYTE,
	WEREWOLF,
	IRON_MUMMY,
	HELLHOUND,
	ELDER_BAT,
	BOSS_ELITE,
	DREAD_SOVEREIGN,
	REAPER,
}


class EnemyArchetype extends RefCounted:
	var kind: int = EnemyKind.BAT
	var display_name: String = "Bat"
	var base_hp: float = 2.0
	var base_speed: float = 108.0
	var contact_damage: float = 5.0
	var radius: float = 10.5
	var xp_value: int = 1
	var knockback_resist: float = 0.0
	var ignores_separation: bool = false
	var color: Color = Color(0.86, 0.25, 0.31)
	var accent_color: Color = Color(1.0, 0.68, 0.68)
	var border_color: Color = Color(0.24, 0.06, 0.09)
	var is_boss: bool = false


class WaveRow extends RefCounted:
	var minute_index: int = 0
	var pool: Array[int] = []
	var weights: Array[float] = []
	var max_active: int = 15
	var spawn_interval: float = 1.0
	var batch_size: int = 1
	var hp_scale: float = 1.0
	var speed_scale: float = 1.0
	var dmg_scale: float = 1.0
	var min_xp_bonus: int = 0


static var _wave_cache: Array[WaveRow] = []
static var _wave_m0_late: WaveRow = null
static var _endless_cache: WaveRow = null
static var _endless_min_cached: int = -1
static var _archetype_cache: Array[EnemyArchetype] = []


static func xp_required_for_level(level: int) -> int:
	# Exact Vampire Survivors piecewise curve:
	# Lv1->2 = 5, Lv2..19 = 10*L - 5, Lv20 spike +600 = 795,
	# Lv21..39 = 13*L - 6, Lv40 spike +2400 = 2914, Lv41+ = 16*L - 8.
	if level < 20:
		return maxi(5, level * 10 - 5)
	if level == 20:
		return (20 * 10 - 5) + 600
	if level < 40:
		return level * 13 - 6
	if level == 40:
		return (40 * 13 - 6) + 2400
	return level * 16 - 8


static func _set_wave(
	w: WaveRow,
	p: Array,
	wt: Array,
	max_act: int,
	interval: float,
	batch: int,
	hp_s: float,
	spd_s: float,
	dmg_s: float,
	xp_b: int
) -> WaveRow:
	w.pool.assign(p)
	w.weights.assign(wt)
	w.max_active = max_act
	w.spawn_interval = interval
	w.batch_size = batch
	w.hp_scale = hp_s
	w.speed_scale = spd_s
	w.dmg_scale = dmg_s
	w.min_xp_bonus = xp_b
	return w


static func _ensure_wave_cache() -> void:
	if not _wave_cache.is_empty():
		return
	for m in range(15):
		_wave_cache.append(_build_wave_for_minute(m, false))
	_wave_m0_late = _build_wave_for_minute(0, true)


static func get_wave_for_time(elapsed_seconds: float) -> WaveRow:
	_ensure_wave_cache()
	var sec: float = maxf(0.0, elapsed_seconds)
	var minute: int = int(floor(sec / 60.0))
	if minute == 0 and sec >= 32.0:
		return _wave_m0_late
	if minute < 15:
		return _wave_cache[minute]
	if _endless_cache == null or _endless_min_cached != minute:
		_endless_min_cached = minute
		var w := WaveRow.new()
		w.minute_index = minute
		var extra_min: float = maxf(0.0, (float(minute) * 60.0 - 900.0) / 60.0)
		_endless_cache = _set_wave(
			w,
			[EnemyKind.WEREWOLF, EnemyKind.HELLHOUND, EnemyKind.IRON_MUMMY, EnemyKind.ELDER_BAT],
			[0.30, 0.28, 0.24, 0.18],
			285,
			0.17,
			6,
			4.20 + extra_min * 0.55,
			minf(1.50, 1.28 + extra_min * 0.03),
			1.62 + extra_min * 0.08,
			8
		)
	return _endless_cache


static func _build_wave_for_minute(minute: int, m0_late: bool) -> WaveRow:
	var w := WaveRow.new()
	w.minute_index = minute
	match minute:
		0:
			if m0_late:
				return _set_wave(w, [EnemyKind.BAT, EnemyKind.ZOMBIE], [0.72, 0.28], 30, 0.72, 2, 1.0, 1.0, 1.0, 0)
			return _set_wave(w, [EnemyKind.BAT, EnemyKind.ZOMBIE], [1.0, 0.0], 22, 0.84, 1, 1.0, 1.0, 1.0, 0)
		1:
			return _set_wave(w, [EnemyKind.BAT, EnemyKind.ZOMBIE], [0.48, 0.52], 44, 0.62, 2, 1.0, 1.02, 1.0, 0)
		2:
			return _set_wave(w, [EnemyKind.ZOMBIE, EnemyKind.SKELETON, EnemyKind.BAT], [0.40, 0.38, 0.22], 64, 0.52, 2, 1.12, 1.04, 1.02, 1)
		3:
			return _set_wave(w, [EnemyKind.SKELETON, EnemyKind.GHOUL, EnemyKind.ZOMBIE], [0.44, 0.36, 0.20], 84, 0.44, 3, 1.24, 1.06, 1.06, 1)
		4:
			return _set_wave(w, [EnemyKind.GHOUL, EnemyKind.MUDMAN, EnemyKind.SKELETON], [0.40, 0.28, 0.32], 104, 0.39, 3, 1.38, 1.08, 1.10, 2)
		5:
			return _set_wave(w, [EnemyKind.MUDMAN, EnemyKind.GHOUL, EnemyKind.SKELETON], [0.42, 0.38, 0.20], 122, 0.36, 3, 1.54, 1.10, 1.14, 2)
		6:
			return _set_wave(w, [EnemyKind.MUDMAN, EnemyKind.BLOOD_ACOLYTE, EnemyKind.SKELETON], [0.46, 0.12, 0.42], 138, 0.34, 4, 1.72, 1.11, 1.18, 2)
		7:
			return _set_wave(w, [EnemyKind.BLOOD_ACOLYTE, EnemyKind.GHOUL, EnemyKind.BAT], [0.14, 0.54, 0.32], 155, 0.31, 4, 1.90, 1.12, 1.22, 3)
		8:
			return _set_wave(w, [EnemyKind.WEREWOLF, EnemyKind.BLOOD_ACOLYTE, EnemyKind.SKELETON], [0.48, 0.12, 0.40], 170, 0.29, 4, 2.10, 1.14, 1.26, 3)
		9:
			return _set_wave(w, [EnemyKind.WEREWOLF, EnemyKind.MUDMAN, EnemyKind.GHOUL], [0.46, 0.30, 0.24], 185, 0.27, 4, 2.32, 1.15, 1.30, 4)
		10:
			return _set_wave(w, [EnemyKind.IRON_MUMMY, EnemyKind.WEREWOLF, EnemyKind.BLOOD_ACOLYTE], [0.40, 0.48, 0.12], 190, 0.26, 4, 2.20, 1.12, 1.30, 4)
		11:
			return _set_wave(w, [EnemyKind.HELLHOUND, EnemyKind.IRON_MUMMY, EnemyKind.WEREWOLF], [0.36, 0.28, 0.36], 205, 0.24, 5, 2.45, 1.14, 1.35, 5)
		12:
			return _set_wave(w, [EnemyKind.HELLHOUND, EnemyKind.BLOOD_ACOLYTE, EnemyKind.IRON_MUMMY], [0.44, 0.14, 0.42], 220, 0.22, 5, 2.72, 1.15, 1.40, 5)
		13:
			return _set_wave(w, [EnemyKind.ELDER_BAT, EnemyKind.WEREWOLF, EnemyKind.IRON_MUMMY], [0.40, 0.34, 0.26], 235, 0.21, 5, 3.00, 1.16, 1.44, 6)
		_:
			return _set_wave(w, [EnemyKind.WEREWOLF, EnemyKind.HELLHOUND, EnemyKind.IRON_MUMMY, EnemyKind.ELDER_BAT], [0.30, 0.28, 0.22, 0.20], 250, 0.20, 5, 3.30, 1.18, 1.48, 7)


static func pick_from_wave(wave: WaveRow, rng: RandomNumberGenerator) -> int:
	if wave.pool.is_empty():
		return EnemyKind.BAT
	var total: float = 0.0
	for w in wave.weights:
		total += w
	if total <= 0.001:
		return wave.pool[0]
	var r: float = rng.randf() * total
	var accum: float = 0.0
	for i in range(wave.pool.size()):
		accum += wave.weights[i]
		if r <= accum:
			return wave.pool[i]
	return wave.pool[wave.pool.size() - 1]


static func get_archetype(kind: int) -> EnemyArchetype:
	if _archetype_cache.is_empty():
		for k in range(EnemyKind.size()):
			_archetype_cache.append(_build_archetype(k))
	return _archetype_cache[clampi(kind, 0, _archetype_cache.size() - 1)]


static func _build_archetype(kind: int) -> EnemyArchetype:
	var arch := EnemyArchetype.new()
	arch.kind = kind
	match kind:
		EnemyKind.BAT:
			arch.display_name = "Bat"
			arch.base_hp = 2.0
			arch.base_speed = 108.0
			arch.contact_damage = 5.0
			arch.radius = 10.0
			arch.xp_value = 1
			arch.knockback_resist = 0.0
			arch.color = Color(0.84, 0.24, 0.30)
			arch.accent_color = Color(1.0, 0.68, 0.68)
			arch.border_color = Color(0.24, 0.06, 0.09)
		EnemyKind.ZOMBIE:
			arch.display_name = "Zombie"
			arch.base_hp = 10.0
			arch.base_speed = 64.0
			arch.contact_damage = 10.0
			arch.radius = 13.0
			arch.xp_value = 1
			arch.knockback_resist = 0.10
			arch.color = Color(0.68, 0.20, 0.26)
			arch.accent_color = Color(0.95, 0.56, 0.58)
			arch.border_color = Color(0.22, 0.07, 0.10)
		EnemyKind.SKELETON:
			arch.display_name = "Skeleton"
			arch.base_hp = 16.0
			arch.base_speed = 88.0
			arch.contact_damage = 10.0
			arch.radius = 12.5
			arch.xp_value = 2
			arch.knockback_resist = 0.15
			arch.color = Color(0.82, 0.34, 0.36)
			arch.accent_color = Color(0.98, 0.84, 0.82)
			arch.border_color = Color(0.28, 0.09, 0.11)
		EnemyKind.GHOUL:
			arch.display_name = "Ghoul"
			arch.base_hp = 28.0
			arch.base_speed = 84.0
			arch.contact_damage = 12.0
			arch.radius = 13.5
			arch.xp_value = 2
			arch.knockback_resist = 0.10
			arch.ignores_separation = true
			arch.color = Color(0.64, 0.18, 0.32)
			arch.accent_color = Color(0.98, 0.62, 0.72)
			arch.border_color = Color(0.24, 0.06, 0.14)
		EnemyKind.MUDMAN:
			arch.display_name = "Mudman"
			arch.base_hp = 56.0
			arch.base_speed = 60.0
			arch.contact_damage = 15.0
			arch.radius = 19.5
			arch.xp_value = 3
			arch.knockback_resist = 0.55
			arch.color = Color(0.54, 0.16, 0.22)
			arch.accent_color = Color(0.92, 0.42, 0.48)
			arch.border_color = Color(0.20, 0.10, 0.14)
		EnemyKind.BRIAR_SENTINEL:
			arch.display_name = "Briar Sentinel"
			arch.base_hp = 52.0
			arch.base_speed = 14.0
			arch.contact_damage = 12.0
			arch.radius = 14.5
			arch.xp_value = 3
			arch.knockback_resist = 0.88
			arch.color = Color(0.46, 0.15, 0.22)
			arch.accent_color = Color(0.96, 0.48, 0.36)
			arch.border_color = Color(0.18, 0.06, 0.09)
		EnemyKind.BLOOD_ACOLYTE:
			arch.display_name = "Blood Acolyte"
			arch.base_hp = 54.0
			arch.base_speed = 74.0
			arch.contact_damage = 12.0
			arch.radius = 15.0
			arch.xp_value = 5
			arch.knockback_resist = 0.30
			arch.color = Color(0.54, 0.12, 0.44)
			arch.accent_color = Color(1.0, 0.68, 0.14)
			arch.border_color = Color(0.16, 0.03, 0.16)
		EnemyKind.WEREWOLF:
			arch.display_name = "Werewolf"
			arch.base_hp = 96.0
			arch.base_speed = 116.0
			arch.contact_damage = 18.0
			arch.radius = 15.5
			arch.xp_value = 5
			arch.knockback_resist = 0.25
			arch.color = Color(0.80, 0.26, 0.18)
			arch.accent_color = Color(1.0, 0.64, 0.24)
			arch.border_color = Color(0.26, 0.08, 0.05)
		EnemyKind.IRON_MUMMY:
			arch.display_name = "Iron Mummy"
			arch.base_hp = 175.0
			arch.base_speed = 58.0
			arch.contact_damage = 20.0
			arch.radius = 23.0
			arch.xp_value = 8
			arch.knockback_resist = 0.78
			arch.color = Color(0.48, 0.14, 0.24)
			arch.accent_color = Color(0.95, 0.52, 0.44)
			arch.border_color = Color(0.22, 0.12, 0.18)
		EnemyKind.HELLHOUND:
			arch.display_name = "Hellhound"
			arch.base_hp = 112.0
			arch.base_speed = 104.0
			arch.contact_damage = 16.0
			arch.radius = 14.5
			arch.xp_value = 6
			arch.knockback_resist = 0.20
			arch.color = Color(0.86, 0.28, 0.16)
			arch.accent_color = Color(1.0, 0.72, 0.26)
			arch.border_color = Color(0.30, 0.08, 0.04)
		EnemyKind.ELDER_BAT:
			arch.display_name = "Elder Bat"
			arch.base_hp = 82.0
			arch.base_speed = 114.0
			arch.contact_damage = 16.0
			arch.radius = 16.5
			arch.xp_value = 6
			arch.knockback_resist = 0.15
			arch.color = Color(0.76, 0.14, 0.28)
			arch.accent_color = Color(1.0, 0.64, 0.54)
			arch.border_color = Color(0.28, 0.04, 0.10)
		EnemyKind.BOSS_ELITE:
			arch.display_name = "Crimson Warden"
			arch.base_hp = 58.0 # Multiplied by max(5, player_level)
			arch.base_speed = 86.0
			arch.contact_damage = 20.0
			arch.radius = 29.0
			arch.xp_value = 32
			arch.knockback_resist = 0.85
			arch.color = Color(0.58, 0.09, 0.22)
			arch.accent_color = Color(1.0, 0.82, 0.28)
			arch.border_color = Color(0.95, 0.72, 0.20)
			arch.is_boss = true
		EnemyKind.DREAD_SOVEREIGN:
			arch.display_name = "Dread Sovereign"
			arch.base_hp = 4800.0 # Plus 200 * player_level
			arch.base_speed = 84.0
			arch.contact_damage = 24.0
			arch.radius = 42.0
			arch.xp_value = 100
			arch.knockback_resist = 0.96
			arch.color = Color(0.52, 0.06, 0.20)
			arch.accent_color = Color(1.0, 0.84, 0.28)
			arch.border_color = Color(0.98, 0.78, 0.24)
			arch.is_boss = true
		EnemyKind.REAPER:
			arch.display_name = "The Reaper"
			arch.base_hp = 655350.0 # Multiplied by player level
			arch.base_speed = 225.0
			arch.contact_damage = 100.0
			arch.radius = 36.0
			arch.xp_value = 200
			arch.knockback_resist = 1.0
			arch.ignores_separation = true
			arch.color = Color(0.18, 0.04, 0.08)
			arch.accent_color = Color(1.0, 0.24, 0.30)
			arch.border_color = Color(0.95, 0.22, 0.28)
			arch.is_boss = true
	return arch


static func format_time(seconds: float) -> String:
	var total: int = maxi(0, int(floor(seconds)))
	var mins: int = int(total / 60.0)
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]
