extends Control

const ItemIconScript = preload("res://scripts/ui/item_icon.gd")

signal closed

enum ModalPhase {
	IDLE,
	ANTICIPATION,
	SPINNING,
	FUSING,
	REVEALED,
}


class Spark extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var color: Color = Color.GOLD
	var radius: float = 3.0
	var life: float = 0.7
	var max_life: float = 0.7
	var gravity: float = 160.0


class ShockRing extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 10.0
	var max_radius: float = 240.0
	var color: Color = Color.GOLD
	var life: float = 0.45
	var max_life: float = 0.45


class ScrollReel extends RefCounted:
	var frame: PanelContainer
	var frame_style: StyleBoxFlat
	var strip: Control
	var icons: Array[Control] = [] # 3 stacked icons [top, mid, bot]
	var scroll_px: float = 0.0
	var lock_time: float = 1.0
	var locked: bool = false
	var target_idx: int = 0
	var bounce_timer: float = 0.0
	var cursor: int = 0


var sound_bank: Node = null

var _phase: int = ModalPhase.IDLE
var _panel: PanelContainer
var _panel_base_pos: Vector2 = Vector2.ZERO
var _panel_style: StyleBoxFlat
var _tier_label: Label
var _sub_banner: Label
var _chest_box: Control
var _reels_hbox: HBoxContainer
var _fusion_box: Control
var _fusion_draw_layer: Control
var _fusion_left_icon: Control
var _fusion_right_icon: Control
var _fusion_result_icon: Control
var _fusion_title: Label
var _rewards_vbox: VBoxContainer
var _action_btn: Button
var _rays_canvas: Control
var _fx_canvas: Control
var _flash_rect: ColorRect

var _tier: int = 1
var _tier_title: String = "TREASURE CHEST"
var _has_evo: bool = false
var _rewards: Array[Dictionary] = []
var _reel_pool: Array[Dictionary] = []
var _reels: Array[ScrollReel] = []

var _anticipation_elapsed: float = 0.0
var _anticipation_dur: float = 1.35
var _anticipation_stage: int = 0 # 0 cyan, 1 silver surge, 2 gold inferno
var _drum_timer: float = 0.0
var _drum_pitch: float = 0.78

var _spin_elapsed: float = 0.0
var _tick_sfx_timer: float = 0.0
var _fusion_elapsed: float = 0.0
var _fusion_flashed: bool = false
var _glow_phase: float = 0.0
var _chest_lid_open: float = 0.0
var _flash_alpha: float = 0.0
var _flash_color: Color = Color(1.0, 0.94, 0.72)

