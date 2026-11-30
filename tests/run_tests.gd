extends SceneTree

const GameBalance = preload("res://scripts/core/game_balance.gd")
const ItemCatalog = preload("res://scripts/core/item_catalog.gd")
const SoundBankScript = preload("res://scripts/core/sound_bank.gd")
const EnemyScript = preload("res://scripts/entities/enemy.gd")
const CombatArenaScript = preload("res://scripts/systems/combat_arena.gd")
const WaveDirector = preload("res://scripts/systems/wave_director.gd")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	_test_exact_vs_xp_curve()
	await _test_wave_pacing_and_opening()
	await _test_6w_6p_caps_and_evolution()
	await _test_gem_consolidation_400()
	await _test_all_11_weapons_and_boss_victory()
	await _test_360_auto_aim_whip_and_knife()
	await _test_boomerang_cross_and_no_future()
	await _test_evolution_regressions_and_chest_gambling()
	await _test_whip_wave_and_lightning_ring_safety()
	await _test_soundbank_psychology_and_ambient_music()
	await _test_performance_benchmark_300_enemies()

	if _failures.is_empty():
		print("ALL TESTS PASSED (11 suites)")
		quit(0)
	else:
		for f in _failures:
			push_error("FAIL: " + f)
		quit(1)


func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		_failures.append("%s (got %s, expected %s)" % [msg, str(actual), str(expected)])


func _test_exact_vs_xp_curve() -> void:
	_assert_eq(GameBalance.xp_required_for_level(1), 5, "Lv1->2 XP")
	_assert_eq(GameBalance.xp_required_for_level(2), 15, "Lv2->3 XP")
	_assert_eq(GameBalance.xp_required_for_level(19), 185, "Lv19->20 XP")
	_assert_eq(GameBalance.xp_required_for_level(20), 795, "Lv20->21 spike XP")
	_assert_eq(GameBalance.xp_required_for_level(21), 267, "Lv21->22 XP")
	_assert_eq(GameBalance.xp_required_for_level(39), 501, "Lv39->40 XP")
	_assert_eq(GameBalance.xp_required_for_level(40), 2914, "Lv40->41 spike XP")
	_assert_eq(GameBalance.xp_required_for_level(41), 648, "Lv41->42 XP")


func _test_wave_pacing_and_opening() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(101)

	_assert_eq(arena.enemies.size(), 10, "Should start with 10 Bats at 0:00")
	_assert_true(arena.enemies[0].max_hp <= 3.0, "Early Bats should be 1-shotable (<= 3 HP)")
	_assert_true(absf(arena.player.get_move_speed() - 140.0) < 0.01, "Base VS player speed should be 140 px/s")

	var wd := WaveDirector.new()
	wd.reset(101)
	var init_reqs: Array[WaveDirector.SpawnRequest] = wd.step(0.016, 0.0, 0, Vector2.ZERO)
	_assert_eq(init_reqs.size(), 10, "WaveDirector initial step spawns 10 Bats")

	var saw_boss_1m: bool = false
	var reqs_1m: Array[WaveDirector.SpawnRequest] = wd.step(0.5, 60.5, 5, Vector2.ZERO)
	for r in reqs_1m:
		if r.kind == GameBalance.EnemyKind.BOSS_ELITE and r.drops_chest and r.chest_can_evolve:
			saw_boss_1m = true
	_assert_true(saw_boss_1m, "1:00 should spawn evo-capable chest mini-boss")

	var saw_boss_3m: bool = false
	var reqs_3m: Array[WaveDirector.SpawnRequest] = wd.step(0.5, 180.5, 5, Vector2.ZERO)
	for r3 in reqs_3m:
		if r3.kind == GameBalance.EnemyKind.BOSS_ELITE and r3.drops_chest and r3.chest_can_evolve:
			saw_boss_3m = true
	_assert_true(saw_boss_3m, "Any boss chest (including 3:00) should allow evolution")

	var briar_count: int = 0
	var reqs_5m: Array[WaveDirector.SpawnRequest] = wd.step(0.5, 300.5, 10, Vector2.ZERO)
	for r5 in reqs_5m:
		if r5.kind == GameBalance.EnemyKind.BRIAR_SENTINEL:
			briar_count += 1
	_assert_eq(briar_count, 16, "5:00 should spawn 16 Briar Sentinels in surround ring")

	var saw_final_boss: bool = false
	var reqs_15m: Array[WaveDirector.SpawnRequest] = wd.step(0.5, 900.5, 10, Vector2.ZERO)
	for r15 in reqs_15m:
		if r15.kind == GameBalance.EnemyKind.DREAD_SOVEREIGN:
			saw_final_boss = true
	_assert_true(saw_final_boss, "15:00 should spawn Dread Sovereign final boss")

	arena.queue_free()
	await process_frame


