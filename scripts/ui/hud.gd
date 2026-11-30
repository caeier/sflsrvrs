extends Control

const GameBalance = preload("res://scripts/core/game_balance.gd")
const ItemCatalog = preload("res://scripts/core/item_catalog.gd")
const ItemIconScript = preload("res://scripts/ui/item_icon.gd")

signal mute_toggled

var _xp_bar: ProgressBar
var _level_label: Label
var _timer_label: Label
var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar
var _pause_center: CenterContainer
var _mute_badge: Label
var _web_audio_badge: Label

var _weapon_icons: Array[Control] = []
var _weapon_pills: Array[ColorRect] = []
var _weapon_lvl_labels: Array[Label] = []
var _passive_icons: Array[Control] = []
var _passive_pills: Array[ColorRect] = []
var _passive_lvl_labels: Array[Label] = []

var _last_xp: int = -1
var _last_xp_next: int = -1
var _last_level: int = -1
var _last_sec: int = -1
var _last_paused: bool = false
var _last_muted: bool = false
var _last_web_audio_hint: bool = false
var _last_boss_uid: int = -1
var _last_boss_hp: float = -1.0
var _last_inv_sig: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	# Full-width top XP bar
	_xp_bar = ProgressBar.new()
	_xp_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_xp_bar.offset_bottom = 16.0
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.05, 0.07, 0.11, 0.94)
	var xp_fill := StyleBoxFlat.new()
	xp_fill.bg_color = Color(0.24, 0.74, 0.96)
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	add_child(_xp_bar)

	# Level badge inside right edge of top XP bar
	_level_label = Label.new()
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_level_label.offset_left = -96.0
	_level_label.offset_right = -10.0
	_level_label.offset_top = 0.0
	_level_label.offset_bottom = 17.0
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.text = "LV 1"
	_level_label.add_theme_font_size_override("font_size", 11)
	_level_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_level_label)

	# Subtle [N] MUTED indicator tucked under top-left edge (hidden unless muted)
	_mute_badge = Label.new()
	_mute_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_mute_badge.offset_left = 12.0
	_mute_badge.offset_top = 22.0
	_mute_badge.text = "[N] MUTED"
	_mute_badge.visible = false
	_mute_badge.add_theme_font_size_override("font_size", 11)
	_mute_badge.add_theme_color_override("font_color", Color(0.90, 0.44, 0.50, 0.92))
	_mute_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mute_badge)

	# Subtle Web autoplay unlock prompt (disappears after first click/key)
	_web_audio_badge = Label.new()
	_web_audio_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_web_audio_badge.offset_top = -34.0
	_web_audio_badge.offset_bottom = -10.0
	_web_audio_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_web_audio_badge.text = "Click or press any key to unlock Web Audio"
	_web_audio_badge.visible = false
	_web_audio_badge.add_theme_font_size_override("font_size", 13)
	_web_audio_badge.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0, 0.88))
	_web_audio_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_web_audio_badge)

	# Top-right compact equipped 6 Weapons + 6 Passives icon grid
	var slots_vbox := VBoxContainer.new()
	slots_vbox.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	slots_vbox.offset_left = -200.0
	slots_vbox.offset_right = -10.0
	slots_vbox.offset_top = 22.0
	slots_vbox.offset_bottom = 86.0
	slots_vbox.add_theme_constant_override("separation", 4)
	slots_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(slots_vbox)

	var weapon_row := HBoxContainer.new()
	weapon_row.alignment = BoxContainer.ALIGNMENT_END
	weapon_row.add_theme_constant_override("separation", 4)
	weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_vbox.add_child(weapon_row)

	for _i in range(ItemCatalog.MAX_WEAPON_SLOTS):
		var slot := _create_slot_cell(28.0, _weapon_icons, _weapon_pills, _weapon_lvl_labels)
		weapon_row.add_child(slot)

	var passive_row := HBoxContainer.new()
	passive_row.alignment = BoxContainer.ALIGNMENT_END
	passive_row.add_theme_constant_override("separation", 4)
	passive_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_vbox.add_child(passive_row)

	for _j in range(ItemCatalog.MAX_PASSIVE_SLOTS):
		var slot_p := _create_slot_cell(24.0, _passive_icons, _passive_pills, _passive_lvl_labels)
		passive_row.add_child(slot_p)

	# Centered survival timer + conditional Boss HP bar
	var top_center := VBoxContainer.new()
	top_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_center.offset_top = 20.0
	top_center.offset_bottom = 112.0
	top_center.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_center.add_theme_constant_override("separation", 6)
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_center)

	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 28)
	_timer_label.add_theme_color_override("font_color", Color(0.91, 0.95, 1.0, 0.92))
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(_timer_label)

	_boss_box = VBoxContainer.new()
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.custom_minimum_size = Vector2(360.0, 0.0)
	_boss_box.add_theme_constant_override("separation", 2)
	_boss_box.visible = false
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(_boss_box)

	_boss_name_label = Label.new()
	_boss_name_label.text = "DREAD SOVEREIGN"
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_label.add_theme_font_size_override("font_size", 12)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.28))
	_boss_box.add_child(_boss_name_label)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.custom_minimum_size = Vector2(360.0, 10.0)
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color(0.16, 0.05, 0.09, 0.94)
	b_bg.set_corner_radius_all(3)
	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = Color(0.94, 0.26, 0.34)
	b_fill.set_corner_radius_all(3)
	_boss_hp_bar.add_theme_stylebox_override("background", b_bg)
	_boss_hp_bar.add_theme_stylebox_override("fill", b_fill)
	_boss_box.add_child(_boss_hp_bar)

	# Minimal Pause Overlay (only shown on Esc)
	_pause_center = CenterContainer.new()
	_pause_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_center.visible = false
	_pause_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pause_center)

	var pause_panel := PanelContainer.new()
	pause_panel.custom_minimum_size = Vector2(260.0, 88.0)
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.05, 0.07, 0.12, 0.94)
	p_style.border_color = Color(0.28, 0.76, 0.96, 0.85)
	p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(10)
	p_style.set_content_margin_all(20)
	pause_panel.add_theme_stylebox_override("panel", p_style)
	_pause_center.add_child(pause_panel)

	var p_title := Label.new()
	p_title.text = "PAUSED"
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_title.add_theme_font_size_override("font_size", 26)
	p_title.add_theme_color_override("font_color", Color(0.91, 0.96, 1.0))
	pause_panel.add_child(p_title)