var _sparks: Array[Spark] = []
var _rings: Array[ShockRing] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.06, 0.88)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	_rays_canvas = Control.new()
	_rays_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rays_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays_canvas.draw.connect(_draw_rays)
	add_child(_rays_canvas)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(540.0, 340.0)
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.07, 0.09, 0.15, 0.98)
	_panel_style.border_color = Color(0.42, 0.84, 1.0, 0.95)
	_panel_style.set_border_width_all(3)
	_panel_style.set_corner_radius_all(16)
	_panel_style.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", _panel_style)
	center.add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(outer)

	_tier_label = Label.new()
	_tier_label.text = "MYSTERIOUS CHEST"
	_tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tier_label.add_theme_font_size_override("font_size", 28)
	_tier_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	outer.add_child(_tier_label)

	_sub_banner = Label.new()
	_sub_banner.text = ""
	_sub_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_banner.add_theme_font_size_override("font_size", 14)
	_sub_banner.add_theme_color_override("font_color", Color(0.74, 0.86, 0.98))
	outer.add_child(_sub_banner)

	# Animated Chest Illustration Stage (shakes during ANTICIPATION, pops open on SPINNING!)
	_chest_box = Control.new()
	_chest_box.custom_minimum_size = Vector2(240.0, 118.0)
	_chest_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_chest_box.draw.connect(_draw_animated_chest)
	outer.add_child(_chest_box)

	# Vertical scrolling Slot-Machine Reel strip
	_reels_hbox = HBoxContainer.new()
	_reels_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_reels_hbox.add_theme_constant_override("separation", 14)
	outer.add_child(_reels_hbox)

	# Evolution Fusion Stage (visible during FUSING)
	_fusion_box = Control.new()
	_fusion_box.custom_minimum_size = Vector2(360.0, 96.0)
	_fusion_box.visible = false
	outer.add_child(_fusion_box)

	_fusion_draw_layer = Control.new()
	_fusion_draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fusion_draw_layer.draw.connect(_draw_fusion_stage)
	_fusion_box.add_child(_fusion_draw_layer)

	_fusion_left_icon = ItemIconScript.new()
	_fusion_box.add_child(_fusion_left_icon)

	_fusion_right_icon = ItemIconScript.new()
	_fusion_box.add_child(_fusion_right_icon)

	_fusion_result_icon = ItemIconScript.new()
	_fusion_result_icon.visible = false
	_fusion_box.add_child(_fusion_result_icon)

	_fusion_title = Label.new()
	_fusion_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fusion_title.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_fusion_title.offset_top = -22.0
	_fusion_title.add_theme_font_size_override("font_size", 16)
	_fusion_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.34))
	_fusion_box.add_child(_fusion_title)

	_rewards_vbox = VBoxContainer.new()
	_rewards_vbox.add_theme_constant_override("separation", 8)
	_rewards_vbox.visible = false
	outer.add_child(_rewards_vbox)

	_action_btn = Button.new()
	_action_btn.text = "Skip (Space)"
	_action_btn.custom_minimum_size = Vector2(220.0, 42.0)
	_action_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_btn.focus_mode = Control.FOCUS_NONE
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(1.0, 0.80, 0.24)
	b_style.set_corner_radius_all(8)
	b_style.set_content_margin_all(10)
	_action_btn.add_theme_stylebox_override("normal", b_style)
	_action_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04))
	_action_btn.add_theme_font_size_override("font_size", 15)
	_action_btn.pressed.connect(handle_confirm_input)
	outer.add_child(_action_btn)

	_fx_canvas = Control.new()
	_fx_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_canvas.draw.connect(_draw_fx)
	add_child(_fx_canvas)

	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1.0, 0.94, 0.72, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)


func open_chest_bundle(bundle: Dictionary, skip_anim: bool = false) -> void:
	_tier = int(bundle.get("tier", 1))
	_tier_title = str(bundle.get("tier_title", "TREASURE CHEST"))
	_has_evo = bool(bundle.get("has_evolution", false))
	_rewards.clear()
	var rw_raw: Array = bundle.get("rewards", []) as Array
	for item in rw_raw:
		_rewards.append(item as Dictionary)
	_reel_pool.clear()
	var rp_raw: Array = bundle.get("reel_pool", []) as Array
	for rp in rp_raw:
		_reel_pool.append(rp as Dictionary)
	if _reel_pool.is_empty():
		_reel_pool.append({"icon_id": "_coin_bag", "evolved": true})

	_build_reel_slots()
	_build_revealed_rows()
	_sparks.clear()
	_rings.clear()

	_anticipation_elapsed = 0.0
	_anticipation_dur = 2.45 if _tier >= 5 else (1.85 if _tier >= 3 else 1.25)
	_anticipation_stage = 0
	_drum_timer = 0.0
	_drum_pitch = 0.78
	_spin_elapsed = 0.0
	_tick_sfx_timer = 0.0
	_fusion_elapsed = 0.0
	_fusion_flashed = false
	_glow_phase = 0.0
	_chest_lid_open = 0.0
	_flash_alpha = 0.0
	visible = true

	if skip_anim:
		_enter_revealed_phase(false)
	else:
		_phase = ModalPhase.ANTICIPATION
		_panel.custom_minimum_size = Vector2(520.0, 340.0)
		_tier_label.text = "MYSTERIOUS CHEST"
		_tier_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
		_sub_banner.text = "Breaking seal..."
		_panel_style.border_color = Color(0.40, 0.84, 1.0, 0.95)
		_chest_box.visible = true
		_chest_box.custom_minimum_size = Vector2(240.0, 118.0)
		_reels_hbox.visible = false
		_fusion_box.visible = false
		_rewards_vbox.visible = false
		_action_btn.text = "Skip (Space)"
		_play_sfx("chest_open", 1.0, 4.0)


func open_rewards(rewards: Array) -> void:
	var rw: Array[Dictionary] = []
	for r in rewards:
		rw.append(r as Dictionary)
	open_chest_bundle({
		"tier": maxi(1, rw.size()),
		"tier_title": "GOLDEN JACKPOT ×5!" if rw.size() >= 5 else ("SILVER TRIPLE CHEST!" if rw.size() >= 3 else "TREASURE CHEST"),
		"has_evolution": false,
		"rewards": rw,
		"reel_pool": [{"icon_id": "_coin_bag", "evolved": true}],
	}, true)