func _test_6w_6p_caps_and_evolution() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(202)

	for w_id in ["whip", "knife", "axe", "cross", "king_bible"]:
		arena.player.apply_item_upgrade(w_id)
	_assert_eq(arena.player.weapons.size(), 6, "Should equip 6 weapons")

	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var choices: Array[ItemCatalog.UpgradeChoice] = ItemCatalog.pick_level_up_choices(
		arena.player.weapons,
		arena.player.passives,
		1.0,
		rng
	)
	for ch in choices:
		var def: ItemCatalog.ItemDef = ItemCatalog.get_item(ch.item_id)
		if def != null and def.kind == ItemCatalog.ItemKind.WEAPON:
			_assert_true(arena.player.weapons.has(ch.item_id), "Should not offer a 7th base weapon once 6 slots full")

	for _i in range(7):
		arena.player.apply_item_upgrade("magic_wand")
	arena.player.apply_item_upgrade("empty_tome")
	var eligible: Array[String] = ItemCatalog.find_eligible_evolutions(
		arena.player.weapons,
		arena.player.evolved_weapons,
		arena.player.passives
	)
	_assert_true(eligible.has("magic_wand"), "Magic Wand Lv8 + Empty Tome should be eligible to evolve")

	arena.spawn_chest(arena.player.position, true)
	arena.step_simulation(1.0 / 60.0)
	_assert_eq(arena.state, CombatArenaScript.RunState.CHEST, "Picking up chest should enter CHEST state")
	_assert_true(bool(arena.player.evolved_weapons.get("magic_wand", false)), "Chest should evolve Magic Wand to Holy Wand")
	arena.finish_chest_modal()

	var full_w: Dictionary = {"magic_wand": 8, "whip": 8, "knife": 8, "axe": 8, "cross": 8, "king_bible": 8}
	var full_p: Dictionary = {"spinach": 5, "empty_tome": 5, "duplicator": 2, "wings": 5, "attractorb": 5, "hollow_heart": 5}
	var fallback: Array[ItemCatalog.UpgradeChoice] = ItemCatalog.pick_level_up_choices(full_w, full_p, 1.0, rng)
	_assert_true(fallback.size() >= 1 and fallback[0].item_id == "_floor_chicken", "Maxed inventory should fall back to Floor Chicken / Gold")

	arena.queue_free()
	await process_frame


func _test_gem_consolidation_400() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(303)

	for i in range(430):
		var pos := Vector2(220.0 + float(i) * 2.0, float((i % 7) * 20))
		arena.spawn_xp_gem(pos, 1)

	_assert_true(arena.xp_gems.size() <= GameBalance.MAX_GROUND_GEMS, "Gem count should consolidate below 400 cap")
	var total_xp_ground: int = 0
	var has_red_consolidated: bool = false
	for g in arena.xp_gems:
		total_xp_ground += g.xp_value
		if g.is_consolidated and g.xp_value >= 10:
			has_red_consolidated = true
	_assert_eq(total_xp_ground, 430, "Gem consolidation must preserve 100% of total XP")
	_assert_true(has_red_consolidated, "Consolidation should create a Red consolidated gem")

	arena.queue_free()
	await process_frame


func _test_all_11_weapons_and_boss_victory() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(404)

	var batch1: Array[String] = ["whip", "knife", "axe", "cross", "king_bible"]
	for w in batch1:
		arena.player.apply_item_upgrade(w)
	for _t in range(180):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(arena.total_damage_dealt > 0.0, "Batch 1 weapons should deal damage")

	arena.reset_run(405)
	var batch2: Array[String] = ["fire_wand", "garlic", "santa_water", "lightning_ring", "runetracer"]
	for w2 in batch2:
		arena.player.apply_item_upgrade(w2)
	arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(60.0, 0.0))
	for _t2 in range(180):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(arena.total_damage_dealt > 0.0, "Batch 2 weapons should deal damage")

	var boss: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.DREAD_SOVEREIGN, Vector2(200.0, 0.0))
	arena._on_weapon_damage_requested(arena.enemies.find(boss), 99999.0, Vector2.ZERO, true, "magic_wand")
	_assert_eq(arena.state, CombatArenaScript.RunState.VICTORY, "Defeating Dread Sovereign should trigger VICTORY")
	arena.continue_endless()
	_assert_eq(arena.state, CombatArenaScript.RunState.PLAYING, "Continue Endless should resume PLAYING")
	_assert_true(arena.endless_mode, "endless_mode flag should be true")

	arena.queue_free()
	await process_frame


