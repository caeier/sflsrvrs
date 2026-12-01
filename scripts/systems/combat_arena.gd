extends Node2D

const GameBalance = preload("res://scripts/core/game_balance.gd")
const ItemCatalog = preload("res://scripts/core/item_catalog.gd")
const PlayerScript = preload("res://scripts/entities/player.gd")
const EnemyScript = preload("res://scripts/entities/enemy.gd")
const EnemyOrbScript = preload("res://scripts/entities/enemy_orb.gd")
const GemScript = preload("res://scripts/entities/xp_gem.gd")
const TreasureChestScript = preload("res://scripts/entities/treasure_chest.gd")
const WeaponRunnerScript = preload("res://scripts/systems/weapon_runner.gd")
const WaveDirector = preload("res://scripts/systems/wave_director.gd")
const SpatialGridScript = preload("res://scripts/systems/spatial_grid.gd")
const BatchRendererScript = preload("res://scripts/systems/batch_renderer.gd")

signal stats_changed
signal level_up_requested(choices: Array)
signal chest_opened(bundle: Dictionary)
signal victory_triggered(summary: Dictionary)
signal game_over_triggered(summary: Dictionary)

enum RunState {
	PLAYING,
	LEVEL_UP,
	CHEST,
	PAUSED,
	VICTORY,
	GAME_OVER,
}


class FloatingText extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2(0.0, -44.0)
	var text: String = ""
	var color: Color = Color.WHITE
	var life: float = 0.52
	var max_life: float = 0.52


var state: int = RunState.PLAYING
var elapsed_time: float = 0.0
var kill_count: int = 0
var total_damage_dealt: float = 0.0
var endless_mode: bool = false

var player: PlayerScript
var weapon_runner: WeaponRunnerScript
var camera: Camera2D
var sound_bank: Node = null
var active_final_boss: EnemyScript = null

var spatial_grid: SpatialGridScript = SpatialGridScript.new()
var batch_renderer: BatchRendererScript

var _chests_layer: Node2D
var _fx_overlay: Node2D

var enemies: Array[EnemyScript] = []
var enemy_orbs: Array[EnemyOrbScript] = []
var xp_gems: Array[GemScript] = []
var chests: Array[Node2D] = []

var _enemy_pool: Array[EnemyScript] = []
var _gem_pool: Array[GemScript] = []
var _orb_pool: Array[EnemyOrbScript] = []
var _pt_pool: Array[BatchRendererScript.BurstParticle] = []
var _ft_pool: Array[FloatingText] = []

var _floating_texts: Array[FloatingText] = []
var _particles: Array[BatchRendererScript.BurstParticle] = []
var _text_line_cache: Dictionary = {}

var wave_director: WaveDirector = WaveDirector.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
const MAX_FLOATING_TEXTS: int = 24
const MAX_TEXT_LINE_CACHE: int = 512
const TEXT_CACHE_EVICT_BATCH: int = 96
const MAX_BURST_PARTICLES: int = 160

var _shake_intensity: float = 0.0
var _pending_level_ups: int = 0
var _next_enemy_uid: int = 1
var _sim_tick: int = 0
var _dead_sweep_needed: bool = false


func _ready() -> void:
	_build_layers()
	reset_run(0)


func _build_layers() -> void:
	if batch_renderer != null:
		return

	weapon_runner = WeaponRunnerScript.new()
	weapon_runner.damage_requested.connect(_on_weapon_damage_requested)
	weapon_runner.heal_requested.connect(_on_weapon_heal_requested)
	weapon_runner.sfx_requested.connect(_play_sfx)
	var ground_fx: Node2D = weapon_runner.ensure_ground_canvas()

	batch_renderer = BatchRendererScript.new()
	add_child(batch_renderer)
	batch_renderer.build_layers(self, func() -> void:
		_chests_layer = Node2D.new()
		add_child(_chests_layer)
		add_child(ground_fx)
	)

	add_child(weapon_runner)
	batch_renderer.build_top_batches(self)

	player = PlayerScript.new()
	player.z_index = 24
	player.leveled_up.connect(_on_player_leveled_up)
	player.damaged.connect(_on_player_damaged)
	player.died.connect(_on_player_died)
	add_child(player)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	add_child(camera)

	_fx_overlay = Node2D.new()
	_fx_overlay.z_index = 20
	_fx_overlay.draw.connect(_draw_fx_overlay)
	add_child(_fx_overlay)