func handle_confirm_input() -> void:
	if not visible:
		return
	if _phase == ModalPhase.ANTICIPATION or _phase == ModalPhase.SPINNING or _phase == ModalPhase.FUSING:
		_enter_revealed_phase(true)
	elif _phase == ModalPhase.REVEALED:
		close_and_emit()


func close_and_emit() -> void:
	if not visible:
		return
	if sound_bank != null and sound_bank.has_method("stop_group"):
		sound_bank.stop_group("chest")
	_phase = ModalPhase.IDLE
	visible = false
	closed.emit()


func hide_modal() -> void:
	if sound_bank != null and sound_bank.has_method("stop_group"):
		sound_bank.stop_group("chest")
	_phase = ModalPhase.IDLE
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return

	_glow_phase += delta * 7.5
	_step_sparks(delta)
	_step_rings(delta)

	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 2.4)
		_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha)
	else:
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)

	match _phase:
		ModalPhase.ANTICIPATION:
			_step_anticipation(delta)
		ModalPhase.SPINNING:
			_step_spinning(delta)
		ModalPhase.FUSING:
			_step_fusing(delta)
		ModalPhase.REVEALED:
			if _tier >= 5 or _has_evo:
				_panel_style.border_color = Color(1.0, 0.80 + 0.16 * sin(_glow_phase), 0.24 + 0.18 * cos(_glow_phase), 0.98)

	_chest_box.queue_redraw()
	_rays_canvas.queue_redraw()
	_fx_canvas.queue_redraw()


func _step_anticipation(delta: float) -> void:
	_anticipation_elapsed += delta
	var p: float = clampf(_anticipation_elapsed / maxf(0.1, _anticipation_dur), 0.0, 1.0)

	# Fake-out escalating surges! Silver surge at ~0.95s, Golden Inferno at ~1.65s!
	if _tier >= 3 and _anticipation_stage < 1 and _anticipation_elapsed >= 0.85:
		_anticipation_stage = 1
		_tier_label.text = "SURGING RADIANCE..."
		_tier_label.add_theme_color_override("font_color", Color(0.68, 0.94, 1.0))
		_sub_banner.text = "Multiple treasures awakening!"
		_panel_style.border_color = Color(0.68, 0.94, 1.0, 0.98)
		_trigger_flash(Color(0.70, 0.95, 1.0), 0.35)
		_spawn_ring(size * 0.5, 210.0, Color(0.65, 0.95, 1.0))
		_spawn_modal_sparks(size * 0.5, 22, Color(0.65, 0.95, 1.0), 320.0)
		_play_sfx("chest_surge", 1.0, 4.5)

	if _tier >= 5 and _anticipation_stage < 2 and _anticipation_elapsed >= 1.65:
		_anticipation_stage = 2
		_tier_label.text = "INCREDIBLE FORTUNE!!"
		_tier_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
		_sub_banner.text = "GOLD JACKPOT INCOMING!!"
		_panel_style.border_color = Color(1.0, 0.84, 0.24, 1.0)
		_trigger_flash(Color(1.0, 0.90, 0.45), 0.55)
		_spawn_ring(size * 0.5, 320.0, Color(1.0, 0.84, 0.28))
		_spawn_modal_sparks(size * 0.5, 48, Color(1.0, 0.84, 0.28), 440.0)
		_play_sfx("chest_surge", 1.26, 6.0)
	elif _tier == 1 and _has_evo and _anticipation_stage < 1 and _anticipation_elapsed >= 0.72:
		_anticipation_stage = 1
		_tier_label.text = "RESONATING SEAL..."
		_tier_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.30))
		_sub_banner.text = "Evolution energy stirs inside!"
		_panel_style.border_color = Color(1.0, 0.82, 0.28, 0.98)
		_trigger_flash(Color(1.0, 0.86, 0.34), 0.30)
		_play_sfx("chest_surge", 1.12, 4.5)

	# Accelerating tension drumroll building pitch all the way to lid burst!
	_drum_timer -= delta
	if _drum_timer <= 0.0:
		var interval: float = lerpf(0.145, 0.036, p * p)
		_drum_timer = interval
		_drum_pitch = lerpf(0.78, 1.72, p)
		_play_sfx("chest_drum", _drum_pitch, lerpf(1.0, 5.0, p))
		if p > 0.35:
			_spawn_modal_sparks(size * 0.5 + Vector2(_rng.randf_range(-34.0, 34.0), -10.0), 2, _stage_color(), 220.0)

	# Chest vibration + lid rattle builds exponentially
	_chest_lid_open = pow(p, 3.0) * 0.16

	if _anticipation_elapsed >= _anticipation_dur:
		_burst_open_into_spinning()


