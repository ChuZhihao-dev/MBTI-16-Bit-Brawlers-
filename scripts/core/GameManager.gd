extends Node

const SETTINGS_PATH: String = "user://pixel_settings.cfg"
const FIGHTERS_ROOT: String = "res://assets/fighters"

signal camera_shake_requested(intensity: float, duration: float, dir: Vector2)
signal hitstop_changed(active: bool)
signal keybindings_changed()
signal combo_updated(attacker_index: int, combo_count: int, total_damage: int)

var selected_p1: String = "enfj"
var selected_p2: String = "entp"
var selected_stage: String = "firefly_grove"
var battle_mode: String = "ai" # "pvp" / "ai" / "practice"
var ai_difficulty: String = "normal" # "normal" / "hard"
var hitstop_timer: float = 0.0
var is_pause_menu_open: bool = false

# BO3 三局两胜制与局末 MVP 统计
var rounds_to_win: int = 2
var p1_rounds: int = 0
var p2_rounds: int = 0
var current_round: int = 1
var match_stats: Dictionary = {}
var discovered_packs: Array[String] = []

const ACTION_META: Array[Dictionary] = [
	{"suffix": "left", "label": "向左移动"},
	{"suffix": "right", "label": "向右移动"},
	{"suffix": "up", "label": "跳跃 / 上派生"},
	{"suffix": "down", "label": "防御 / 下派生"},
	{"suffix": "light", "label": "轻击"},
	{"suffix": "heavy", "label": "重击"},
	{"suffix": "dash", "label": "闪身 / 冲刺"},
	{"suffix": "skill1", "label": "技能 1（蓄力）"},
	{"suffix": "skill2", "label": "技能 2（蓄力）"},
	{"suffix": "ult", "label": "必杀大招（满能）"}
]

const DEFAULT_KEYS: Dictionary = {
	"p1_left": [KEY_A],
	"p1_right": [KEY_D],
	"p1_up": [KEY_W],
	"p1_down": [KEY_S],
	"p1_light": [KEY_J],
	"p1_heavy": [KEY_K],
	"p1_dash": [KEY_L],
	"p1_skill1": [KEY_U],
	"p1_skill2": [KEY_I],
	"p1_ult": [KEY_O],
	"p2_left": [KEY_LEFT],
	"p2_right": [KEY_RIGHT],
	"p2_up": [KEY_UP],
	"p2_down": [KEY_DOWN],
	"p2_light": [KEY_1, KEY_KP_1],
	"p2_heavy": [KEY_2, KEY_KP_2],
	"p2_dash": [KEY_3, KEY_KP_3],
	"p2_skill1": [KEY_4, KEY_KP_4],
	"p2_skill2": [KEY_5, KEY_KP_5],
	"p2_ult": [KEY_6, KEY_KP_6]
}

