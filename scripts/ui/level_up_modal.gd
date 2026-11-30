extends Control

const ItemCatalog = preload("res://scripts/core/item_catalog.gd")
const ItemIconScript = preload("res://scripts/ui/item_icon.gd")
const SoundBankScript = preload("res://scripts/core/sound_bank.gd")

signal upgrade_chosen(item_id: String)

var sound_bank: SoundBankScript = null

var _backdrop: ColorRect
var _cards_row: HBoxContainer
var _current_choices: Array[ItemCatalog.UpgradeChoice] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.04, 0.08, 0.76)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 20)
	wrapper.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(wrapper)

	var title := Label.new()
	title.text = "LEVEL UP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.42, 0.86, 1.0))
	wrapper.add_child(title)

	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 18)
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wrapper.add_child(_cards_row)


func open_choices(choices: Array) -> void:
	for child in _cards_row.get_children():
		child.queue_free()

	_current_choices.clear()
	for idx in range(choices.size()):
		var choice: ItemCatalog.UpgradeChoice = choices[idx] as ItemCatalog.UpgradeChoice
		if choice == null:
			continue
		_current_choices.append(choice)
		_cards_row.add_child(_make_card(idx, choice))

	visible = true


func close_modal() -> void:
	visible = false


func pick_index(idx: int) -> void:
	if not visible:
		return
	if idx < 0 or idx >= _current_choices.size():
		return
	var chosen_id: String = _current_choices[idx].item_id
	visible = false
	if sound_bank != null:
		sound_bank.play("ui_confirm", 1.0, -1.0)
	upgrade_chosen.emit(chosen_id)


func _make_card(idx: int, choice: ItemCatalog.UpgradeChoice) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(268.0, 224.0)
	btn.focus_mode = Control.FOCUS_NONE

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.11, 0.18, 0.96)
	normal.border_color = Color(choice.accent_color.r, choice.accent_color.g, choice.accent_color.b, 0.62)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)

	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.17, 0.27, 0.98)
	hover.border_color = choice.accent_color
	hover.set_border_width_all(3)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(vbox)

	# Top row: 48x48 ItemIcon + Category / Level / Title
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	var icon: Control = ItemIconScript.new()
	icon.configure(choice.icon_id, choice.is_evolution, 48.0)
	top_row.add_child(icon)

	var meta_col := VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", 2)
	meta_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(meta_col)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_col.add_child(badge_row)

	var cat := Label.new()
	cat.text = choice.category_label
	cat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat.add_theme_font_size_override("font_size", 11)
	cat.add_theme_color_override("font_color", choice.accent_color)
	badge_row.add_child(cat)

	var lvl_badge := Label.new()
	if choice.max_level > 0:
		lvl_badge.text = "NEW" if choice.current_level == 0 else "Lv %d -> %d" % [choice.current_level, choice.next_level]
	else:
		lvl_badge.text = ""
	lvl_badge.add_theme_font_size_override("font_size", 11)
	lvl_badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34) if choice.current_level == 0 else Color(0.76, 0.84, 0.94))
	badge_row.add_child(lvl_badge)

	var title_lbl := Label.new()
	title_lbl.text = choice.title
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	meta_col.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = choice.description
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	vbox.add_child(desc_lbl)

	var key_hint := Label.new()
	key_hint.text = "[%d]" % (idx + 1)
	key_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key_hint.add_theme_font_size_override("font_size", 12)
	key_hint.add_theme_color_override("font_color", Color(0.48, 0.58, 0.72))
	vbox.add_child(key_hint)

	var target_id: String = choice.item_id
	btn.mouse_entered.connect(func() -> void:
		if sound_bank != null:
			sound_bank.play("ui_hover", 1.0, -4.0)
	)
	btn.pressed.connect(func() -> void:
		visible = false
		if sound_bank != null:
			sound_bank.play("ui_confirm", 1.0, -1.0)
		upgrade_chosen.emit(target_id)
	)
	return btn