func _test_360_auto_aim_whip_and_knife() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(601)

	# Clear opening bats & isolate player facing +X
	arena.enemies.clear()
	arena.player.facing_dir = Vector2.RIGHT
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["whip"] = 1
	arena.player.weapon_order.append("whip")
	arena.player.weapons["knife"] = 1
	arena.player.weapon_order.append("knife")

	# Spawn high-HP target directly ABOVE player (90 deg off facing_dir!)
	var above: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(0.0, -135.0), 10.0, 0.0, 0.0)
	var hp_before_above: float = above.hp
	for _i in range(95):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(above.hp < hp_before_above, "360-degree auto-aim Whip/Knife must hit enemy directly above without facing upward")

	# Now spawn enemy BEHIND player (-X) while player faces +X
	arena.enemies.clear()
	arena.player.facing_dir = Vector2.RIGHT
	var behind: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.IRON_MUMMY, Vector2(-170.0, 0.0), 10.0, 0.0, 0.0)
	var hp_before_behind: float = behind.hp
	for _j in range(95):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(behind.hp < hp_before_behind, "360-degree auto-aim Whip/Knife must hit enemy directly behind player")

	arena.queue_free()
	await process_frame


func _test_boomerang_cross_and_no_future() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(701)

	arena.enemies.clear()
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["cross"] = 3
	arena.player.weapon_order.append("cross")
	arena.weapon_runner._cooldowns["cross"] = 0.01

	# High HP stationary tank directly along boomerang path so it takes both outbound AND return hits
	var tank: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.IRON_MUMMY, Vector2(150.0, 0.0), 50.0, 0.0, 0.0)
	arena.step_simulation(1.0 / 60.0)
	for _s in range(180):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(arena.total_damage_dealt >= 39.0, "Cross boomerang should hit stationary target twice (outbound + return trip), dealt=%s" % str(arena.total_damage_dealt))
	_assert_true(tank.hp < tank.max_hp, "Stationary tank HP must drop after boomerang passes")

	# Test NO FUTURE cluster explosions without mid-loop crash
	arena.reset_run(702)
	arena.enemies.clear()
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["runetracer"] = 8
	arena.player.evolved_weapons["runetracer"] = true
	arena.player.weapon_order.append("runetracer")
	arena.weapon_runner._cooldowns["runetracer"] = 0.01

	for k in range(24):
		var a: float = TAU * float(k) / 24.0
		arena.spawn_enemy(GameBalance.EnemyKind.BAT, Vector2.from_angle(a) * 140.0, 1.0, 0.2, 0.0)
	for _f in range(180):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(arena.kill_count >= 1, "Evolved NO FUTURE should safely damage/kill cluster without index crash")

	arena.queue_free()
	await process_frame