func _burst_open_into_spinning() -> void:
	_phase = ModalPhase.SPINNING
	_spin_elapsed = 0.0
	_tick_sfx_timer = 0.0
	_chest_lid_open = 1.0

	var tier_col: Color = _tier_accent_color()
	_trigger_flash(tier_col, 0.65 if _tier >= 5 else 0.45)
	_spawn_ring(size * 0.5, 360.0 if _tier >= 5 else 240.0, tier_col)
	_spawn_modal_sparks(size * 0.5 + Vector2(0.0, -30.0), 68 if _tier >= 5 else (38 if _tier >= 3 else 20), tier_col, 420.0)
	_play_sfx("chest_burst", 1.0, 6.0)

	_tier_label.text = _tier_title
	_tier_label.add_theme_color_override("font_color", tier_col)
	_panel_style.border_color = tier_col
	_sub_banner.text = "Spinning %d-Item Jackpot Reels..." % _tier if _tier > 1 else "Spinning Reward Reel..."
	_panel.custom_minimum_size = Vector2(580.0 if _tier >= 5 else 500.0, 340.0)
	_chest_box.custom_minimum_size = Vector2(200.0, 64.0)
	_reels_hbox.visible = true


func _step_spinning(delta: float) -> void:
	_spin_elapsed += delta
	var unlocked_any: bool = false
	var all_just_finished: bool = false

	# Real mechanical slot-wheel ticks: fast clicking decaying smoothly as final reel slows!
	var last_lock_t: float = _reels[_reels.size() - 1].lock_time if not _reels.is_empty() else 1.25
	var overall_p: float = clampf(_spin_elapsed / maxf(0.1, last_lock_t), 0.0, 1.0)
	_tick_sfx_timer -= delta
	if _tick_sfx_timer <= 0.0 and overall_p < 1.0:
		var tick_int: float = lerpf(0.042, 0.135, overall_p * overall_p)
		_tick_sfx_timer = tick_int
		var pitch: float = lerpf(1.25, 0.92, overall_p) + float(_tier) * 0.04
		_play_sfx("chest_tick", pitch, 2.5)

	var step_h: float = 68.0
	for i in range(_reels.size()):
		var rl: ScrollReel = _reels[i]
		if rl.locked:
			if rl.bounce_timer > 0.0:
				rl.bounce_timer = maxf(0.0, rl.bounce_timer - delta * 6.0)
				var b_off: float = sin(rl.bounce_timer * PI) * 8.0
				_position_reel_icons(rl, b_off)
			continue

		if _spin_elapsed >= rl.lock_time:
			rl.locked = true
			rl.scroll_px = 0.0
			rl.bounce_timer = 1.0
			all_just_finished = true
			_snap_reel_to_target(rl)
			var lock_col: Color = Color(1.0, 0.84, 0.28) if (_tier >= 5 or bool(_rewards[i].get("evolved", false))) else Color(0.55, 0.92, 1.0)
			rl.frame_style.border_color = lock_col
			rl.frame_style.bg_color = Color(0.14, 0.17, 0.26, 0.98)
			_play_sfx("chest_lock", 1.0 + float(i) * 0.10, 4.5)
			var rx: float = size.x * 0.5 + (float(i) - float(_reels.size() - 1) * 0.5) * 86.0
			_spawn_modal_sparks(Vector2(rx, size.y * 0.5 + 10.0), 16, lock_col, 280.0)
			_spawn_ring(Vector2(rx, size.y * 0.5 + 10.0), 90.0, lock_col)
		else:
			unlocked_any = true
			var local_p: float = clampf(_spin_elapsed / maxf(0.1, rl.lock_time), 0.0, 1.0)
			var vel_px: float = lerpf(980.0, 175.0, local_p * local_p)
			rl.scroll_px += vel_px * delta
			while rl.scroll_px >= step_h:
				rl.scroll_px -= step_h
				rl.cursor = (rl.cursor + 1) % _reel_pool.size()
				_refresh_reel_strip_icons(rl)
			_position_reel_icons(rl, rl.scroll_px)

	if not unlocked_any and (all_just_finished or _spin_elapsed >= last_lock_t + 0.25):
		if _has_evo:
			_start_fusion_phase()
		else:
			_enter_revealed_phase(true)