func reset_run(seed_value: int = 0) -> void:
	for e in enemies:
		_recycle_enemy(e)
	enemies.clear()

	for orb in enemy_orbs:
		_recycle_orb(orb)
	enemy_orbs.clear()

	for g in xp_gems:
		_recycle_gem(g)
	xp_gems.clear()

	for ch in chests:
		if is_instance_valid(ch):
			ch.queue_free()
	chests.clear()

	for ft in _floating_texts:
		if _ft_pool.size() < 96:
			_ft_pool.append(ft)
	_floating_texts.clear()

	for pt in _particles:
		if _pt_pool.size() < 320:
			_pt_pool.append(pt)
	_particles.clear()

	active_final_boss = null
	_dead_sweep_needed = false
	_next_enemy_uid = 1

	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	wave_director.reset(seed_value)
	weapon_runner.reset(seed_value)
	player.reset_for_run()
	camera.position = player.position
	elapsed_time = 0.0
	kill_count = 0
	total_damage_dealt = 0.0
	endless_mode = false
	_shake_intensity = 0.0
	_pending_level_ups = 0
	state = RunState.PLAYING

	# Spawn opening 10 Bats right away so t=0 starts with VS's opening flock
	_handle_wave_spawns(0.0)
	_sync_batches()
	_fx_overlay.queue_redraw()
	stats_changed.emit()


func step_simulation(delta: float, keyboard_dir: Vector2 = Vector2.ZERO) -> void:
	if state != RunState.PLAYING:
		return

	elapsed_time += delta
	player.step_player(delta, keyboard_dir)
	camera.position = player.position

	if _shake_intensity > 0.0:
		_shake_intensity = maxf(0.0, _shake_intensity - delta * 24.0)
		camera.offset = Vector2(
			rng.randf_range(-_shake_intensity, _shake_intensity),
			rng.randf_range(-_shake_intensity, _shake_intensity)
		)
	else:
		camera.offset = Vector2.ZERO

	_handle_wave_spawns(delta)
	spatial_grid.rebuild(enemies)
	weapon_runner.step_weapons(delta, player, enemies, spatial_grid, elapsed_time)
	_step_enemies(delta)
	_sweep_dead_enemies()
	_step_enemy_orbs(delta)
	_step_gems(delta)
	_step_chests(delta)
	_step_fx(delta)
	_sync_batches()

	_fx_overlay.queue_redraw()
	if state == RunState.PLAYING:
		stats_changed.emit()


func _sync_batches() -> void:
	if batch_renderer == null:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	batch_renderer.update_batches(camera.position, vp_size, enemies, xp_gems, enemy_orbs, _particles)


func _handle_wave_spawns(delta: float) -> void:
	var reqs: Array[WaveDirector.SpawnRequest] = wave_director.step(
		delta,
		elapsed_time,
		enemies.size(),
		player.position
	)
	for req in reqs:
		var e: EnemyScript = spawn_enemy(req.kind, req.position, req.hp_mult, req.speed_mult, req.dmg_mult, req.xp_bonus)
		if req.drops_chest:
			e.can_drop_chest = true
			e.chest_can_evolve = req.chest_can_evolve


func spawn_enemy(
	kind: int,
	spawn_pos: Vector2,
	hp_mult: float = 1.0,
	speed_mult: float = 1.0,
	dmg_mult: float = 1.0,
	xp_bonus: int = 0
) -> EnemyScript:
	var enemy: EnemyScript = _enemy_pool.pop_back() if not _enemy_pool.is_empty() else EnemyScript.new()
	var uid_val: int = _next_enemy_uid
	_next_enemy_uid += 1
	enemy.setup(uid_val, kind, spawn_pos, hp_mult, speed_mult, dmg_mult, player.level, xp_bonus, rng)
	enemies.append(enemy)
	if kind == GameBalance.EnemyKind.DREAD_SOVEREIGN:
		active_final_boss = enemy
	return enemy


