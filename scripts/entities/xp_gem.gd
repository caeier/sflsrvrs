extends RefCounted

## Pooled Blue (1 XP), Green (2-9 XP), and Red (10+ / consolidated XP) gem record.

var position: Vector2 = Vector2.ZERO
var xp_value: int = 1
var magnetized: bool = false
var is_consolidated: bool = false
var _pop_vel: Vector2 = Vector2.ZERO
var _magnet_speed: float = 150.0
var _phase: float = 0.0


func setup(spawn_pos: Vector2, value: int, rng: RandomNumberGenerator, consolidated: bool = false) -> void:
	position = spawn_pos
	xp_value = maxi(1, value)
	magnetized = false
	is_consolidated = consolidated
	_magnet_speed = 160.0
	if consolidated:
		_pop_vel = Vector2.ZERO
	else:
		var angle: float = rng.randf_range(0.0, TAU)
		_pop_vel = Vector2.from_angle(angle) * rng.randf_range(42.0, 90.0)
	_phase = rng.randf_range(0.0, TAU)


func step_gem(delta: float, player_pos: Vector2, pickup_radius_sq: float) -> bool:
	_phase += delta * 4.5
	if _pop_vel.length_squared() > 4.0:
		position += _pop_vel * delta
		_pop_vel = _pop_vel.move_toward(Vector2.ZERO, 400.0 * delta)

	var to_player: Vector2 = player_pos - position
	var dist_sq: float = to_player.length_squared()

	if not magnetized and dist_sq <= pickup_radius_sq:
		magnetized = true

	if magnetized:
		_magnet_speed = minf(680.0, _magnet_speed + 1250.0 * delta)
		var collect_r: float = maxf(14.0, _magnet_speed * delta)
		if dist_sq <= collect_r * collect_r:
			return true
		var dist: float = sqrt(dist_sq)
		position += (to_player / dist) * _magnet_speed * delta

	return false
