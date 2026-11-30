extends Node2D

const SoundBankScript = preload("res://scripts/core/sound_bank.gd")
const CombatArenaScript = preload("res://scripts/systems/combat_arena.gd")
const GameBalance = preload("res://scripts/core/game_balance.gd")
const EnemyScript = preload("res://scripts/entities/enemy.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const LevelUpModalScript = preload("res://scripts/ui/level_up_modal.gd")
const ChestModalScript = preload("res://scripts/ui/chest_modal.gd")
const GameOverModalScript = preload("res://scripts/ui/game_over_modal.gd")

var sound_bank: SoundBankScript
var arena: Node2D
var hud: Control
var level_up_modal: Control
var chest_modal: Control
var game_over_modal: Control

var _screenshot_dir: String = ""
var _web_audio_unlocked: bool = not OS.has_feature("web")


func _ready() -> void:
	sound_bank = SoundBankScript.new()
	add_child(sound_bank)

	arena = CombatArenaScript.new()
	arena.sound_bank = sound_bank
	arena.stats_changed.connect(_sync_hud)
	arena.level_up_requested.connect(_on_level_up_requested)
	arena.chest_opened.connect(_on_chest_opened)
	arena.victory_triggered.connect(_on_victory)
	arena.game_over_triggered.connect(_on_game_over)
	add_child(arena)

	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	hud = HudScript.new()
	hud.mute_toggled.connect(_toggle_mute)
	ui_layer.add_child(hud)

	level_up_modal = LevelUpModalScript.new()
	level_up_modal.sound_bank = sound_bank
	level_up_modal.upgrade_chosen.connect(_on_upgrade_chosen)
	ui_layer.add_child(level_up_modal)

	chest_modal = ChestModalScript.new()
	chest_modal.sound_bank = sound_bank
	chest_modal.closed.connect(_on_chest_closed)
	ui_layer.add_child(chest_modal)

	game_over_modal = GameOverModalScript.new()
	game_over_modal.sound_bank = sound_bank
	game_over_modal.restart_requested.connect(_restart_run)
	game_over_modal.continue_endless_requested.connect(_continue_endless)
	ui_layer.add_child(game_over_modal)

	_sync_hud()

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-screenshots="):
			_screenshot_dir = arg.trim_prefix("--capture-screenshots=")
			call_deferred("_run_screenshot_capture")
			break


func _input(event: InputEvent) -> void:
	if _screenshot_dir != "":
		return

	if event is InputEventMouseMotion or event is InputEventMouseButton:
		if arena.state == CombatArenaScript.RunState.PLAYING:
			arena.player.set_cursor_target(arena.get_global_mouse_position())

	if not _web_audio_unlocked:
		var unlocked_gesture: bool = false
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			unlocked_gesture = true
		elif event is InputEventKey and (event as InputEventKey).pressed:
			unlocked_gesture = true
		elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			unlocked_gesture = true
		if unlocked_gesture:
			_web_audio_unlocked = true
			if OS.has_feature("web"):
				JavaScriptBridge.eval("if(window.GodotAudio&&GodotAudio.ctx&&GodotAudio.ctx.state!=='running'){GodotAudio.ctx.resume();}")
			sound_bank.reset_music_phrase()
			_sync_hud()

	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			match key_ev.keycode:
				KEY_ESCAPE:
					if arena.state == CombatArenaScript.RunState.PLAYING:
						arena.state = CombatArenaScript.RunState.PAUSED
						sound_bank.play("ui_confirm", 0.90, -2.0)
						_sync_music_state()
						_sync_hud()
					elif arena.state == CombatArenaScript.RunState.PAUSED:
						arena.state = CombatArenaScript.RunState.PLAYING
						sound_bank.play("ui_confirm", 1.12, -2.0)
						_sync_music_state()
						_sync_hud()
				KEY_M:
					arena.player.mouse_follow_enabled = not arena.player.mouse_follow_enabled
					_sync_hud()
				KEY_N:
					_toggle_mute()
				KEY_R:
					if arena.state == CombatArenaScript.RunState.PAUSED or arena.state == CombatArenaScript.RunState.GAME_OVER or arena.state == CombatArenaScript.RunState.VICTORY:
						_restart_run()
				KEY_SPACE, KEY_ENTER:
					if arena.state == CombatArenaScript.RunState.CHEST:
						chest_modal.handle_confirm_input()
				KEY_1:
					level_up_modal.pick_index(0)
				KEY_2:
					level_up_modal.pick_index(1)
				KEY_3:
					level_up_modal.pick_index(2)
				KEY_4:
					level_up_modal.pick_index(3)


func _process(delta: float) -> void:
	if _screenshot_dir != "":
		return

	_sync_music_state()
	if arena.state == CombatArenaScript.RunState.PLAYING:
		if arena.player.has_mouse_moved and arena.player.mouse_follow_enabled:
			arena.player.target_world_pos = arena.get_global_mouse_position()

		var kb := Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		)
		arena.step_simulation(minf(delta, 0.05), kb)