func _start_fusion_phase() -> void:
	_phase = ModalPhase.FUSING
	_fusion_elapsed = 0.0
	_fusion_flashed = false
	for rl in _reels:
		if not rl.locked:
			rl.locked = true
			_snap_reel_to_target(rl)

	var evo_reward: Dictionary = {}
	for r in _rewards:
		if str(r.get("action", "")) == "evolve":
			evo_reward = r
			break

	var w_id: String = str(evo_reward.get("base_weapon_id", ""))
	var p_id: String = str(evo_reward.get("required_passive_id", ""))

	_fusion_left_icon.configure(w_id, false, 56.0)
	_fusion_right_icon.configure(p_id, false, 56.0)
	_fusion_result_icon.configure(w_id, true, 72.0)
	_fusion_left_icon.visible = true
	_fusion_right_icon.visible = true
	_fusion_result_icon.visible = false
	_fusion_title.text = "%s + %s..." % [str(evo_reward.get("base_title", "")), str(evo_reward.get("required_passive_title", ""))]
	_chest_box.visible = false
	_fusion_box.visible = true
	_sub_banner.text = "RESONANCE DETECTED!"
	_play_sfx("evo_riser", 1.0, 5.0)


func _step_fusing(delta: float) -> void:
	_fusion_elapsed += delta
	var bw: float = _fusion_box.size.x if _fusion_box.size.x > 10.0 else 360.0
	var cx: float = bw * 0.5
	var cy: float = 34.0

	if _fusion_elapsed < 1.05:
		var t: float = clampf(_fusion_elapsed / 1.05, 0.0, 1.0)
		var ease_t: float = t * t * (3.0 - 2.0 * t)
		var gap: float = lerpf(126.0, 18.0, ease_t)
		var wobble: float = sin(t * TAU * 3.0) * (1.0 - t) * 8.0
		_fusion_left_icon.position = Vector2(cx - gap - 28.0, cy - 28.0 + wobble)
		_fusion_right_icon.position = Vector2(cx + gap - 28.0, cy - 28.0 - wobble)
	else:
		if not _fusion_flashed:
			_fusion_flashed = true
			_fusion_left_icon.visible = false
			_fusion_right_icon.visible = false
			_fusion_result_icon.visible = true
			_fusion_result_icon.position = Vector2(cx - 36.0, cy - 36.0)
			for r in _rewards:
				if str(r.get("action", "")) == "evolve":
					_fusion_title.text = "%s  —  EVOLVED!" % str(r.get("evolved_title", ""))
					break
			_trigger_flash(Color(1.0, 0.94, 0.65), 0.72)
			_play_sfx("evo_fusion", 1.0, 6.5)
			_spawn_ring(size * 0.5, 340.0, Color(1.0, 0.86, 0.30))
			_spawn_modal_sparks(size * 0.5, 64, Color(1.0, 0.86, 0.30), 420.0)

	_fusion_draw_layer.queue_redraw()
	if _fusion_elapsed >= 1.95:
		_enter_revealed_phase(true)


