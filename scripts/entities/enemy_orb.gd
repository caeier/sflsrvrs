extends RefCounted

## Pooled ember projectile data record fired by Blood Acolytes and Dread Sovereign.

var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.RIGHT * 145.0
var damage: float = 12.0
var radius: float = 6.5
var lifetime: float = 4.5
var is_boss_orb: bool = false


func setup(spawn_pos: Vector2, dir: Vector2, speed: float, dmg: float, rad: float, boss_orb: bool = false) -> void:
	position = spawn_pos
	velocity = dir.normalized() * speed
	damage = dmg
	radius = rad
	is_boss_orb = boss_orb
	lifetime = 4.5


func step_orb(delta: float) -> bool:
	position += velocity * delta
	lifetime -= delta
	return lifetime <= 0.0