func _test_evolution_regressions_and_chest_gambling() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(801)

	# 1. Bloody Tear heals at most once per swing (+6 HP, NOT 8 HP * N enemies)
	arena.enemies.clear()
	arena.player.hp = 50.0
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["whip"] = 8
	arena.player.evolved_weapons["whip"] = true
	arena.player.weapon_order.append("whip")
	arena.player.passives["clover"] = 5 # high crit chance
	for i in range(12):
		arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(90.0, -20.0 + float(i) * 3.0), 5.0, 0.0, 0.0)
	arena.weapon_runner._trigger_whip_slash(arena.player, arena.enemies, arena.spatial_grid, 0.0, 220.0, 0.85, 40.0, 1.0, true)
	_assert_true(arena.player.hp <= 56.1, "Bloody Tear must cap heal to at most once per swing (+6 HP), got HP=%s" % str(arena.player.hp))

	# 2. Pre-evolution Garlic must never heal
	arena.player.hp = 50.0
	arena.player.evolved_weapons["garlic"] = false
	for _k in range(16):
		arena.weapon_runner.notify_enemy_killed("garlic", false)
	_assert_eq(arena.player.hp, 50.0, "Unevolved Garlic must never trigger Soul Eater heal")

	# 3. Thunder Loop & Unholy Vespers area upgrades vs Lv 8 + La Borra Candelabrador parity
	var bible_evo_p: Dictionary = arena.weapon_runner._get_bible_params(8, true, 1.0, 0)
	var bible_base_p: Dictionary = arena.weapon_runner._get_bible_params(8, false, 1.0, 0)
	_assert_true(float(bible_evo_p["orbit_r"]) > float(bible_base_p["orbit_r"]), "Unholy Vespers orbit radius must exceed Lv8 King Bible")
	_assert_true(arena.weapon_runner._lightning_area(8) < 3.4, "Thunder Loop 3.4 area must strictly upgrade Lv8 Lightning Ring")

	# 4. Spoiler-free catalog & Chest 1/3/5 rolls
	for item in ItemCatalog.get_all_items():
		if item.kind == ItemCatalog.ItemKind.PASSIVE:
			_assert_true(not item.base_desc.to_lower().contains("evolv"), "Passive %s desc must not spoil evolution" % item.id)

	var roll_rng := RandomNumberGenerator.new()
	roll_rng.seed = 909
	var saw_t1: bool = false
	var saw_t3: bool = false
	var saw_t5: bool = false
	var w_test: Dictionary = {"whip": 8, "knife": 3}
	var e_test: Dictionary = {}
	var p_test: Dictionary = {"hollow_heart": 1, "bracer": 2}
	var wo: Array[String] = ["whip", "knife"]
	var po: Array[String] = ["hollow_heart", "bracer"]
	for _r in range(80):
		var res: Dictionary = ItemCatalog.roll_chest_rewards(w_test, e_test, p_test, wo, po, 2.0, roll_rng, true)
		var tier: int = int(res.get("tier", 1))
		if tier == 1: saw_t1 = true
		elif tier == 3: saw_t3 = true
		elif tier == 5: saw_t5 = true
		_assert_true(bool(res.get("has_evolution", false)), "Eligible chest roll must trigger Whip evolution")
		var rw: Array = res.get("rewards", []) as Array
		_assert_eq(str(rw[0].get("base_weapon_id", "")), "whip", "Evolution reward must carry fusion metadata")
	_assert_true(saw_t1 and saw_t3 and saw_t5, "Luck chest rolls should yield 1, 3, and 5 item jackpots")

	arena.queue_free()
	await process_frame


func _test_performance_benchmark_300_enemies() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(999)
	arena.wave_director.final_boss_spawned = true

	# Max out 6 weapons (full late-game stress: Holy Wand, Unholy Vespers, Soul Eater, La Borra, Death Spiral, NO FUTURE)
	for wid in ["magic_wand", "king_bible", "garlic", "santa_water", "axe", "runetracer"]:
		for _l in range(8):
			arena.player.apply_item_upgrade(wid)
		arena.player.evolve_weapon(wid)

	arena.enemies.clear()
	var base_children: int = arena.get_child_count()
	for i in range(300):
		var a: float = TAU * float(i) / 300.0
		var r: float = 120.0 + float((i % 7) * 55)
		arena.spawn_enemy(i % 10, Vector2.from_angle(a) * r, 3.0, 1.0, 0.0)
	for j in range(400):
		var ga: float = TAU * float(j) / 400.0
		arena.spawn_xp_gem(Vector2.from_angle(ga) * 240.0, 1)

	# Verify zero per-entity Node2Ds added for 300 enemies + 400 gems
	_assert_eq(arena.get_child_count(), base_children, "Spawning 300 enemies + 400 gems must add zero scene tree children")

	var t0: int = Time.get_ticks_usec()
	for _frame in range(120):
		arena.step_simulation(1.0 / 60.0)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms: float = elapsed_ms / 120.0
	print("BENCHMARK (300 enemies + 400 gems + 6 evolved weapons): %.2f ms/frame (total 120 frames = %.1f ms)" % [avg_ms, elapsed_ms])
	_assert_true(avg_ms < 8.0, "300-enemy step_simulation average frame time too slow: %.2f ms" % avg_ms)

	arena.queue_free()
	await process_frame


