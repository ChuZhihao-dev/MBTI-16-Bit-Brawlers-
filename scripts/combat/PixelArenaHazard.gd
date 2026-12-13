extends Node2D
class_name PixelArenaHazard

## 地图边缘弹射机关：天空竞技场上升风柱（wind） & 萤火秘境荧光弹跳蘑菇（glowshroom）

var kind: String = "glowshroom"
var _phase: float = 0.0
var _cd_map: Dictionary = {}

func _physics_process(delta: float) -> void:
	_phase += delta
	for k in _cd_map.keys().duplicate():
		_cd_map[k] = float(_cd_map[k]) - delta
		if float(_cd_map[k]) <= 0.0:
			_cd_map.erase(k)

	for node in get_tree().get_nodes_in_group("fighters"):
		if not (node is PixelFighter) or (node as PixelFighter).is_ko:
			continue
		var f := node as PixelFighter
		var fid: int = f.get_instance_id()
		if _cd_map.has(fid):
			continue
		if absf(f.global_position.x - global_position.x) <= 22.0 and absf(f.global_position.y - global_position.y) <= 24.0:
			_cd_map[fid] = 0.45
			f.velocity.y = -365.0
			f.air_jumps_left = 1
			AudioManager.play_sfx("wind_boost", -4.0, 1.15 if kind == "glowshroom" else 0.95)
			var vfx := PixelVFX.get_current(get_tree())
			if vfx:
				vfx.spawn_hit_sparks(global_position + Vector2(0.0, -10.0), Color("#34d399") if kind == "glowshroom" else Color("#38bdf8"), 8, false)
	queue_redraw()

func _draw() -> void:
	if kind == "glowshroom":
		var pulse: float = round(sin(_phase * 4.0) * 1.5)
		draw_rect(Rect2(-5.0, -6.0, 10.0, 8.0), Color("#d1fae5"), true)
		draw_rect(Rect2(-14.0, -14.0 + pulse, 28.0, 8.0), Color("#10b981"), true)
		draw_rect(Rect2(-10.0, -16.0 + pulse, 20.0, 3.0), Color("#6ee7b7"), true)
	else:
		for i in range(4):
			var y: float = -fmod(_phase * 42.0 + float(i) * 16.0, 64.0)
			draw_rect(Rect2(-10.0 + float((i % 2) * 4), y, 16.0, 2.0), Color(0.22, 0.74, 0.97, 0.55), true)