func _recycle_enemy(e: EnemyScript) -> void:
	if _enemy_pool.size() < 640:
		_enemy_pool.append(e)


func _sweep_dead_enemies() -> void:
	if not _dead_sweep_needed:
		return
	_dead_sweep_needed = false
	for i in range(enemies.size() - 1, -1, -1):
		var e: EnemyScript = enemies[i]
		if not e.alive:
			if e == active_final_boss:
				active_final_boss = null
			_recycle_enemy(e)
			enemies[i] = enemies[enemies.size() - 1]
			enemies.pop_back()


func spawn_xp_gem(pos: Vector2, value: int, consolidated: bool = false) -> GemScript:
	var gem: GemScript = _gem_pool.pop_back() if not _gem_pool.is_empty() else GemScript.new()
	gem.setup(pos, value, rng, consolidated)
	xp_gems.append(gem)
	if xp_gems.size() > GameBalance.MAX_GROUND_GEMS:
		_consolidate_excess_gems()
	return gem


func _recycle_gem(g: GemScript) -> void:
	if _gem_pool.size() < 512:
		_gem_pool.append(g)


func _consolidate_excess_gems() -> void:
	# Pack (dist_sq_scaled << 16 | idx) to select furthest gems with O(1) swap-remove.
	if xp_gems.size() <= GameBalance.MAX_GROUND_GEMS:
		return
	var packed := PackedInt64Array()
	var ppos: Vector2 = player.position
	for i in range(xp_gems.size()):
		var g: GemScript = xp_gems[i]
		if not g.magnetized and g.xp_value > 0:
			var d_scaled: int = mini(int(g.position.distance_squared_to(ppos) * 0.01), 0x7FFFFFFFFFF)
			packed.append((d_scaled << 16) | i)
	if packed.size() <= 1:
		return
	packed.sort()
	var remove_count: int = mini(60, packed.size())
	var total_xp_sum: int = 0
	var last_pos: Vector2 = ppos + Vector2(480.0, 0.0)
	var n_pack: int = packed.size()
	for k in range(remove_count):
		var g_idx: int = int(packed[n_pack - 1 - k] & 0xFFFF)
		var target_gem: GemScript = xp_gems[g_idx]
		total_xp_sum += target_gem.xp_value
		last_pos = target_gem.position
		target_gem.xp_value = -1

	for i in range(xp_gems.size() - 1, -1, -1):
		var g: GemScript = xp_gems[i]
		if g.xp_value <= 0:
			_recycle_gem(g)
			xp_gems[i] = xp_gems[xp_gems.size() - 1]
			xp_gems.pop_back()

	var red: GemScript = _gem_pool.pop_back() if not _gem_pool.is_empty() else GemScript.new()
	red.setup(last_pos, total_xp_sum, rng, true)
	xp_gems.append(red)


func spawn_chest(pos: Vector2, can_evolve: bool) -> Node2D:
	var ch: Node2D = TreasureChestScript.new()
	ch.setup(pos, can_evolve)
	_chests_layer.add_child(ch)
	chests.append(ch)
	return ch


func _spawn_enemy_orb(pos: Vector2, dir: Vector2, speed: float, dmg: float, rad: float, is_boss: bool) -> void:
	var orb: EnemyOrbScript = _orb_pool.pop_back() if not _orb_pool.is_empty() else EnemyOrbScript.new()
	orb.setup(pos, dir, speed, dmg, rad, is_boss)
	enemy_orbs.append(orb)


func _recycle_orb(o: EnemyOrbScript) -> void:
	if _orb_pool.size() < 256:
		_orb_pool.append(o)


func _on_boss_summon(origin: Vector2, is_phase2: bool) -> void:
	var kind: int = GameBalance.EnemyKind.WEREWOLF if is_phase2 else GameBalance.EnemyKind.SKELETON
	var count: int = 5 if is_phase2 else 4
	var wave: GameBalance.WaveRow = GameBalance.get_wave_for_time(elapsed_time)
	for i in range(count):
		var a: float = TAU * float(i) / float(count)
		spawn_enemy(kind, origin + Vector2.from_angle(a) * 85.0, wave.hp_scale, wave.speed_scale, wave.dmg_scale, wave.min_xp_bonus)