# 16 人 MBTI 名单（物理速度已按 640×360 像素坐标系 1/3 标定）
const ROSTER: Array[Dictionary] = [
	{"id": "intj", "name": "INTJ", "title": "建筑师 · 紫老头", "group": "NT", "color": "#7c3aed", "hp": 120, "speed": 116.0, "jump": -275.0},
	{"id": "intp", "name": "INTP", "title": "逻辑学家", "group": "NT", "color": "#8b5cf6", "hp": 100, "speed": 128.0, "jump": -288.0},
	{"id": "entj", "name": "ENTJ", "title": "指挥官", "group": "NT", "color": "#6d28d9", "hp": 125, "speed": 124.0, "jump": -280.0},
	{"id": "entp", "name": "ENTP", "title": "辩论家 · 思维悖论", "group": "NT", "color": "#a855f7", "hp": 100, "speed": 140.0, "jump": -302.0},
	{"id": "infj", "name": "INFJ", "title": "提倡者 · 绿老头", "group": "NF", "color": "#10b981", "hp": 105, "speed": 128.0, "jump": -294.0},
	{"id": "infp", "name": "INFP", "title": "调停者", "group": "NF", "color": "#34d399", "hp": 95, "speed": 130.0, "jump": -296.0},
	{"id": "enfj", "name": "ENFJ", "title": "主人公 · 耀光剑士", "group": "NF", "color": "#059669", "hp": 110, "speed": 136.0, "jump": -295.0},
	{"id": "enfp", "name": "ENFP", "title": "竞选者 · 快乐小狗", "group": "NF", "color": "#22c55e", "hp": 95, "speed": 146.0, "jump": -310.0},
	{"id": "istj", "name": "ISTJ", "title": "物流师", "group": "SJ", "color": "#2563eb", "hp": 130, "speed": 112.0, "jump": -268.0},
	{"id": "isfj", "name": "ISFJ", "title": "守卫者", "group": "SJ", "color": "#3b82f6", "hp": 125, "speed": 118.0, "jump": -275.0},
	{"id": "estj", "name": "ESTJ", "title": "总经理", "group": "SJ", "color": "#1d4ed8", "hp": 120, "speed": 122.0, "jump": -280.0},
	{"id": "esfj", "name": "ESFJ", "title": "执政官", "group": "SJ", "color": "#0ea5e9", "hp": 115, "speed": 126.0, "jump": -284.0},
	{"id": "istp", "name": "ISTP", "title": "鉴赏家", "group": "SP", "color": "#d97706", "hp": 100, "speed": 142.0, "jump": -304.0},
	{"id": "isfp", "name": "ISFP", "title": "探险家 · 随性画师", "group": "SP", "color": "#f59e0b", "hp": 95, "speed": 140.0, "jump": -302.0},
	{"id": "estp", "name": "ESTP", "title": "企业家", "group": "SP", "color": "#eab308", "hp": 105, "speed": 144.0, "jump": -306.0},
	{"id": "esfp", "name": "ESFP", "title": "表演者", "group": "SP", "color": "#f97316", "hp": 95, "speed": 142.0, "jump": -308.0}
]

const STAGE_ORDER: Array[String] = ["firefly_grove", "sky_colosseum"]

# 640×360 像素大乱斗地图配置
const STAGES: Dictionary = {
	"firefly_grove": {
		"id": "firefly_grove",
		"name": "萤火秘境",
		"ground": {"pos": Vector2(320.0, 314.0), "size": Vector2(560.0, 24.0)},
		"platforms": [
			{"pos": Vector2(150.0, 232.0), "size": Vector2(126.0, 8.0)},
			{"pos": Vector2(490.0, 232.0), "size": Vector2(126.0, 8.0)},
			{"pos": Vector2(320.0, 164.0), "size": Vector2(138.0, 8.0)}
		],
		"spawns": [Vector2(180.0, 298.0), Vector2(460.0, 298.0)],
		"bouncers": [Vector2(76.0, 300.0), Vector2(564.0, 300.0)],
		"bouncer_type": "glowshroom",
		"sky_top": "#0c1b1e",
		"sky_bot": "#17332e",
		"accent": "#10b981"
	},
	"sky_colosseum": {
		"id": "sky_colosseum",
		"name": "天空竞技场",
		"ground": {"pos": Vector2(320.0, 314.0), "size": Vector2(520.0, 24.0)},
		"platforms": [
			{"pos": Vector2(175.0, 236.0), "size": Vector2(114.0, 8.0)},
			{"pos": Vector2(465.0, 236.0), "size": Vector2(114.0, 8.0)},
			{"pos": Vector2(320.0, 168.0), "size": Vector2(116.0, 8.0)}
		],
		"spawns": [Vector2(185.0, 298.0), Vector2(455.0, 298.0)],
		"bouncers": [Vector2(92.0, 300.0), Vector2(548.0, 300.0)],
		"bouncer_type": "wind",
		"sky_top": "#0f172a",
		"sky_bot": "#1e3a5f",
		"accent": "#38bdf8"
	}
}

