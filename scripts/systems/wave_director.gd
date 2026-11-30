extends RefCounted

const GameBalance = preload("res://scripts/core/game_balance.gd")

## Drives Vampire Survivors-aligned minute-by-minute spawns, initial 10 bats,
## bat flocks, 5:00 Briar Ring surround, mini-bosses, 15:00 Final Boss, and 30:00 Reaper.

var spawn_timer: float = 0.8
var initial_spawn_done: bool = false
var next_boss_minute: int = 1
var briar_ring_done: bool = false
var flock_30s_done: bool = false
var flock_95s_done: bool = false
var flock_3m_done: bool = false
var flock_7m_done: bool = false
var flock_10m_done: bool = false
var flock_13m_done: bool = false
var final_boss_spawned: bool = false
var reaper_spawned: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _requests: Array[SpawnRequest] = []


func reset(seed_value: int = 0) -> void:
	spawn_timer = 0.8
	initial_spawn_done = false
	next_boss_minute = 1
	briar_ring_done = false
	flock_30s_done = false
	flock_95s_done = false
	flock_3m_done = false
	flock_7m_done = false
	flock_10m_done = false
	flock_13m_done = false
	final_boss_spawned = false
	reaper_spawned = false
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


class SpawnRequest extends RefCounted:
	var kind: int = GameBalance.EnemyKind.BAT
	var position: Vector2 = Vector2.ZERO
	var hp_mult: float = 1.0
	var speed_mult: float = 1.0
	var dmg_mult: float = 1.0
	var xp_bonus: int = 0
	var drops_chest: bool = false
	var chest_can_evolve: bool = false


func step(delta: float, elapsed: float, active_count: int, player_pos: Vector2) -> Array[SpawnRequest]:
	_requests.clear()
	var requests: Array[SpawnRequest] = _requests
	var wave: GameBalance.WaveRow = GameBalance.get_wave_for_time(elapsed)

	# 0:00 opening: 10 Bats around screen like Mad Forest
	if not initial_spawn_done:
		initial_spawn_done = true
		for i in range(10):
			var a: float = (TAU * float(i) / 10.0) + rng.randf_range(-0.18, 0.18)
			var d: float = rng.randf_range(340.0, 520.0)
			requests.append(_make_req(GameBalance.EnemyKind.BAT, player_pos + Vector2.from_angle(a) * d, wave))
		return requests

	# Scripted Mini-Boss Chest Spawns: 1:00, 3:00, 5:00, 7:00, 9:00, 11:00, 13:00 (Any chest can evolve!)
	if next_boss_minute <= 13 and elapsed >= float(next_boss_minute) * 60.0:
		var boss := _make_req(GameBalance.EnemyKind.BOSS_ELITE, _random_ring_pos(player_pos, 580.0, 680.0), wave)
		boss.drops_chest = true
		boss.chest_can_evolve = true
		requests.append(boss)
		next_boss_minute += 2

	# Scripted Bat Swarm Flocks (active early XP flow + escalating packs)
	if not flock_30s_done and elapsed >= 32.0:
		flock_30s_done = true
		_append_flock(requests, GameBalance.EnemyKind.BAT, 10, player_pos, wave)
	if not flock_95s_done and elapsed >= 95.0:
		flock_95s_done = true
		_append_flock(requests, GameBalance.EnemyKind.BAT, 14, player_pos, wave)
	if not flock_3m_done and elapsed >= 180.0:
		flock_3m_done = true
		_append_flock(requests, GameBalance.EnemyKind.BAT, 16, player_pos, wave)
	if not flock_7m_done and elapsed >= 420.0:
		flock_7m_done = true
		_append_flock(requests, GameBalance.EnemyKind.BAT, 20, player_pos, wave)
	if not flock_10m_done and elapsed >= 630.0:
		flock_10m_done = true
		_append_flock(requests, GameBalance.EnemyKind.WEREWOLF, 10, player_pos, wave)
		_append_flock(requests, GameBalance.EnemyKind.BLOOD_ACOLYTE, 4, player_pos, wave)
	if not flock_13m_done and elapsed >= 780.0:
		flock_13m_done = true
		_append_flock(requests, GameBalance.EnemyKind.ELDER_BAT, 18, player_pos, wave)

	# 5:00 Briar Ring surround (classic VS Flower Wall)
	if not briar_ring_done and elapsed >= 300.0:
		briar_ring_done = true
		for i in range(16):
			var a: float = TAU * float(i) / 16.0
			requests.append(_make_req(GameBalance.EnemyKind.BRIAR_SENTINEL, player_pos + Vector2.from_angle(a) * 340.0, wave))

	# 15:00 Final Boss: Dread Sovereign
	if not final_boss_spawned and elapsed >= GameBalance.STAGE_FINAL_BOSS_TIME:
		final_boss_spawned = true
		var fb := _make_req(GameBalance.EnemyKind.DREAD_SOVEREIGN, _random_ring_pos(player_pos, 480.0, 560.0), wave)
		requests.append(fb)

	# 30:00 Endless Reaper
	if not reaper_spawned and elapsed >= 1800.0:
		reaper_spawned = true
		requests.append(_make_req(GameBalance.EnemyKind.REAPER, _random_ring_pos(player_pos, 520.0, 600.0), wave))

	spawn_timer -= delta
	if spawn_timer > 0.0:
		return requests

	spawn_timer = wave.spawn_interval
	if active_count >= wave.max_active:
		return requests

	var batch: int = mini(wave.batch_size, wave.max_active - active_count)
	for _i in range(batch):
		var kind: int = GameBalance.pick_from_wave(wave, rng)
		requests.append(_make_req(kind, _random_ring_pos(player_pos, 680.0, 790.0), wave))

	return requests


func _make_req(kind: int, pos: Vector2, wave: GameBalance.WaveRow) -> SpawnRequest:
	var req := SpawnRequest.new()
	req.kind = kind
	req.position = pos
	req.hp_mult = wave.hp_scale
	req.speed_mult = wave.speed_scale
	req.dmg_mult = wave.dmg_scale
	req.xp_bonus = wave.min_xp_bonus
	return req


func _append_flock(requests: Array[SpawnRequest], kind: int, count: int, player_pos: Vector2, wave: GameBalance.WaveRow) -> void:
	var dir_angle: float = rng.randf_range(0.0, TAU)
	var center: Vector2 = player_pos + Vector2.from_angle(dir_angle) * 650.0
	for _i in range(count):
		var offset := Vector2(rng.randf_range(-90.0, 90.0), rng.randf_range(-90.0, 90.0))
		requests.append(_make_req(kind, center + offset, wave))


func _random_ring_pos(center: Vector2, min_r: float, max_r: float) -> Vector2:
	var angle: float = rng.randf_range(0.0, TAU)
	var dist: float = rng.randf_range(min_r, max_r)
	return center + Vector2.from_angle(angle) * dist
