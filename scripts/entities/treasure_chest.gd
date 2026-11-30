extends Node2D

## Boss-dropped Treasure Chest pickup capable of evolving Lv8 weapons.

var can_evolve: bool = false
var _phase: float = 0.0


func setup(spawn_pos: Vector2, p_can_evolve: bool) -> void:
	position = spawn_pos
	can_evolve = p_can_evolve
	_phase = 0.0
	queue_redraw()


func step_chest(delta: float, player_pos: Vector2, pickup_radius_base: float) -> bool:
	_phase += delta * 4.2
	queue_redraw()
	return position.distance_to(player_pos) <= pickup_radius_base


func _draw() -> void:
	var pulse: float = 1.0 + sin(_phase) * 0.08
	var aura_col := Color(1.0, 0.80, 0.24, 0.30) if can_evolve else Color(0.55, 0.82, 1.0, 0.25)
	draw_circle(Vector2.ZERO, 22.0 * pulse, aura_col)
	draw_arc(Vector2.ZERO, 19.0 * pulse, 0.0, TAU, 24, Color(1.0, 0.84, 0.30, 0.75), 1.6)

	var body := Rect2(Vector2(-12.0, -9.0), Vector2(24.0, 18.0))
	draw_rect(body, Color(0.32, 0.16, 0.10))
	draw_rect(Rect2(Vector2(-12.0, -9.0), Vector2(24.0, 7.0)), Color(0.46, 0.24, 0.14))
	draw_rect(body, Color(0.98, 0.78, 0.24), false, 2.0)
	draw_line(Vector2(-12.0, -2.0), Vector2(12.0, -2.0), Color(0.98, 0.78, 0.24), 2.0)
	draw_rect(Rect2(Vector2(-2.5, -4.5), Vector2(5.0, 6.0)), Color(1.0, 0.90, 0.45))
