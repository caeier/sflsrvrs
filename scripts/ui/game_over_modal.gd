extends Control

const GameBalance = preload("res://scripts/core/game_balance.gd")
const SoundBankScript = preload("res://scripts/core/sound_bank.gd")

signal restart_requested
signal continue_endless_requested

var sound_bank: SoundBankScript = null

var _panel: PanelContainer
var _title_label: Label
var _stats_label: Label
var _endless_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.02, 0.05, 0.78)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(400.0, 280.0)
	_apply_panel_border(Color(0.86, 0.25, 0.31, 0.88))
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = "RUN ENDED"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 32)
	_title_label.add_theme_color_override("font_color", Color(0.92, 0.32, 0.38))
	vbox.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", 16)
	_stats_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vbox.add_child(_stats_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var restart_btn := Button.new()
	restart_btn.text = "Play Again"
	restart_btn.custom_minimum_size = Vector2(160.0, 44.0)
	restart_btn.focus_mode = Control.FOCUS_NONE
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.24, 0.74, 0.96)
	b_style.set_corner_radius_all(8)
	b_style.set_content_margin_all(10)
	restart_btn.add_theme_stylebox_override("normal", b_style)
	restart_btn.add_theme_color_override("font_color", Color(0.04, 0.07, 0.12))
	restart_btn.add_theme_font_size_override("font_size", 15)
	restart_btn.mouse_entered.connect(func() -> void:
		if sound_bank != null:
			sound_bank.play("ui_hover", 1.0, -4.0)
	)
	restart_btn.pressed.connect(func() -> void:
		if sound_bank != null:
			sound_bank.play("ui_confirm", 1.0, -1.0)
		restart_requested.emit()
	)
	btn_row.add_child(restart_btn)

	_endless_btn = Button.new()
	_endless_btn.text = "Continue Endless"
	_endless_btn.custom_minimum_size = Vector2(160.0, 44.0)
	_endless_btn.focus_mode = Control.FOCUS_NONE
	_endless_btn.visible = false
	var e_style := StyleBoxFlat.new()
	e_style.bg_color = Color(1.0, 0.80, 0.24)
	e_style.set_corner_radius_all(8)
	e_style.set_content_margin_all(10)
	_endless_btn.add_theme_stylebox_override("normal", e_style)
	_endless_btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04))
	_endless_btn.add_theme_font_size_override("font_size", 15)
	_endless_btn.mouse_entered.connect(func() -> void:
		if sound_bank != null:
			sound_bank.play("ui_hover", 1.0, -4.0)
	)
	_endless_btn.pressed.connect(func() -> void:
		visible = false
		if sound_bank != null:
			sound_bank.play("ui_confirm", 1.0, -1.0)
		continue_endless_requested.emit()
	)
	btn_row.add_child(_endless_btn)


func _apply_panel_border(col: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.13, 0.97)
	style.border_color = col
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(28)
	_panel.add_theme_stylebox_override("panel", style)


func show_summary(summary: Dictionary, is_victory: bool = false) -> void:
	var elapsed: float = float(summary.get("elapsed", 0.0))
	var lvl: int = int(summary.get("level", 1))
	var kills: int = int(summary.get("kills", 0))
	var dmg: int = int(summary.get("damage", 0))
	var score: int = int(summary.get("score", 0))
	if is_victory:
		_title_label.text = "VICTORY"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
		_apply_panel_border(Color(1.0, 0.80, 0.24, 0.92))
		_endless_btn.visible = true
	else:
		_title_label.text = "RUN ENDED"
		_title_label.add_theme_color_override("font_color", Color(0.92, 0.32, 0.38))
		_apply_panel_border(Color(0.86, 0.25, 0.31, 0.88))
		_endless_btn.visible = false

	_stats_label.text = (
		"Survived: %s\nLevel Reached: %d\nEnemies Defeated: %d\nDamage Dealt: %d\nScore: %d"
		% [GameBalance.format_time(elapsed), lvl, kills, dmg, score]
	)
	visible = true


func hide_modal() -> void:
	visible = false
