extends Node2D
class_name PixelArenaItem

## 640×360 像素竞技场随机道具与炸弹（回血果、能量水晶、定时炸弹、疾风之靴、圣盾、滑翔翼、光剑/重锤/激光枪）

const KINDS: Array[String] = ["heal", "energy", "bomb", "speed", "aegis", "glide", "saber", "hammer", "blaster"]

var kind: String = "heal"
var _elapsed: float = 0.0
var _fuse_timer: float = 3.2

func _ready() -> void:
	add_to_group("arena_items")
	z_index = 14

func _physics_process(delta: float) -> void:
	_elapsed += delta
	if kind == "bomb":
		_fuse_timer -= delta
		if _fuse_timer <= 0.0:
			_explode_bomb()
			return
	elif _elapsed >= 12.0:
		queue_free()
		return

	for node in get_tree().get_nodes_in_group("fighters"):
		if not (node is PixelFighter) or (node as PixelFighter).is_ko:
			continue
		var f := node as PixelFighter
		if (f.global_position + Vector2(0.0, -22.0)).distance_to(global_position) <= 22.0:
			if kind == "bomb":
				_explode_bomb()
			else:
				f.apply_arena_item(kind)
				queue_free()
			return
	queue_redraw()

func _explode_bomb() -> void:
	AudioManager.play_sfx("bomb_explode", -2.5, 1.05)
	GameManager.trigger_shake(6.0, 0.18, Vector2(0.0, -1.0))
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(global_position, Color("#fb923c"), 20, true)
		vfx.spawn_floating_label(global_position + Vector2(0.0, -18.0), "BOOM!", Color("#fb923c"))
	for node in get_tree().get_nodes_in_group("fighters"):
		if node is PixelFighter and not (node as PixelFighter).is_ko:
			var f := node as PixelFighter
			var d: float = (f.global_position + Vector2(0.0, -22.0)).distance_to(global_position)
			if d <= 68.0:
				var dir_x: float = signf(f.global_position.x - global_position.x)
				if dir_x == 0.0:
					dir_x = 1.0
				f.take_damage(18, Vector2(dir_x * 220.0, -185.0), null, true)
	queue_free()

func _draw() -> void:
	var bob: float = round(sin(_elapsed * 5.0) * 2.0)
	var col: Color = Color("#4ade80")
	match kind:
		"energy": col = Color("#facc15")
		"bomb": col = Color("#ef4444") if (int(_elapsed * 10.0) % 2 == 0) else Color("#fb923c")
		"speed": col = Color("#38bdf8")
		"aegis": col = Color("#a78bfa")
		"glide": col = Color("#2dd4bf")
		"saber", "hammer", "blaster": col = Color("#fb923c")
	draw_rect(Rect2(-6.0, -6.0 + bob, 12.0, 12.0), Color(0.06, 0.08, 0.14, 0.9), true)
	draw_rect(Rect2(-5.0, -5.0 + bob, 10.0, 10.0), col, true)
	draw_rect(Rect2(-2.0, -2.0 + bob, 4.0, 4.0), Color.WHITE, true)