func _test_whip_wave_and_lightning_ring_safety() -> void:
	var arena: Node2D = CombatArenaScript.new()
	root.add_child(arena)
	await process_frame
	arena.reset_run(850)

	# 1. Dual-phase Whip: close lash + forward crescent wave must never double-hit same enemy
	arena.enemies.clear()
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["whip"] = 1
	arena.player.weapon_order.append("whip")
	var close_e: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(85.0, 0.0), 3.0, 0.0, 0.0)
	var mid_e: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(210.0, 0.0), 3.0, 0.0, 0.0)
	arena.spatial_grid.rebuild(arena.enemies)
	var c0: float = close_e.hp
	var m0: float = mid_e.hp

	arena.weapon_runner._trigger_whip_slash(arena.player, arena.enemies, arena.spatial_grid, 0.0, 94.0, 0.62, 20.0, 0.0, false, true, 1.0, 1.0, false)
	_assert_true(absf(close_e.hp - (c0 - 20.0)) < 0.01, "Close lash must hit inner enemy for exact 20 dmg (hp=%s)" % str(close_e.hp))
	_assert_true(absf(mid_e.hp - m0) < 0.01, "Close lash must not hit 210px target before wave arrives (hp=%s)" % str(mid_e.hp))

	arena.weapon_runner._cooldowns["whip"] = 99.0
	for _f in range(36):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(absf(close_e.hp - (c0 - 20.0)) < 0.01, "Traveling crescent wave must NOT double-hit enemy already hit by close lash (hp=%s)" % str(close_e.hp))
	_assert_true(absf(mid_e.hp - (m0 - 20.0)) < 0.01, "Traveling crescent wave must pierce & hit 210px target once (hp=%s)" % str(mid_e.hp))

	# 2. Hybrid aiming: forward cone when clear, <145px auto-peel when flanked behind
	arena.enemies.clear()
	arena.spatial_grid.rebuild(arena.enemies)
	arena.player.position = Vector2.ZERO
	arena.player.facing_dir = Vector2.RIGHT
	arena.player.last_velocity = Vector2(140.0, 0.0)
	arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(230.0, 15.0), 50.0, 0.0, 0.0)
	arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(-210.0, 0.0), 50.0, 0.0, 0.0)
	arena.spatial_grid.rebuild(arena.enemies)
	var fwd_ang: float = arena.weapon_runner._pick_whip_hybrid_primary_angle(arena.player, arena.enemies, arena.spatial_grid, 380.0)
	_assert_true(cos(fwd_ang) > 0.7, "Hybrid aim should cut forward cone when <145px perimeter is clear (ang=%s)" % str(fwd_ang))

	arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, Vector2(-110.0, 0.0), 50.0, 0.0, 0.0)
	arena.spatial_grid.rebuild(arena.enemies)
	var peel_ang: float = arena.weapon_runner._pick_whip_hybrid_primary_angle(arena.player, arena.enemies, arena.spatial_grid, 380.0)
	_assert_true(cos(peel_ang) < -0.7, "Hybrid aim must auto-peel immediate threat inside 145px (ang=%s)" % str(peel_ang))

	# 3. Bracer speed scales crescent wave velocity meaningfully
	arena.weapon_runner._projs.clear()
	arena.weapon_runner._trigger_whip_slash(arena.player, arena.enemies, arena.spatial_grid, 0.0, 94.0, 0.62, 20.0, 0.0, false, true, 1.0, 1.0, false)
	var base_wave_spd: float = arena.weapon_runner._projs[arena.weapon_runner._projs.size() - 1].vel.length()
	arena.weapon_runner._trigger_whip_slash(arena.player, arena.enemies, arena.spatial_grid, 0.0, 94.0, 0.62, 20.0, 0.0, false, true, 1.4, 1.0, false)
	var fast_wave_spd: float = arena.weapon_runner._projs[arena.weapon_runner._projs.size() - 1].vel.length()
	_assert_true(fast_wave_spd > base_wave_spd + 30.0, "Bracer Speed multiplier must increase whip wave travel speed")

	# 4. Lightning Ring / Thunder Loop multi-bolt strike must never clobber _vis_cand_indices
	arena.reset_run(851)
	arena.enemies.clear()
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	arena.player.weapons["lightning_ring"] = 8
	arena.player.evolved_weapons["lightning_ring"] = true
	arena.player.weapon_order.append("lightning_ring")
	arena.weapon_runner._cooldowns["lightning_ring"] = 0.01
	for k in range(40):
		var a: float = TAU * float(k) / 40.0
		arena.spawn_enemy(GameBalance.EnemyKind.BAT, Vector2.from_angle(a) * 180.0, 10.0, 0.0, 0.0)
	for _s in range(25):
		arena.step_simulation(1.0 / 60.0)
	_assert_true(arena.total_damage_dealt > 0.0, "Evolved Thunder Loop multi-strike must execute cleanly with zero index errors")

	# 5. Blood Acolyte locked aim telegraph + high-contrast orb z-ordering
	arena.reset_run(852)
	arena.enemies.clear()
	arena.player.weapons.clear()
	arena.player.weapon_order.clear()
	var aco: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.BLOOD_ACOLYTE, Vector2(240.0, 0.0), 1.0, 1.0, 1.0)
	aco._cast_cooldown = 0.02
	arena.step_simulation(0.05)
	_assert_true(aco.has_active_telegraph(), "Blood Acolyte in cast range must expose visible aim telegraph")
	for _ac in range(20):
		arena.step_simulation(0.05)
	_assert_true(arena.enemy_orbs.size() >= 1, "Blood Acolyte must spawn orb after locked cast windup")
	_assert_true(arena.batch_renderer._orbs_mm.z_index >= 20, "Enemy orbs must render above particles & floating text")

	arena.queue_free()
	await process_frame