func _sync_music_state() -> void:
	if sound_bank == null or arena == null:
		return
	match arena.state:
		CombatArenaScript.RunState.PLAYING:
			sound_bank.set_music_duck(0.0, false)
		CombatArenaScript.RunState.VICTORY, CombatArenaScript.RunState.GAME_OVER:
			sound_bank.set_music_duck(-24.0, true)
		_:
			sound_bank.set_music_duck(-11.0, true)


func _sync_hud() -> void:
	if hud == null or arena == null:
		return
	var is_paused: bool = arena.state == CombatArenaScript.RunState.PAUSED
	hud.update_hud(arena, sound_bank.muted, is_paused, not _web_audio_unlocked)


func _toggle_mute() -> void:
	sound_bank.toggle_mute()
	_sync_hud()


func _on_level_up_requested(choices: Array) -> void:
	_sync_music_state()
	level_up_modal.open_choices(choices)


func _on_upgrade_chosen(item_id: String) -> void:
	arena.choose_upgrade(item_id)
	_sync_music_state()


func _on_chest_opened(bundle: Dictionary) -> void:
	_sync_music_state()
	chest_modal.open_chest_bundle(bundle)


func _on_chest_closed() -> void:
	arena.finish_chest_modal()
	_sync_music_state()


func _on_victory(summary: Dictionary) -> void:
	_sync_music_state()
	level_up_modal.close_modal()
	chest_modal.hide_modal()
	game_over_modal.show_summary(summary, true)


func _on_game_over(summary: Dictionary) -> void:
	_sync_music_state()
	level_up_modal.close_modal()
	chest_modal.hide_modal()
	game_over_modal.show_summary(summary, false)


func _continue_endless() -> void:
	game_over_modal.hide_modal()
	arena.continue_endless()
	_sync_music_state()


func _restart_run() -> void:
	level_up_modal.close_modal()
	chest_modal.hide_modal()
	game_over_modal.hide_modal()
	arena.reset_run(0)
	sound_bank.reset_music_phrase()
	_sync_music_state()
	_sync_hud()