func _create_slot_cell(sz: float, icon_list: Array[Control], pill_list: Array[ColorRect], lbl_list: Array[Label]) -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = Vector2(sz, sz)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon: Control = ItemIconScript.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.configure("", false, sz)
	cell.add_child(icon)
	icon_list.append(icon)

	var pill := ColorRect.new()
	pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pill.offset_left = -13.0
	pill.offset_top = -12.0
	pill.offset_right = 0.0
	pill.offset_bottom = 0.0
	pill.color = Color(0.04, 0.05, 0.08, 0.90)
	pill.visible = false
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(pill)
	pill_list.append(pill)

	var lvl := Label.new()
	lvl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lvl.text = ""
	lvl.add_theme_font_size_override("font_size", 9)
	lvl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lvl)
	lbl_list.append(lvl)

	return cell


func update_hud(arena: Node2D, is_muted: bool, is_paused: bool, show_web_audio_hint: bool = false) -> void:
	var p: Node2D = arena.player
	if p == null:
		return

	if _last_muted != is_muted:
		_last_muted = is_muted
		_mute_badge.visible = is_muted
	if _last_web_audio_hint != show_web_audio_hint:
		_last_web_audio_hint = show_web_audio_hint
		_web_audio_badge.visible = show_web_audio_hint and not is_muted

	if _last_xp_next != p.xp_to_next:
		_last_xp_next = p.xp_to_next
		_xp_bar.max_value = float(p.xp_to_next)
	if _last_xp != p.xp:
		_last_xp = p.xp
		_xp_bar.value = float(p.xp)
	if _last_level != p.level:
		_last_level = p.level
		_level_label.text = "LV %d" % p.level
	var cur_sec: int = maxi(0, int(floor(arena.elapsed_time)))
	if _last_sec != cur_sec:
		_last_sec = cur_sec
		_timer_label.text = GameBalance.format_time(arena.elapsed_time)
	if _last_paused != is_paused:
		_last_paused = is_paused
		_pause_center.visible = is_paused

	var sig: String = "%s|%s|%s|%s|%s" % [
		str(p.weapon_order),
		str(p.weapons),
		str(p.evolved_weapons),
		str(p.passive_order),
		str(p.passives),
	]
	if _last_inv_sig != sig:
		_last_inv_sig = sig
		for i in range(ItemCatalog.MAX_WEAPON_SLOTS):
			if i < p.weapon_order.size():
				var w_id: String = p.weapon_order[i]
				var evo: bool = bool(p.evolved_weapons.get(w_id, false))
				var lvl: int = int(p.weapons.get(w_id, 1))
				_weapon_icons[i].configure(w_id, evo, 28.0)
				_weapon_pills[i].visible = true
				_weapon_lvl_labels[i].text = "★" if evo else str(lvl)
				_weapon_lvl_labels[i].add_theme_color_override(
					"font_color",
					Color(1.0, 0.88, 0.34) if evo else Color(0.95, 0.98, 1.0)
				)
			else:
				_weapon_icons[i].configure("", false, 28.0)
				_weapon_pills[i].visible = false
				_weapon_lvl_labels[i].text = ""

		for j in range(ItemCatalog.MAX_PASSIVE_SLOTS):
			if j < p.passive_order.size():
				var p_id: String = p.passive_order[j]
				var plvl: int = int(p.passives.get(p_id, 1))
				_passive_icons[j].configure(p_id, false, 24.0)
				_passive_pills[j].visible = true
				_passive_lvl_labels[j].text = str(plvl)
			else:
				_passive_icons[j].configure("", false, 24.0)
				_passive_pills[j].visible = false
				_passive_lvl_labels[j].text = ""

	# Conditional Final Boss HP bar
	var boss: RefCounted = arena.active_final_boss
	if boss != null and bool(boss.get("alive")):
		var buid: int = int(boss.get("uid"))
		var bhp: float = float(boss.get("hp"))
		if _last_boss_uid != buid:
			_last_boss_uid = buid
			_boss_box.visible = true
			_boss_name_label.text = str(boss.get("display_name")).to_upper()
			_boss_hp_bar.max_value = float(boss.get("max_hp"))
			_last_boss_hp = -1.0
		if not is_equal_approx(_last_boss_hp, bhp):
			_last_boss_hp = bhp
			_boss_hp_bar.value = bhp
	elif _last_boss_uid != -1:
		_last_boss_uid = -1
		_last_boss_hp = -1.0
		_boss_box.visible = false