func _on_boss_slam(origin: Vector2, slam_radius: float, dmg: float) -> void:
	_spawn_burst(origin, Color(1.0, 0.56, 0.20), 16)
	_shake_intensity = maxf(_shake_intensity, 7.5)
	_play_sfx("nova", 0.75, 0.0)
	var max_r: float = slam_radius + player.radius
	if player.position.distance_squared_to(origin) <= max_r * max_r:
		player.take_damage(dmg)


func _step_enemies(delta: float) -> void:
	_sim_tick += 1
	var count: int = enemies.size()
	var ppos: Vector2 = player.position
	var pradius: float = player.radius
	var buf: PackedInt32Array = spatial_grid.sep_buf
	var tick_parity: int = _sim_tick & 1
	var tick_quad: int = _sim_tick & 3
	var sep_mult_near: float = minf(1.85, 0.036 / maxf(delta, 0.008))
	var sep_mult_far: float = minf(2.6, 0.048 / maxf(delta, 0.008))

	for i in range(count):
		var enemy: EnemyScript = enemies[i]
		if not enemy.alive:
			continue
		var sep := Vector2.ZERO

		if not enemy.ignores_separation:
			var dx: float = absf(enemy.position.x - ppos.x)
			var dy: float = absf(enemy.position.y - ppos.y)
			var near_cam: bool = (dx <= 740.0 and dy <= 440.0)
			var run_sep: bool = ((i & 1) == tick_parity) if near_cam else ((i & 3) == tick_quad)
			if run_sep:
				spatial_grid.query_separation(enemy.position, enemy.radius + 4.0)
				var scount: int = mini(spatial_grid.sep_count, 14)
				var overlaps: int = 0
				for k in range(scount):
					var j: int = buf[k]
					if i == j:
						continue
					var other: EnemyScript = enemies[j]
					if not other.alive or other.ignores_separation:
						continue
					var diff: Vector2 = enemy.position - other.position
					var min_dist: float = enemy.radius + other.radius
					var d_sq: float = diff.length_squared()
					if d_sq > 0.001 and d_sq < min_dist * min_dist:
						var inv_d: float = 1.0 / sqrt(d_sq)
						sep += diff * ((min_dist * inv_d - 1.0) * 3.6)
						overlaps += 1
						if overlaps >= 6:
							break
				sep *= (sep_mult_near if near_cam else sep_mult_far)

		enemy.step_enemy(delta, ppos, sep)
		if enemy.has_pending_events:
			enemy.has_pending_events = false
			if not enemy.pending_orb_specs.is_empty():
				var fired_cast_sfx: bool = false
				for spec in enemy.pending_orb_specs:
					_spawn_enemy_orb(
						spec["pos"] as Vector2,
						spec["dir"] as Vector2,
						float(spec["speed"]),
						float(spec["dmg"]),
						float(spec["rad"]),
						bool(spec["boss"])
					)
					if not fired_cast_sfx:
						fired_cast_sfx = true
						_play_sfx("enemy_cast", 0.85 if bool(spec["boss"]) else 1.05, -4.0)
				enemy.pending_orb_specs.clear()
			if enemy.pending_summon_phase2 != -1:
				var p2: bool = enemy.pending_summon_phase2 == 1
				enemy.pending_summon_phase2 = -1
				_on_boss_summon(enemy.position, p2)
			if enemy.pending_slam_dmg > 0.0:
				var sdmg: float = enemy.pending_slam_dmg
				enemy.pending_slam_dmg = 0.0
				_on_boss_slam(enemy.position, enemy._boss_slam_radius, sdmg)

		var hit_dist: float = enemy.radius + pradius - 3.0
		if enemy.position.distance_squared_to(ppos) <= hit_dist * hit_dist:
			player.take_damage(enemy.contact_damage)