func _enter_revealed_phase(play_climax_sfx: bool) -> void:
	if sound_bank != null and sound_bank.has_method("stop_group"):
		sound_bank.stop_group("chest")
	_phase = ModalPhase.REVEALED
	_chest_lid_open = 1.0

	var tier_col: Color = _tier_accent_color()
	_tier_label.text = _tier_title
	_tier_label.add_theme_color_override("font_color", tier_col)
	_panel_style.border_color = tier_col
	_panel.custom_minimum_size = Vector2(580.0 if _tier >= 5 else 500.0, 340.0)

	for i in range(_reels.size()):
		var rl: ScrollReel = _reels[i]
		rl.locked = true
		rl.scroll_px = 0.0
		var r: Dictionary = _rewards[i]
		rl.icons[1].configure(str(r.get("icon_id", "_coin_bag")), bool(r.get("evolved", false)), 62.0)
		_position_reel_icons(rl, 0.0)
		rl.frame_style.border_color = Color(1.0, 0.84, 0.28) if bool(r.get("evolved", false)) else Color(0.32, 0.78, 0.98)

	_chest_box.visible = false
	_fusion_box.visible = false
	_reels_hbox.visible = true
	_rewards_vbox.visible = true
	_action_btn.text = "Continue (Space)"
	_sub_banner.text = "JACKPOT UNLOCKED!" if _tier >= 5 else ("TRIPLE HAUL!" if _tier >= 3 else "REWARD CLAIMED")

	if play_climax_sfx:
		if _has_evo:
			_play_sfx("chest_fanfare_5" if _tier >= 5 else "chest_fanfare_3", 1.0, 5.5)
		elif _tier >= 5:
			_play_sfx("chest_fanfare_5", 1.0, 6.5)
		elif _tier >= 3:
			_play_sfx("chest_fanfare_3", 1.0, 5.5)
		else:
			_play_sfx("chest_fanfare_1", 1.0, 4.5)

	var spark_n: int = 84 if (_tier >= 5 or _has_evo) else (44 if _tier >= 3 else 22)
	_trigger_flash(tier_col, 0.50 if _tier >= 5 else 0.28)
	_spawn_ring(size * 0.5, 320.0 if _tier >= 5 else 210.0, tier_col)
	_spawn_modal_sparks(size * 0.5, spark_n, tier_col, 420.0 if _tier >= 5 else 300.0)


func _stage_color() -> Color:
	if _anticipation_stage >= 2:
		return Color(1.0, 0.86, 0.28)
	if _anticipation_stage == 1:
		return Color(0.65, 0.94, 1.0)
	return Color(0.40, 0.82, 0.98)


func _tier_accent_color() -> Color:
	if _tier >= 5 or _has_evo:
		return Color(1.0, 0.84, 0.28)
	if _tier >= 3:
		return Color(0.55, 0.90, 1.0)
	return Color(0.92, 0.76, 0.36)


func _build_reel_slots() -> void:
	for child in _reels_hbox.get_children():
		child.queue_free()
	_reels.clear()

	for i in range(_rewards.size()):
		var rl := ScrollReel.new()
		rl.target_idx = i
		rl.cursor = i % _reel_pool.size()
		rl.lock_time = 1.15 + float(i) * 0.58

		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(74.0, 82.0)
		var f_style := StyleBoxFlat.new()
		f_style.bg_color = Color(0.05, 0.07, 0.12, 0.96)
		f_style.border_color = Color(0.32, 0.42, 0.60, 0.85)
		f_style.set_border_width_all(2)
		f_style.set_corner_radius_all(8)
		f_style.set_content_margin_all(4)
		frame.add_theme_stylebox_override("panel", f_style)
		frame.clip_contents = true
		_reels_hbox.add_child(frame)

		var strip := Control.new()
		strip.custom_minimum_size = Vector2(62.0, 74.0)
		strip.clip_contents = true
		frame.add_child(strip)

		for s_idx in range(3):
			var ic: Control = ItemIconScript.new()
			strip.add_child(ic)
			rl.icons.append(ic)

		rl.frame = frame
		rl.frame_style = f_style
		rl.strip = strip
		_refresh_reel_strip_icons(rl)
		_position_reel_icons(rl, 0.0)
		_reels.append(rl)


func _refresh_reel_strip_icons(rl: ScrollReel) -> void:
	var n: int = _reel_pool.size()
	for k in range(3):
		var c: Dictionary = _reel_pool[(rl.cursor + 2 - k) % n]
		rl.icons[k].configure(str(c.get("icon_id", "")), bool(c.get("evolved", false)), 62.0)


func _snap_reel_to_target(rl: ScrollReel) -> void:
	var r: Dictionary = _rewards[rl.target_idx]
	var show_evo: bool = bool(r.get("evolved", false)) and str(r.get("action", "")) != "evolve"
	rl.icons[1].configure(str(r.get("icon_id", "_coin_bag")), show_evo, 62.0)
	_position_reel_icons(rl, 0.0)


func _position_reel_icons(rl: ScrollReel, y_off: float) -> void:
	var base_y: float = 6.0 + y_off
	rl.icons[0].position = Vector2(2.0, base_y - 68.0)
	rl.icons[1].position = Vector2(2.0, base_y)
	rl.icons[2].position = Vector2(2.0, base_y + 68.0)


