extends Control

## 六个独立冷却。左、右玩家按各自的实际绑定显示。
const ORDER := ["wave", "pillar", "resonate", "decree", "ward", "rush"]
const TEXT := ["剑气", "光柱", "战旗", "落剑", "盾反", "突斩"]
var fighter: ENFJFighter
var _keys: Array[String] = []

func setup(actor: ENFJFighter) -> void:
	fighter = actor
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(194, 20)
	position = Vector2(14 if actor.player_index == 1 else 432, 63)
	refresh_keys()

func refresh_keys() -> void:
	var prefix := "p%d_" % fighter.player_index
	var u := GameManager.get_action_key_label(prefix + "skill1")
	var i := GameManager.get_action_key_label(prefix + "skill2")
	_keys = [u, "前" + u, i, "上" + i, "下" + i, "前" + i]

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(fighter) or fighter.battle_locked:
		return
	var font := ThemeDB.fallback_font
	for i in ORDER.size():
		var id: String = ORDER[i]
		var left := fighter.cooldown(id)
		var ready := left <= 0.0
		var color := Color("#63ffca") if i < 2 else Color("#ffcf68")
		var x := i * 33
		draw_rect(Rect2(x, 0, 29, 22), Color("#08161fe0"))
		var key := _keys[i] if _keys[i].length() <= 4 else _keys[i].left(3) + "…"
		draw_string(font, Vector2(x, 9), key, HORIZONTAL_ALIGNMENT_CENTER, 29, 9, color if ready else Color("#a0b5bd"))
		var label: String = TEXT[i] if ready else "%.1f" % (ceilf(left * 10) / 10.0)
		draw_string(font, Vector2(x, 18), label, HORIZONTAL_ALIGNMENT_CENTER, 29, 8, Color("#effdf8"))
		draw_rect(Rect2(x, 20, 29 * (1.0 - left / ENFJFighter.COOLDOWNS[id]), 1), color)