func _step_enemy_orbs(delta: float) -> void:
	var ppos: Vector2 = player.position
	var pradius: float = player.radius
	for i in range(enemy_orbs.size() - 1, -1, -1):
		var orb: EnemyOrbScript = enemy_orbs[i]
		var expired: bool = orb.step_orb(delta)
		if expired:
			_recycle_orb(orb)
			enemy_orbs[i] = enemy_orbs[enemy_orbs.size() - 1]
			enemy_orbs.pop_back()
			continue
		var hit_r: float = orb.radius + pradius - 2.0
		if orb.position.distance_squared_to(ppos) <= hit_r * hit_r:
			player.take_damage(orb.damage)
			_recycle_orb(orb)
			enemy_orbs[i] = enemy_orbs[enemy_orbs.size() - 1]
			enemy_orbs.pop_back()


func _step_gems(delta: float) -> void:
	var pickup_rad: float = player.get_pickup_radius()
	var pickup_rad_sq: float = pickup_rad * pickup_rad
	var growth: float = player.get_growth()
	var ppos: Vector2 = player.position
	for i in range(xp_gems.size() - 1, -1, -1):
		var gem: GemScript = xp_gems[i]
		var collected: bool = gem.step_gem(delta, ppos, pickup_rad_sq)
		if collected:
			var val: int = maxi(1, int(round(float(gem.xp_value) * growth)))
			_recycle_gem(gem)
			xp_gems[i] = xp_gems[xp_gems.size() - 1]
			xp_gems.pop_back()
			_play_sfx("xp")
			player.add_xp(val)


func _step_chests(delta: float) -> void:
	for i in range(chests.size() - 1, -1, -1):
		var ch: Node2D = chests[i]
		if ch.step_chest(delta, player.position, player.radius + 22.0):
			var allow_evo: bool = ch.can_evolve
			ch.queue_free()
			chests.remove_at(i)
			_resolve_chest_pickup(allow_evo)
			break


func _resolve_chest_pickup(allow_evo: bool) -> void:
	var bundle: Dictionary = ItemCatalog.roll_chest_rewards(
		player.weapons,
		player.evolved_weapons,
		player.passives,
		player.weapon_order,
		player.passive_order,
		player.get_luck(),
		rng,
		allow_evo
	)

	var rewards: Array = bundle.get("rewards", []) as Array
	for r_var in rewards:
		var r: Dictionary = r_var as Dictionary
		var action: String = str(r.get("action", ""))
		var item_id: String = str(r.get("item_id", ""))
		match action:
			"evolve":
				player.evolve_weapon(item_id)
			"upgrade":
				player.apply_item_upgrade(item_id)
			"bonus":
				player.score += 50
				player.hp = minf(player.get_max_hp(), player.hp + 30.0)

	state = RunState.CHEST
	chest_opened.emit(bundle)


func finish_chest_modal() -> void:
	if _pending_level_ups > 0:
		_open_next_level_up_if_needed()
	else:
		state = RunState.PLAYING
	stats_changed.emit()


func _step_fx(delta: float) -> void:
	for i in range(_floating_texts.size() - 1, -1, -1):
		var ft: FloatingText = _floating_texts[i]
		ft.pos += ft.vel * delta
		ft.vel *= 0.94
		ft.life -= delta
		if ft.life <= 0.0:
			if _ft_pool.size() < 96:
				_ft_pool.append(ft)
			_floating_texts[i] = _floating_texts[_floating_texts.size() - 1]
			_floating_texts.pop_back()

	for i in range(_particles.size() - 1, -1, -1):
		var pt: BatchRendererScript.BurstParticle = _particles[i]
		pt.pos += pt.vel * delta
		pt.vel *= 0.90
		pt.life -= delta
		if pt.life <= 0.0:
			if _pt_pool.size() < 320:
				_pt_pool.append(pt)
			_particles[i] = _particles[_particles.size() - 1]
			_particles.pop_back()