func _build_revealed_rows() -> void:
	for child in _rewards_vbox.get_children():
		child.queue_free()

	for r in _rewards:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var icon: Control = ItemIconScript.new()
		icon.configure(str(r.get("icon_id", "")), bool(r.get("evolved", false)), 44.0)
		row.add_child(icon)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)

		var head := Label.new()
		head.text = "%s  —  %s" % [str(r.get("title", "")), str(r.get("subtitle", ""))]
		head.add_theme_font_size_override("font_size", 16)
		head.add_theme_color_override(
			"font_color",
			Color(1.0, 0.86, 0.34) if bool(r.get("evolved", false)) else Color(0.92, 0.96, 1.0)
		)
		col.add_child(head)

		var desc := Label.new()
		desc.text = str(r.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color(0.76, 0.82, 0.92))
		col.add_child(desc)

		_rewards_vbox.add_child(row)


func _draw_animated_chest() -> void:
	if not _chest_box.visible:
		return
	var c := _chest_box.size * 0.5
	var glow_col: Color = _tier_accent_color() if _phase != ModalPhase.ANTICIPATION else _stage_color()

	var shake_off := Vector2.ZERO
	var scl: float = 1.0
	if _phase == ModalPhase.ANTICIPATION:
		var p: float = clampf(_anticipation_elapsed / maxf(0.1, _anticipation_dur), 0.0, 1.0)
		var amp: float = lerpf(1.5, 9.0, p * p)
		shake_off = Vector2(sin(_glow_phase * 5.3) * amp, cos(_glow_phase * 6.7) * amp * 0.65)
		scl = 1.0 + sin(_glow_phase * 4.0) * 0.04 + p * 0.14
	else:
		scl = 0.68
		c.y += 6.0

	var p0: Vector2 = c + shake_off
	# Radiating core aura behind chest
	_chest_box.draw_circle(p0, (54.0 + sin(_glow_phase) * 6.0) * scl, Color(glow_col.r, glow_col.g, glow_col.b, 0.22))
	_chest_box.draw_arc(p0, 48.0 * scl, 0.0, TAU, 32, Color(glow_col.r, glow_col.g, glow_col.b, 0.60), 2.2)

	var w: float = 68.0 * scl
	var h: float = 48.0 * scl
	var body := Rect2(p0 - Vector2(w * 0.5, h * 0.25), Vector2(w, h * 0.72))
	_chest_box.draw_rect(body, Color(0.32, 0.16, 0.10))
	_chest_box.draw_rect(body, glow_col, false, 2.4)

	# Light pouring out as lid lifts!
	if _chest_lid_open > 0.05:
		var beam_pts := PackedVector2Array([
			p0 + Vector2(-w * 0.42, -h * 0.25),
			p0 + Vector2(-w * 0.68, -h * (0.65 + _chest_lid_open * 0.85)),
			p0 + Vector2(w * 0.68, -h * (0.65 + _chest_lid_open * 0.85)),
			p0 + Vector2(w * 0.42, -h * 0.25),
		])
		_chest_box.draw_colored_polygon(beam_pts, Color(glow_col.r, glow_col.g, glow_col.b, 0.38 * _chest_lid_open))

	# Hinged Chest Lid
	var lid_lift: float = _chest_lid_open * h * 0.42
	var lid_rect := Rect2(p0 - Vector2(w * 0.53, h * 0.56 + lid_lift), Vector2(w * 1.06, h * 0.36))
	_chest_box.draw_rect(lid_rect, Color(0.46, 0.24, 0.14))
	_chest_box.draw_rect(lid_rect, glow_col, false, 2.4)

	# Clasp lock
	if _chest_lid_open < 0.5:
		var lock := Rect2(p0 + Vector2(-6.0 * scl, -h * 0.30 - lid_lift * 0.5), Vector2(12.0 * scl, 14.0 * scl))
		_chest_box.draw_rect(lock, Color(1.0, 0.90, 0.42))


func _draw_fusion_stage() -> void:
	if not _fusion_box.visible:
		return
	var bw: float = _fusion_box.size.x if _fusion_box.size.x > 10.0 else 360.0
	var center := Vector2(bw * 0.5, 34.0)
	if not _fusion_flashed:
		var t: float = clampf(_fusion_elapsed / 1.05, 0.0, 1.0)
		var lw: float = lerpf(2.0, 8.0, t)
		_fusion_draw_layer.draw_line(_fusion_left_icon.position + Vector2(28.0, 28.0), _fusion_right_icon.position + Vector2(28.0, 28.0), Color(1.0, 0.84, 0.34, 0.55 + 0.45 * t), lw)
		_fusion_draw_layer.draw_circle(center, 12.0 + t * 32.0, Color(1.0, 0.92, 0.56, 0.34 * t))
		_fusion_draw_layer.draw_arc(center, 20.0 + t * 42.0, 0.0, TAU, 28, Color(1.0, 0.84, 0.34, 0.5 * t), 2.2)
	else:
		var t_after: float = clampf((_fusion_elapsed - 1.05) / 0.65, 0.0, 1.0)
		_fusion_draw_layer.draw_arc(center, 36.0 + t_after * 64.0, 0.0, TAU, 32, Color(1.0, 0.86, 0.34, 1.0 - t_after), 3.5)


