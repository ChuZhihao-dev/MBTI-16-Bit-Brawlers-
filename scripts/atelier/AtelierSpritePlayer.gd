extends Node2D
class_name AtelierSpritePlayer

## 严格遵循 Pixel Atelier 游戏接入约定：
## 1) 围绕逻辑根节点 pivot 翻转与绘制，不同画布尺寸（160 / 224）绝不强行缩放变形
## 2) 毫秒级时间轴推进，跨过 event_timeline[i].start_ms 时精确触发一次且低帧率不漏事件

signal action_event(action_id: String, event_type: String, frame_index: int)
signal action_finished(action_id: String)

@export var pixel_scale: float = 0.5 # 160px 原生图在 640×360 视口中 0.5x ≈ 80px 精致大乱斗身高（1.0x 为 160px）

var character_pack: Dictionary = {}
var current_action_id: String = ""
var current_action: Dictionary = {}
var facing: int = 1
var elapsed_ms: float = 0.0
var frame_index: int = 0
var speed_scale: float = 1.0
var flash_timer: float = 0.0
var flash_color: Color = Color.WHITE
var tint_color: Color = Color.WHITE
var _finished: bool = false
var _fired_event_indices: Dictionary = {}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func set_character_pack(pack: Dictionary) -> void:
	character_pack = pack
	if has_action("idle"):
		play("idle", true)

func has_action(action_id: String) -> bool:
	var actions: Dictionary = character_pack.get("actions", {}) as Dictionary
	return actions.has(action_id)

func play(action_id: String, force_restart: bool = false, custom_speed: float = 1.0) -> bool:
	var actions: Dictionary = character_pack.get("actions", {}) as Dictionary
	if not actions.has(action_id):
		return false
	if current_action_id == action_id and not force_restart and not _finished:
		speed_scale = custom_speed
		return true
	current_action_id = action_id
	current_action = actions[action_id] as Dictionary
	elapsed_ms = 0.0
	frame_index = 0
	speed_scale = custom_speed
	_finished = false
	_fired_event_indices.clear()
	_check_events(0.0, 0.0)
	queue_redraw()
	return true

func trigger_flash(duration: float = 0.09, col: Color = Color.WHITE) -> void:
	flash_timer = maxf(flash_timer, duration)
	flash_color = col
	queue_redraw()

func step(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		queue_redraw()
	if current_action.is_empty():
		return
	var total_ms: float = maxf(16.0, float(current_action.get("duration_ms", 100)))
	var is_loop: bool = bool(current_action.get("loop", false))
	var prev_ms: float = elapsed_ms
	elapsed_ms += delta * 1000.0 * speed_scale

	if elapsed_ms >= total_ms:
		_check_events(prev_ms, total_ms)
		if is_loop:
			elapsed_ms = fmod(elapsed_ms, total_ms)
			_fired_event_indices.clear()
			_check_events(0.0, elapsed_ms)
		else:
			elapsed_ms = total_ms
			if not _finished:
				_finished = true
				action_finished.emit(current_action_id)
	else:
		_check_events(prev_ms, elapsed_ms)

	var new_idx: int = _find_frame_index(elapsed_ms)
	if new_idx != frame_index:
		frame_index = new_idx
		queue_redraw()

func get_current_frame_snapshot() -> Dictionary:
	if current_action.is_empty():
		return {}
	var frames: Array = current_action.get("frames", []) as Array
	if frames.is_empty():
		return {}
	var idx: int = clampi(frame_index, 0, frames.size() - 1)
	var f: Dictionary = frames[idx] as Dictionary
	return {
		"atlas": current_action.get("atlas"),
		"rect": f["rect"],
		"pivot": f["pivot"],
		"facing": facing,
		"pixel_scale": pixel_scale
	}

func _check_events(from_ms: float, to_ms: float) -> void:
	var timeline: Array = current_action.get("event_timeline", []) as Array
	for i in range(timeline.size()):
		if _fired_event_indices.has(i):
			continue
		var ev: Dictionary = timeline[i] as Dictionary
		var t_ms: float = float(ev.get("start_ms", 0))
		if t_ms >= from_ms and t_ms <= to_ms:
			_fired_event_indices[i] = true
			action_event.emit(current_action_id, String(ev.get("type", "strikes")), int(ev.get("index", 0)))

func _find_frame_index(ms: float) -> int:
	var frames: Array = current_action.get("frames", []) as Array
	if frames.is_empty():
		return 0
	for i in range(frames.size()):
		var f: Dictionary = frames[i] as Dictionary
		var s: float = float(f["start_ms"])
		var e: float = s + float(f["duration_ms"])
		if ms < e:
			return i
	return frames.size() - 1

func _draw() -> void:
	if current_action.is_empty():
		return
	var atlas: Texture2D = current_action.get("atlas") as Texture2D
	var frames: Array = current_action.get("frames", []) as Array
	if atlas == null or frames.is_empty():
		return
	var idx: int = clampi(frame_index, 0, frames.size() - 1)
	var f: Dictionary = frames[idx] as Dictionary
	var rect: Rect2 = f["rect"] as Rect2
	var piv: Vector2 = f["pivot"] as Vector2
	var sx: float = float(facing) * pixel_scale
	var sy: float = pixel_scale
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))
	var draw_col: Color = Color(2.6, 2.6, 2.6, 1.0) if flash_timer > 0.0 else tint_color
	draw_texture_rect_region(atlas, Rect2(-piv, rect.size), rect, draw_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
