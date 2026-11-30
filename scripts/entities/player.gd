extends Node2D

const GameBalance = preload("res://scripts/core/game_balance.gd")
const ItemCatalog = preload("res://scripts/core/item_catalog.gd")

signal leveled_up(new_level: int)
signal died
signal damaged(amount: float)
signal inventory_changed

const PICKUP_RADIUS_MULTS: Array[float] = [1.0, 1.25, 1.50, 1.75, 2.00, 2.50]

var base_max_hp: float = 100.0
var hp: float = 100.0
var radius: float = 14.0
var base_pickup_radius: float = 95.0

var level: int = 1
var xp: int = 0
var xp_to_next: int = 5
var total_xp: int = 0
var score: int = 0

var mouse_follow_enabled: bool = true
var has_mouse_moved: bool = false
var target_world_pos: Vector2 = Vector2.ZERO
var facing_angle: float = 0.0
var facing_dir: Vector2 = Vector2.RIGHT
var last_velocity: Vector2 = Vector2.ZERO

var invuln_timer: float = 0.0
var hurt_flash_timer: float = 0.0
var walk_phase: float = 0.0

var weapons: Dictionary = {}
var evolved_weapons: Dictionary = {}
var passives: Dictionary = {}
var weapon_order: Array[String] = []
var passive_order: Array[String] = []


func reset_for_run() -> void:
	position = Vector2.ZERO
	base_max_hp = 100.0
	hp = 100.0
	radius = 14.0
	base_pickup_radius = 95.0

	level = 1
	xp = 0
	xp_to_next = GameBalance.xp_required_for_level(1)
	total_xp = 0
	score = 0

	has_mouse_moved = false
	target_world_pos = Vector2.ZERO
	facing_angle = 0.0
	facing_dir = Vector2.RIGHT
	last_velocity = Vector2.ZERO
	invuln_timer = 0.0
	hurt_flash_timer = 0.0
	walk_phase = 0.0

	weapons.clear()
	evolved_weapons.clear()
	passives.clear()
	weapon_order.clear()
	passive_order.clear()

	# Starter weapon: Magic Wand Lv 1 (classic VS Imelda style)
	weapons["magic_wand"] = 1
	weapon_order.append("magic_wand")

	queue_redraw()
	inventory_changed.emit()


func set_cursor_target(world_pos: Vector2) -> void:
	has_mouse_moved = true
	target_world_pos = world_pos


func get_might() -> float:
	return 1.0 + 0.10 * float(int(passives.get("spinach", 0)))


func get_cooldown_mult() -> float:
	return maxf(0.35, 1.0 - 0.08 * float(int(passives.get("empty_tome", 0))))


func get_bonus_amount() -> int:
	return int(passives.get("duplicator", 0))


func get_move_speed() -> float:
	return GameBalance.BASE_PLAYER_SPEED * (1.0 + 0.10 * float(int(passives.get("wings", 0))))


func get_pickup_radius() -> float:
	var lvl: int = int(passives.get("attractorb", 0))
	var m: float = PICKUP_RADIUS_MULTS[clampi(lvl, 0, PICKUP_RADIUS_MULTS.size() - 1)]
	return base_pickup_radius * m


func get_max_hp() -> float:
	return base_max_hp * (1.0 + 0.20 * float(int(passives.get("hollow_heart", 0))))


func get_recovery() -> float:
	return 0.2 * float(int(passives.get("pummarola", 0)))


func get_duration_mult() -> float:
	return 1.0 + 0.10 * float(int(passives.get("spellbinder", 0)))


func get_area_mult() -> float:
	return 1.0 + 0.10 * float(int(passives.get("candelabrador", 0)))


func get_speed_mult() -> float:
	return 1.0 + 0.10 * float(int(passives.get("bracer", 0)))


func get_luck() -> float:
	return 1.0 + 0.10 * float(int(passives.get("clover", 0)))


func get_armor() -> float:
	return float(int(passives.get("armor", 0)))


func get_growth() -> float:
	return 1.0


func step_player(delta: float, keyboard_dir: Vector2) -> void:
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)
	if hurt_flash_timer > 0.0:
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - delta)

	var rec: float = get_recovery()
	if rec > 0.0 and hp > 0.0:
		hp = minf(get_max_hp(), hp + rec * delta)

	var move_dir: Vector2 = Vector2.ZERO
	var speed_scale: float = 1.0

	if keyboard_dir.length_squared() > 0.001:
		move_dir = keyboard_dir.normalized()
	elif mouse_follow_enabled and has_mouse_moved:
		var to_cursor: Vector2 = target_world_pos - position
		var dist: float = to_cursor.length()
		if dist > 14.0:
			move_dir = to_cursor / dist
			speed_scale = clampf((dist - 14.0) / 18.0, 0.35, 1.0)

	last_velocity = move_dir * get_move_speed() * speed_scale
	position += last_velocity * delta

	if last_velocity.length_squared() > 4.0:
		facing_dir = move_dir
		facing_angle = lerp_angle(facing_angle, facing_dir.angle(), clampf(delta * 14.0, 0.0, 1.0))
		walk_phase += delta * 9.5 * speed_scale

	queue_redraw()