func _on_weapon_damage_requested(enemy_index: int, dmg: float, impulse: Vector2, is_crit: bool, source_weapon: String) -> void:
	if enemy_index < 0 or enemy_index >= enemies.size():
		return
	var enemy: EnemyScript = enemies[enemy_index]
	if not enemy.alive:
		return
	total_damage_dealt += dmg
	var killed: bool = enemy.apply_hit(dmg, impulse)
	var show_ft: bool = is_crit or killed or _floating_texts.size() < 14 or ((enemy_index + _sim_tick) & 1) == 0
	if show_ft:
		var col := Color(1.0, 0.84, 0.28) if is_crit else Color(0.92, 0.96, 1.0)
		_spawn_floating_text(enemy.position + Vector2(rng.randf_range(-8.0, 8.0), -enemy.radius), str(int(round(dmg))), col)
	if killed:
		var death_pos: Vector2 = enemy.position
		var xp_val: int = enemy.xp_value
		var burst_col: Color = enemy.base_color
		var was_boss: bool = enemy.is_boss
		var was_final: bool = (enemy.kind == GameBalance.EnemyKind.DREAD_SOVEREIGN)
		var drop_chest: bool = enemy.can_drop_chest
		var chest_evo: bool = enemy.chest_can_evolve
		if was_final:
			active_final_boss = null

		_dead_sweep_needed = true
		kill_count += 1
		var is_garlic_evo: bool = (source_weapon == "garlic") and bool(player.evolved_weapons.get("garlic", false))
		weapon_runner.notify_enemy_killed(source_weapon, is_garlic_evo)

		_spawn_burst(death_pos, burst_col, 24 if was_final else (14 if was_boss else 6))
		spawn_xp_gem(death_pos, xp_val)
		if drop_chest:
			spawn_chest(death_pos + Vector2(18.0, 0.0), chest_evo)
		if was_final:
			_shake_intensity = maxf(_shake_intensity, 9.0)
			_trigger_victory()
		elif was_boss:
			_shake_intensity = maxf(_shake_intensity, 5.5)
		_play_sfx("kill")
	else:
		_play_sfx("hit", rng.randf_range(0.92, 1.08), -5.0)


func _on_weapon_heal_requested(amount: float) -> void:
	var prev_hp: float = player.hp
	player.hp = minf(player.get_max_hp(), player.hp + amount)
	if player.hp > prev_hp + 0.05:
		_play_sfx("heal", 1.0, -3.5)


func _trigger_victory() -> void:
	state = RunState.VICTORY
	_play_sfx("victory", 1.0, 1.5)
	victory_triggered.emit({
		"elapsed": elapsed_time,
		"level": player.level,
		"kills": kill_count,
		"damage": int(round(total_damage_dealt)),
		"score": player.score,
	})
	stats_changed.emit()


func continue_endless() -> void:
	endless_mode = true
	state = RunState.PLAYING
	stats_changed.emit()


func _spawn_floating_text(pos: Vector2, text: String, col: Color) -> void:
	var ft: FloatingText
	if _floating_texts.size() >= MAX_FLOATING_TEXTS:
		ft = _floating_texts[0]
		_floating_texts[0] = _floating_texts[_floating_texts.size() - 1]
		_floating_texts.pop_back()
	elif not _ft_pool.is_empty():
		ft = _ft_pool.pop_back()
	else:
		ft = FloatingText.new()
	ft.pos = pos
	ft.vel = Vector2(0.0, -44.0)
	ft.text = text
	ft.color = col
	ft.life = 0.50
	ft.max_life = 0.50
	_floating_texts.append(ft)


func _spawn_burst(pos: Vector2, col: Color, count: int) -> void:
	for _i in range(count):
		var pt: BatchRendererScript.BurstParticle
		if _particles.size() >= MAX_BURST_PARTICLES:
			pt = _particles[0]
			_particles[0] = _particles[_particles.size() - 1]
			_particles.pop_back()
		elif not _pt_pool.is_empty():
			pt = _pt_pool.pop_back()
		else:
			pt = BatchRendererScript.BurstParticle.new()
		var angle: float = rng.randf_range(0.0, TAU)
		var spd: float = rng.randf_range(65.0, 210.0)
		pt.pos = pos
		pt.vel = Vector2.from_angle(angle) * spd
		pt.color = col.lightened(rng.randf_range(0.0, 0.35))
		pt.radius = rng.randf_range(2.2, 4.6)
		pt.life = rng.randf_range(0.22, 0.40)
		pt.max_life = pt.life
		_particles.append(pt)


