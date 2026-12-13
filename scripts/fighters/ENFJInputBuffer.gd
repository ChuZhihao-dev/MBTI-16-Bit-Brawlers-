extends RefCounted

# 玩家最多预输入一招。只记按下瞬间的动作与方向，松开技能键不会变成长蓄力。
const WINDOW := 0.17
const KEYS := ["ult_just", "skill1_just", "skill2_just", "dash_just", "light_just", "heavy_just", "jump_just"]

var key := ""
var _remaining := 0.0
var _axis := 0.0
var _up := false
var _down := false

func clear() -> void:
	key = ""
	_remaining = 0.0

func tick(delta: float) -> void:
	if key.is_empty():
		return
	_remaining -= delta
	if _remaining <= 0:
		clear()

func _aiming_up(inp: Dictionary) -> bool:
	# 上键兼作跳跃与瞄准。已经按住预输入的技能时，上键只修正方向。
	return (key == "skill1_just" and inp.skill1_held) or (key == "skill2_just" and inp.skill2_held)

func capture(inp: Dictionary) -> void:
	for button in KEYS:
		if inp.get(button, false):
			if button == "jump_just" and _aiming_up(inp):
				_up = true
				_down = false
				return
			key = button
			_axis = inp.horiz
			_up = inp.up_held
			_down = inp.down_held
			_remaining = WINDOW
			return

func consume(inp: Dictionary) -> void:
	if key.is_empty():
		return
	if _aiming_up(inp):
		inp.jump_just = false
	# 新输入优先。仍按着方向时以当前朝向为准，否则还原点按时的方向。
	for button in KEYS:
		if inp.get(button, false):
			clear()
			return
	inp[key] = true
	restore_direction(inp)
	clear()

func restore_direction(inp: Dictionary) -> void:
	if is_zero_approx(inp.horiz) and not inp.up_held and not inp.down_held:
		inp.horiz = _axis
		if key in ["skill1_just", "skill2_just", "heavy_just"]:
			inp.up_held = _up
			inp.down_held = _down