func _test_soundbank_psychology_and_ambient_music() -> void:
	var sb := SoundBankScript.new()
	root.add_child(sb)
	await process_frame

	_assert_true(sb.init_duration_ms < 250.0, "SoundBank synthesis must initialize fast without lag (got %.1f ms)" % sb.init_duration_ms)
	for sfx_id in [
		"xp", "hit", "kill", "slash_whoosh", "hurt", "shoot", "nova", "level_up",
		"blade_flick", "heavy_heave", "flame_cast", "thunder_zap", "enemy_cast",
		"heal", "ui_hover", "ui_confirm", "victory", "defeat",
		"chest_open", "chest_drum", "chest_surge", "chest_burst", "chest_tick", "chest_lock",
		"chest_fanfare_1", "chest_fanfare_3", "chest_fanfare_5", "evo_riser", "evo_fusion"
	]:
		_assert_true(sb.has_sound(sfx_id), "SoundBank must bake SFX '%s'" % sfx_id)

	# Debounce verification: rapid burst of 10 hits inside 1 ms only plays 1 voice
	sb.played_count = 0
	sb.debounced_count = 0
	for _i in range(10):
		sb.play("hit")
	_assert_eq(sb.played_count, 1, "Micro-debounce must allow first 'hit' and suppress buzz burst")
	_assert_eq(sb.debounced_count, 9, "Micro-debounce must suppress 9 back-to-back 'hit' triggers")

	# Pentatonic XP scale climbing verification
	sb.play("xp")
	var xp_p0: float = sb.last_xp_pitch
	OS.delay_msec(60)
	sb.play("xp")
	var xp_p1: float = sb.last_xp_pitch
	_assert_true(absf(xp_p0 - SoundBankScript.XP_PENTATONIC[0]) < 0.001, "First XP chime must start on tonic C5")
	_assert_true(absf(xp_p1 - SoundBankScript.XP_PENTATONIC[1]) < 0.001, "Second XP chime inside streak must climb to D5 pentatonic ratio")

	# Seamless ambient music startup + phrase continuity + ducking + mute check
	for _m in range(6):
		sb.update_music(0.25)
	_assert_true(sb.get_active_music_voices() > 0, "Ambient music sequencer must awaken cleanly with warm chord voices after intro rest")
	var zero_voice_frames: int = 0
	for _c in range(60): # 15 seconds across phrase boundaries
		sb.update_music(0.25)
		if sb.get_active_music_voices() == 0:
			zero_voice_frames += 1
	_assert_true(zero_voice_frames <= 3, "Music phrase transitions must avoid long silent gaps (silent steps=%d)" % zero_voice_frames)

	sb.set_music_duck(-11.0, true)
	for _d in range(8):
		sb.update_music(0.20)
	_assert_true(sb.get_music_duck_db() < -8.0, "Modal ducking must attenuate Music bus volume (got %.1f dB)" % sb.get_music_duck_db())
	_assert_true(sb.get_music_bus_cutoff_hz() < 2600.0, "Modal ducking must lower Music LPF cutoff smoothly")

	_assert_true(sb.toggle_mute(), "toggle_mute must switch muted=true")
	_assert_eq(sb.get_active_music_voices(), 0, "Muting must silence active music voices immediately")

	sb.queue_free()
	await process_frame