func add_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	xp += amount
	total_xp += amount
	var levels_gained: int = 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		levels_gained += 1
		xp_to_next = GameBalance.xp_required_for_level(level)
		leveled_up.emit(level)
	return levels_gained


func take_damage(raw_amount: float) -> bool:
	if invuln_timer > 0.0 or hp <= 0.0:
		return false
	var dmg: float = maxf(1.0, raw_amount - get_armor())
	hp = maxf(0.0, hp - dmg)
	invuln_timer = 0.42
	hurt_flash_timer = 0.16
	damaged.emit(dmg)
	queue_redraw()
	if hp <= 0.0:
		died.emit()
	return true


func apply_item_upgrade(item_id: String) -> void:
	if item_id == "_floor_chicken":
		hp = minf(get_max_hp(), hp + 30.0)
		queue_redraw()
		return
	if item_id == "_coin_bag":
		score += 25
		return

	var def: ItemCatalog.ItemDef = ItemCatalog.get_item(item_id)
	if def == null:
		return

	if def.kind == ItemCatalog.ItemKind.WEAPON:
		var cur_w: int = int(weapons.get(item_id, 0))
		if cur_w == 0:
			if weapons.size() >= ItemCatalog.MAX_WEAPON_SLOTS:
				return
			weapon_order.append(item_id)
		weapons[item_id] = mini(def.max_level, cur_w + 1)
	elif def.kind == ItemCatalog.ItemKind.PASSIVE:
		var prev_max: float = get_max_hp()
		var cur_p: int = int(passives.get(item_id, 0))
		if cur_p == 0:
			if passives.size() >= ItemCatalog.MAX_PASSIVE_SLOTS:
				return
			passive_order.append(item_id)
		passives[item_id] = mini(def.max_level, cur_p + 1)
		if item_id == "hollow_heart":
			var new_max: float = get_max_hp()
			hp = minf(new_max, hp + maxf(0.0, new_max - prev_max))

	inventory_changed.emit()
	queue_redraw()


func evolve_weapon(weapon_id: String) -> bool:
	var def: ItemCatalog.ItemDef = ItemCatalog.get_item(weapon_id)
	if def == null or def.kind != ItemCatalog.ItemKind.WEAPON:
		return false
	if int(weapons.get(weapon_id, 0)) < def.max_level:
		return false
	if bool(evolved_weapons.get(weapon_id, false)):
		return false
	evolved_weapons[weapon_id] = true
	inventory_changed.emit()
	queue_redraw()
	return true


func _draw() -> void:
	var max_hp_val: float = get_max_hp()
	# Subtle pickup magnet radius halo.
	draw_arc(Vector2.ZERO, get_pickup_radius(), 0.0, TAU, 56, Color(0.45, 0.84, 0.98, 0.055), 1.3)

	# Drop shadow.
	draw_circle(Vector2(0.0, 6.5), radius * 0.88, Color(0.0, 0.0, 0.0, 0.36))

	var bob: float = sin(walk_phase) * 1.5 if last_velocity.length_squared() > 4.0 else 0.0
	var body_center := Vector2(0.0, bob)

	var body_col := Color(0.24, 0.74, 0.96)
	var core_col := Color(0.91, 0.96, 1.0)
	if hurt_flash_timer > 0.0:
		body_col = Color(0.96, 0.34, 0.40)
		core_col = Color.WHITE
	elif invuln_timer > 0.0 and int(floor(invuln_timer * 24.0)) % 2 == 0:
		body_col = body_col.lightened(0.32)

	draw_circle(body_center, radius + 2.0, Color(0.04, 0.07, 0.13, 0.95))
	draw_circle(body_center, radius, body_col)

	var fwd := Vector2.from_angle(facing_angle)
	var side := Vector2(-fwd.y, fwd.x)
	var nose := body_center + fwd * (radius + 4.5)
	var left := body_center + fwd * 3.0 + side * 7.0
	var right := body_center + fwd * 3.0 - side * 7.0
	draw_colored_polygon(PackedVector2Array([nose, left, right]), core_col)
	draw_circle(body_center, radius * 0.42, core_col)

	# Compact world-space HP bar below player.
	var bar_w: float = 36.0
	var bar_h: float = 4.5
	var bar_pos := Vector2(-bar_w * 0.5, radius + 10.0)
	var hp_ratio: float = clampf(hp / maxf(1.0, max_hp_val), 0.0, 1.0)
	draw_rect(Rect2(bar_pos - Vector2(1.0, 1.0), Vector2(bar_w + 2.0, bar_h + 2.0)), Color(0.03, 0.05, 0.09, 0.90))
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.16, 0.08, 0.11, 0.92))
	var hp_col := Color(0.30, 0.88, 0.66)
	if hp_ratio <= 0.28:
		hp_col = Color(0.95, 0.30, 0.36)
	elif hp_ratio <= 0.55:
		hp_col = Color(0.96, 0.72, 0.24)
	draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), hp_col)
