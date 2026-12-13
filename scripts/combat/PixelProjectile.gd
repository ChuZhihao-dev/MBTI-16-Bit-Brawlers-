extends Node2D
class_name PixelProjectile

## 通用像素投射物（支持反射 reflect、拖尾、自定义命中回调）

var owner_fighter: PixelFighter
var velocity: Vector2 = Vector2(220.0, 0.0)
var damage: int = 10
var knockback: Vector2 = Vector2(160.0, -110.0)
var color: Color = Color("#38bdf8")
var radius: float = 6.0
var max_lifetime: float = 1.6
var is_ultimate: bool = false
var pierce: bool = false
var draw_effect: Callable
var on_hit_callback: Callable

var _elapsed: float = 0.0
var _hit_ids: Dictionary = {}

func _ready() -> void:
	add_to_group("projectiles")
	z_index = 16
	if knockback == Vector2(160.0, -110.0):
		knockback = Vector2(signf(velocity.x) * (240.0 if is_ultimate else 155.0), -160.0 if is_ultimate else -105.0)

func reflect(new_owner: PixelFighter) -> void:
	owner_fighter = new_owner
	velocity = -velocity * 1.25
	knockback.x = -knockback.x
	damage = int(round(float(damage) * 1.2))
	_elapsed = 0.0
	_hit_ids.clear()
	color = Color("#facc15")

func _physics_process(delta: float) -> void:
	if not is_instance_valid(owner_fighter):
		queue_free()
		return
	_elapsed += delta
	if _elapsed >= max_lifetime:
		queue_free()
		return
	global_position += velocity * delta
	if global_position.x < -20.0 or global_position.x > 660.0 or global_position.y < -40.0 or global_position.y > 400.0:
		queue_free()
		return

	for node in get_tree().get_nodes_in_group("fighters"):
		if not (node is PixelFighter) or node == owner_fighter:
			continue
		var enemy := node as PixelFighter
		if enemy.is_ko or _hit_ids.has(enemy.get_instance_id()):
			continue
		var center := enemy.global_position + Vector2(0.0, -24.0)
		if center.distance_to(global_position) <= radius + 16.0:
			hit_target(enemy)
			if not pierce:
				queue_free()
				return
	queue_redraw()

func hit_target(enemy: PixelFighter, ranged: bool = true) -> void:
	if enemy.is_ko or _hit_ids.has(enemy.get_instance_id()):
		return
	_hit_ids[enemy.get_instance_id()] = true
	var hit := enemy.take_damage(damage, knockback, owner_fighter, is_ultimate or damage >= 12, is_ultimate, ranged)
	if hit and on_hit_callback.is_valid():
		on_hit_callback.call(enemy)

func _draw() -> void:
	var r: float = radius
	if draw_effect.is_valid():
		draw_effect.call(self, _elapsed)
		return
	draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), color, true)
	draw_rect(Rect2(-r * 0.5, -r * 0.5, r, r), Color.WHITE, true)