func _run_screenshot_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_screenshot_dir)
	sound_bank.muted = true

	# Shot 1: Calm 0:00 opening with initial Bats, Magic Wand, minimal HUD + top-right slots
	arena.reset_run(12345)
	arena.player.set_cursor_target(Vector2(210.0, -70.0))
	for _step in range(36):
		arena.step_simulation(1.0 / 60.0)
		arena.player.set_cursor_target(arena.player.position + Vector2(180.0, -60.0))
	await _wait_and_save("01_early_combat.png")

	# Shot 2: Mid-run multi-weapon arsenal + Whip/Axe/Cross/Knife + new floor & batched horde
	for w in ["whip", "king_bible", "garlic", "santa_water", "cross"]:
		for _lvl in range(5):
			arena.player.apply_item_upgrade(w)
	for p_id in ["empty_tome", "spellbinder", "spinach", "wings", "attractorb", "clover"]:
		arena.player.apply_item_upgrade(p_id)
	for _mw in range(7):
		arena.player.apply_item_upgrade("magic_wand")
	arena.player.evolve_weapon("magic_wand")
	arena.elapsed_time = 495.0 # 08:15
	var ppos: Vector2 = arena.player.position
	arena.spawn_enemy(GameBalance.EnemyKind.WEREWOLF, ppos + Vector2(180.0, -50.0))
	arena.spawn_enemy(GameBalance.EnemyKind.WEREWOLF, ppos + Vector2(-190.0, 90.0))
	arena.spawn_enemy(GameBalance.EnemyKind.MUDMAN, ppos + Vector2(90.0, 140.0))
	arena.spawn_enemy(GameBalance.EnemyKind.BLOOD_ACOLYTE, ppos + Vector2(-180.0, -130.0))
	arena.spawn_enemy(GameBalance.EnemyKind.SKELETON, ppos + Vector2(40.0, -150.0))
	arena.spawn_chest(ppos + Vector2(140.0, 40.0), true)
	for _s2 in range(42):
		arena.step_simulation(1.0 / 60.0)
		arena.player.set_cursor_target(arena.player.position + Vector2(-175.0, 60.0))
	arena.weapon_runner._cooldowns["whip"] = 0.0
	arena.step_simulation(1.0 / 60.0)
	await _wait_and_save("02_mid_run_arsenal.png")

	# Shot 3: Level-Up modal with spoiler-free custom 48x48 item icons
	arena.player.add_xp(arena.player.xp_to_next)
	await _wait_and_save("03_level_up_icons.png")
	level_up_modal.pick_index(0)

	# Shot 4: 15:00 Dread Sovereign Final Boss fight + Boss HP bar
	arena.elapsed_time = 900.0
	var boss: EnemyScript = arena.spawn_enemy(GameBalance.EnemyKind.DREAD_SOVEREIGN, arena.player.position + Vector2(260.0, -30.0))
	boss.hp = boss.max_hp * 0.42 # Trigger Phase 2 visual & aura
	for _s3 in range(25):
		arena.step_simulation(1.0 / 60.0)
	await _wait_and_save("04_final_boss.png")

	# Shot 5: Live Evolution Fusion Stage (King Bible + Spellbinder -> Unholy Vespers)
	for _kb in range(3):
		arena.player.apply_item_upgrade("king_bible")
	arena.spawn_chest(arena.player.position, true)
	arena.step_simulation(1.0 / 60.0)
	chest_modal._start_fusion_phase()
	chest_modal._step_fusing(0.45)
	await _wait_and_save("05_chest_fusion.png")

	# Shot 6: Revealed Golden Jackpot x5 Chest Slot-Machine
	chest_modal.open_chest_bundle({
		"tier": 5,
		"tier_title": "GOLDEN JACKPOT ×5!",
		"has_evolution": true,
		"rewards": [
			{"action": "evolve", "icon_id": "king_bible", "title": "Unholy Vespers", "subtitle": "EVOLVED!", "desc": "Never stops orbiting around you.", "evolved": true},
			{"action": "evolve", "icon_id": "garlic", "title": "Soul Eater", "subtitle": "EVOLVED!", "desc": "Steals HP and grows stronger.", "evolved": true},
			{"action": "upgrade", "icon_id": "cross", "title": "Cross", "subtitle": "Lv 6", "desc": "Area +15%, Speed +25%.", "evolved": false},
			{"action": "upgrade", "icon_id": "santa_water", "title": "Santa Water", "subtitle": "Lv 6", "desc": "Drops +1 flask, Area +20%.", "evolved": false},
			{"action": "evolve", "icon_id": "whip", "title": "Bloody Tear", "subtitle": "EVOLVED!", "desc": "Vicious crits siphon 6 HP per swing.", "evolved": true},
		],
		"reel_pool": [{"icon_id": "whip", "evolved": true}],
	}, true)
	await _wait_and_save("06_chest_jackpot.png")
	chest_modal.close_and_emit()

	# Shot 7: Victory screen
	arena._on_weapon_damage_requested(arena.enemies.find(boss), 99999.0, Vector2.ZERO, true, "magic_wand")
	await _wait_and_save("07_victory.png")

	get_tree().quit(0)


func _wait_and_save(filename: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_screenshot_dir.path_join(filename))
