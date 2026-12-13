extends Camera2D
class_name PixelCamera2D

var _shake_timer: float = 0.0
var _shake_intensity: float = 0.0
var _shake_dir: Vector2 = Vector2.ZERO
var _base_pos: Vector2 = Vector2(320.0, 180.0)

func _ready() -> void:
	position = _base_pos
	GameManager.camera_shake_requested.connect(_on_shake_requested)

func _on_shake_requested(intensity: float, duration: float, dir: Vector2) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)
	_shake_dir = dir

func _process(delta: float) -> void:
	var shake_off := Vector2.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		shake_off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_intensity + _shake_dir * (_shake_intensity * 0.4)
		if _shake_timer <= 0.0:
			_shake_intensity = 0.0
	position = (_base_pos + shake_off).round()