const FIGHTER_SCRIPTS: Dictionary = {
	"enfj": "res://scripts/fighters/ENFJFighter.gd",
	"infj": "res://scripts/fighters/INFJFighter.gd",
	"isfp": "res://scripts/fighters/ISFPFighter.gd",
	"entp": "res://scripts/fighters/ENTPFighter.gd"
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset_match_state()
	load_keybindings()
	ensure_gamepad_bindings()
	refresh_discovered_packs()

func refresh_discovered_packs() -> Array[String]:
	discovered_packs.clear()
	var dir := DirAccess.open(FIGHTERS_ROOT)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			if dir.current_is_dir() and not entry.begins_with("."):
				var base: String = FIGHTERS_ROOT.path_join(entry)
				if FileAccess.file_exists(base.path_join("character.json")) or FileAccess.file_exists(base.path_join("manifest.json")):
					discovered_packs.append(entry)
			entry = dir.get_next()
		dir.list_dir_end()
	discovered_packs.sort()
	return discovered_packs

func has_atelier_pack(fighter_id: String) -> bool:
	return discovered_packs.has(fighter_id)

func get_fighter_pack_dir(fighter_id: String) -> String:
	var direct: String = FIGHTERS_ROOT.path_join(fighter_id)
	if FileAccess.file_exists(direct.path_join("character.json")) or FileAccess.file_exists(direct.path_join("manifest.json")):
		return direct
	# 若该 MBTI 角色暂未在造物台导出专属像素包，自动回退到内置 knight 示例包，保证立即可玩！
	if discovered_packs.has("knight"):
		return FIGHTERS_ROOT.path_join("knight")
	if not discovered_packs.is_empty():
		return FIGHTERS_ROOT.path_join(discovered_packs[0])
	return FIGHTERS_ROOT.path_join("knight")

func get_fighter_meta(id: String) -> Dictionary:
	for item in ROSTER:
		if String(item["id"]) == id:
			return item
	return ROSTER[0]

func get_stage_meta(id: String) -> Dictionary:
	if STAGES.has(id):
		return STAGES[id] as Dictionary
	return STAGES["firefly_grove"] as Dictionary

func create_fighter_instance(id: String) -> PixelFighter:
	var script_path: String = String(FIGHTER_SCRIPTS.get(id, ""))
	if script_path != "" and ResourceLoader.exists(script_path):
		var scr: Script = load(script_path) as Script
		if scr != null:
			var inst: Variant = scr.new()
			if inst is PixelFighter:
				return inst as PixelFighter
	return PixelFighter.new()

func reset_match_state() -> void:
	p1_rounds = 0
	p2_rounds = 0
	current_round = 1
	match_stats = {
		1: {"damage": 0, "max_combo": 0, "parries": 0, "items": 0},
		2: {"damage": 0, "max_combo": 0, "parries": 0, "items": 0}
	}

func record_stat(player_idx: int, key: String, val: int) -> void:
	if not match_stats.has(player_idx):
		match_stats[player_idx] = {"damage": 0, "max_combo": 0, "parries": 0, "items": 0}
	var bucket: Dictionary = match_stats[player_idx] as Dictionary
	if key == "max_combo":
		bucket[key] = maxi(int(bucket.get(key, 0)), val)
	else:
		bucket[key] = int(bucket.get(key, 0)) + val

func sync_battle_pause() -> void:
	get_tree().paused = is_pause_menu_open or hitstop_timer > 0.0

func trigger_hitstop(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var was: bool = hitstop_timer > 0.0
	hitstop_timer = maxf(hitstop_timer, seconds)
	sync_battle_pause()
	if not was:
		hitstop_changed.emit(true)

func trigger_shake(intensity: float, duration: float = 0.14, dir: Vector2 = Vector2.ZERO) -> void:
	camera_shake_requested.emit(intensity, duration, dir)

func _process(delta: float) -> void:
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		if hitstop_timer <= 0.0:
			hitstop_timer = 0.0
			sync_battle_pause()
			hitstop_changed.emit(false)

func load_keybindings() -> void:
	var cfg := ConfigFile.new()
	var has_cfg: bool = (cfg.load(SETTINGS_PATH) == OK)
	for action_name in DEFAULT_KEYS.keys():
		var name_str: String = String(action_name)
		if not InputMap.has_action(name_str):
			InputMap.add_action(name_str)
		_erase_key_events(name_str)
		var keys: Array = DEFAULT_KEYS[action_name] as Array
		if has_cfg and cfg.has_section_key("keys", name_str):
			var saved: Variant = cfg.get_value("keys", name_str)
			if saved is Array and not (saved as Array).is_empty():
				keys = saved as Array
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(k) as Key
			InputMap.action_add_event(name_str, ev)

func rebind_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	_erase_key_events(action_name)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action_name, ev)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("keys", action_name, [int(keycode)])
	cfg.save(SETTINGS_PATH)
	keybindings_changed.emit()

func reset_default_keybindings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	for action_name in DEFAULT_KEYS.keys():
		var name_str: String = String(action_name)
		_erase_key_events(name_str)
		var keys: Array = DEFAULT_KEYS[action_name] as Array
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(k) as Key
			InputMap.action_add_event(name_str, ev)
		cfg.set_value("keys", name_str, keys)
	cfg.save(SETTINGS_PATH)
	keybindings_changed.emit()

func get_action_key_label(action_name: String) -> String:
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			return OS.get_keycode_string((ev as InputEventKey).physical_keycode)
	return "-"

func _erase_key_events(action_name: String) -> void:
	var to_remove: Array[InputEvent] = []
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			to_remove.append(ev)
	for ev in to_remove:
		InputMap.action_erase_event(action_name, ev)

func ensure_gamepad_bindings() -> void:
	for p_idx in [1, 2]:
		var dev: int = p_idx - 1
		var p: String = "p%d_" % p_idx
		_bind_joy_btn(p + "left", dev, JOY_BUTTON_DPAD_LEFT)
		_bind_joy_axis(p + "left", dev, JOY_AXIS_LEFT_X, -1.0)
		_bind_joy_btn(p + "right", dev, JOY_BUTTON_DPAD_RIGHT)
		_bind_joy_axis(p + "right", dev, JOY_AXIS_LEFT_X, 1.0)
		_bind_joy_btn(p + "up", dev, JOY_BUTTON_DPAD_UP)
		_bind_joy_btn(p + "up", dev, JOY_BUTTON_A)
		_bind_joy_btn(p + "down", dev, JOY_BUTTON_DPAD_DOWN)
		_bind_joy_btn(p + "light", dev, JOY_BUTTON_X)
		_bind_joy_btn(p + "heavy", dev, JOY_BUTTON_Y)
		_bind_joy_btn(p + "dash", dev, JOY_BUTTON_B)
		_bind_joy_btn(p + "skill1", dev, JOY_BUTTON_LEFT_SHOULDER)
		_bind_joy_btn(p + "skill2", dev, JOY_BUTTON_RIGHT_SHOULDER)
		_bind_joy_btn(p + "ult", dev, JOY_BUTTON_START)

func _bind_joy_btn(action_name: String, dev: int, btn: JoyButton) -> void:
	if not InputMap.has_action(action_name):
		return
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device == dev and (ev as InputEventJoypadButton).button_index == btn:
			return
	var jev := InputEventJoypadButton.new()
	jev.device = dev
	jev.button_index = btn
	InputMap.action_add_event(action_name, jev)

func _bind_joy_axis(action_name: String, dev: int, axis: JoyAxis, dir: float) -> void:
	if not InputMap.has_action(action_name):
		return
	InputMap.action_set_deadzone(action_name, 0.35)
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).device == dev and (ev as InputEventJoypadMotion).axis == axis and signf((ev as InputEventJoypadMotion).axis_value) == signf(dir):
			return
	var mev := InputEventJoypadMotion.new()
	mev.device = dev
	mev.axis = axis
	mev.axis_value = dir
	InputMap.action_add_event(action_name, mev)