func _on_player_leveled_up(_new_level: int) -> void:
	_pending_level_ups += 1
	_play_sfx("level_up")
	_open_next_level_up_if_needed()


func _open_next_level_up_if_needed() -> void:
	if _pending_level_ups <= 0 or state == RunState.GAME_OVER or state == RunState.VICTORY or state == RunState.CHEST:
		return
	var choices: Array[ItemCatalog.UpgradeChoice] = ItemCatalog.pick_level_up_choices(
		player.weapons,
		player.passives,
		player.get_luck(),
		rng
	)
	if choices.is_empty():
		_pending_level_ups = 0
		return
	_pending_level_ups -= 1
	state = RunState.LEVEL_UP
	level_up_requested.emit(choices)


func choose_upgrade(item_id: String) -> void:
	player.apply_item_upgrade(item_id)
	if _pending_level_ups > 0:
		_open_next_level_up_if_needed()
	else:
		state = RunState.PLAYING
	stats_changed.emit()


func _on_player_damaged(_amount: float) -> void:
	_shake_intensity = maxf(_shake_intensity, 6.0)
	_play_sfx("hurt")


func _on_player_died() -> void:
	state = RunState.GAME_OVER
	_play_sfx("defeat", 1.0, 1.0)
	game_over_triggered.emit({
		"elapsed": elapsed_time,
		"level": player.level,
		"kills": kill_count,
		"damage": int(round(total_damage_dealt)),
		"score": player.score,
	})
	stats_changed.emit()


func _play_sfx(sound_id: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if sound_bank != null and sound_bank.has_method("play"):
		sound_bank.play(sound_id, pitch, vol_db)


func _get_cached_text_line(font: Font, txt: String) -> TextLine:
	var tl: TextLine = _text_line_cache.get(txt, null) as TextLine
	if tl != null:
		return tl
	if _text_line_cache.size() >= MAX_TEXT_LINE_CACHE:
		var keys: Array = _text_line_cache.keys()
		var evict_n: int = mini(TEXT_CACHE_EVICT_BATCH, keys.size())
		for i in range(evict_n):
			_text_line_cache.erase(keys[i])
	tl = TextLine.new()
	tl.add_string(txt, font, 13)
	_text_line_cache[txt] = tl
	return tl


func _draw_fx_overlay() -> void:
	if player != null and player.mouse_follow_enabled and player.has_mouse_moved and state == RunState.PLAYING:
		var target: Vector2 = player.target_world_pos
		var dist_sq: float = player.position.distance_squared_to(target)
		if dist_sq > 256.0:
			_fx_overlay.draw_dashed_line(
				player.position,
				target,
				Color(0.50, 0.86, 1.0, 0.15),
				1.3,
				8.0
			)
		_fx_overlay.draw_arc(target, 10.0, 0.0, TAU, 18, Color(0.50, 0.86, 1.0, 0.48), 1.5)
		_fx_overlay.draw_circle(target, 2.2, Color(0.86, 0.96, 1.0, 0.78))

	var font: Font = ThemeDB.fallback_font
	if font != null and not _floating_texts.is_empty():
		var rid: RID = _fx_overlay.get_canvas_item()
		var skip_shadow: bool = _floating_texts.size() > 14
		var shadow_off := Vector2(1.0, 1.0)
		for ft in _floating_texts:
			var alpha: float = clampf(ft.life / ft.max_life, 0.0, 1.0)
			var tl: TextLine = _get_cached_text_line(font, ft.text)
			var draw_p := Vector2(ft.pos.x - tl.get_line_width() * 0.5, ft.pos.y)
			if not skip_shadow:
				tl.draw(rid, draw_p + shadow_off, Color(0.0, 0.0, 0.0, alpha * 0.7))
			tl.draw(rid, draw_p, Color(ft.color.r, ft.color.g, ft.color.b, alpha))