func _trigger_flash(col: Color, alpha: float) -> void:
	_flash_color = col
	_flash_alpha = maxf(_flash_alpha, alpha)


func _spawn_ring(origin: Vector2, max_r: float, col: Color) -> void:
	var rg := ShockRing.new()
	rg.pos = origin
	rg.radius = 12.0
	rg.max_radius = max_r
	rg.color = col
	rg.life = 0.48
	rg.max_life = 0.48
	_rings.append(rg)


func _step_rings(delta: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		var rg: ShockRing = _rings[i]
		rg.life -= delta
		if rg.life <= 0.0:
			_rings[i] = _rings[_rings.size() - 1]
			_rings.pop_back()
			continue
		var p: float = 1.0 - (rg.life / rg.max_life)
		rg.radius = lerpf(12.0, rg.max_radius, 1.0 - pow(1.0 - p, 2.0))


func _spawn_modal_sparks(origin: Vector2, count: int, base_col: Color, max_spd: float = 340.0) -> void:
	for _i in range(count):
		var sp := Spark.new()
		var a: float = _rng.randf_range(0.0, TAU)
		var spd: float = _rng.randf_range(85.0, max_spd)
		sp.pos = origin
		sp.vel = Vector2.from_angle(a) * spd
		sp.color = base_col.lightened(_rng.randf_range(0.0, 0.42))
		sp.radius = _rng.randf_range(2.4, 5.6)
		sp.life = _rng.randf_range(0.55, 1.20)
		sp.max_life = sp.life
		_sparks.append(sp)


func _step_sparks(delta: float) -> void:
	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Spark = _sparks[i]
		sp.pos += sp.vel * delta
		sp.vel *= 0.95
		sp.vel.y += sp.gravity * delta
		sp.life -= delta
		if sp.life <= 0.0:
			_sparks[i] = _sparks[_sparks.size() - 1]
			_sparks.pop_back()


func _draw_rays() -> void:
	if _phase == ModalPhase.ANTICIPATION or _phase == ModalPhase.SPINNING or (_phase == ModalPhase.REVEALED and (_tier >= 3 or _has_evo)):
		var center := size * 0.5
		var ray_col: Color = _stage_color() if _phase == ModalPhase.ANTICIPATION else _tier_accent_color()
		var ray_n: int = 16 if (_tier >= 5 or _has_evo) else 10
		var rot_spd: float = 0.42 if (_phase == ModalPhase.ANTICIPATION and _anticipation_stage >= 2) else 0.22
		var alpha: float = 0.14 if (_tier >= 5 or _phase == ModalPhase.ANTICIPATION) else 0.08
		for ray in range(ray_n):
			var a: float = _glow_phase * rot_spd + (TAU * float(ray) / float(ray_n))
			var p2: Vector2 = center + Vector2.from_angle(a) * 460.0
			_rays_canvas.draw_line(center, p2, Color(ray_col.r, ray_col.g, ray_col.b, alpha), 18.0)


func _draw_fx() -> void:
	for rg in _rings:
		var ar: float = clampf(rg.life / rg.max_life, 0.0, 1.0)
		_fx_canvas.draw_arc(rg.pos, rg.radius, 0.0, TAU, 36, Color(rg.color.r, rg.color.g, rg.color.b, ar * 0.85), 3.4 * ar + 1.0)

	for sp in _sparks:
		var a: float = clampf(sp.life / sp.max_life, 0.0, 1.0)
		_fx_canvas.draw_circle(sp.pos, sp.radius * a + 0.6, Color(sp.color.r, sp.color.g, sp.color.b, a))


func _play_sfx(sound_id: String, pitch: float, vol_db: float) -> void:
	if sound_bank != null and sound_bank.has_method("play"):
		sound_bank.play(sound_id, pitch, vol_db, "chest")
