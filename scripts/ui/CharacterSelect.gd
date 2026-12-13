extends Control

var _enfj_guide: Label
var _selecting_p2: bool = false
var _p1_info: Label
var _p2_info: Label
var _mode_btn: Button
var _stage_btn: Button
var _turn_label: Label
var _buttons: Dictionary = {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameManager.refresh_discovered_packs()
	_build_ui()
	_refresh_ui()

func _build_ui() -> void:
	var header := Label.new()
	header.text = "选择你的 MBTI 像素斗士"
	header.position = Vector2(16.0, 10.0)
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", Color("#facc15"))
	add_child(header)

	_turn_label = Label.new()
	_turn_label.position = Vector2(260.0, 12.0)
	_turn_label.size = Vector2(360.0, 18.0)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_turn_label.add_theme_font_size_override("font_size", 10)
	_turn_label.add_theme_color_override("font_color", Color("#38bdf8"))
	add_child(_turn_label)

	# 16 人 4×4 网格
	var start_x: float = 20.0
	var start_y: float = 42.0
	var btn_w: float = 96.0
	var btn_h: float = 42.0
	var gap_x: float = 8.0
	var gap_y: float = 8.0
	for idx in range(GameManager.ROSTER.size()):
		var meta: Dictionary = GameManager.ROSTER[idx]
		var fid: String = String(meta["id"])
		var col: int = idx % 4
		var row: int = idx / 4
		var b := Button.new()
		var has_kit: bool = GameManager.FIGHTER_SCRIPTS.has(fid)
		var has_pack: bool = GameManager.has_atelier_pack(fid)
		var badge: String = ("★" if has_kit else "") + ("🎨" if has_pack else "")
		b.text = "%s %s\n%s" % [String(meta["name"]), badge, String(meta["group"])]
		b.position = Vector2(start_x + float(col) * (btn_w + gap_x), start_y + float(row) * (btn_h + gap_y))
		b.size = Vector2(btn_w, btn_h)
		b.add_theme_font_size_override("font_size", 9)
		b.pressed.connect(_on_fighter_clicked.bind(fid))
		add_child(b)
		_buttons[fid] = b

	# 右侧信息与模式控制区
	var right_x: float = 444.0
	_p1_info = Label.new()
	_p1_info.position = Vector2(right_x, 42.0)
	_p1_info.size = Vector2(182.0, 62.0)
	_p1_info.add_theme_font_size_override("font_size", 10)
	_p1_info.add_theme_color_override("font_color", Color("#38bdf8"))
	add_child(_p1_info)

	_p2_info = Label.new()
	_p2_info.position = Vector2(right_x, 110.0)
	_p2_info.size = Vector2(182.0, 62.0)
	_p2_info.add_theme_font_size_override("font_size", 10)
	_p2_info.add_theme_color_override("font_color", Color("#f43f5e"))
	add_child(_p2_info)

	_enfj_guide = Label.new()
	_enfj_guide.position = Vector2(24, 243)
	_enfj_guide.add_theme_font_size_override("font_size", 10)
	_enfj_guide.add_theme_color_override("font_color", Color("#ffe59a"))
	add_child(_enfj_guide)

	var toggle_slot := Button.new()
	toggle_slot.text = "切换当前选人槽 (1P/2P)"
	toggle_slot.position = Vector2(right_x, 178.0)
	toggle_slot.size = Vector2(180.0, 24.0)
	toggle_slot.add_theme_font_size_override("font_size", 9)
	toggle_slot.pressed.connect(func() -> void:
		_selecting_p2 = not _selecting_p2
		_refresh_ui()
	)
	add_child(toggle_slot)

	_mode_btn = Button.new()
	_mode_btn.position = Vector2(right_x, 208.0)
	_mode_btn.size = Vector2(180.0, 24.0)
	_mode_btn.add_theme_font_size_override("font_size", 9)
	_mode_btn.pressed.connect(_cycle_mode)
	add_child(_mode_btn)

	_stage_btn = Button.new()
	_stage_btn.position = Vector2(right_x, 238.0)
	_stage_btn.size = Vector2(180.0, 24.0)
	_stage_btn.add_theme_font_size_override("font_size", 9)
	_stage_btn.pressed.connect(_cycle_stage)
	add_child(_stage_btn)

	var fight_btn := Button.new()
	fight_btn.text = "进入战斗! (ENTER)"
	fight_btn.position = Vector2(right_x, 274.0)
	fight_btn.size = Vector2(180.0, 36.0)
	fight_btn.add_theme_font_size_override("font_size", 11)
	fight_btn.pressed.connect(_start_battle)
	add_child(fight_btn)

	var back_btn := Button.new()
	back_btn.text = "返回封面"
	back_btn.position = Vector2(20.0, 322.0)
	back_btn.size = Vector2(90.0, 24.0)
	back_btn.add_theme_font_size_override("font_size", 9)
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/Cover.tscn"))
	add_child(back_btn)

	var legend := Label.new()
	legend.text = "★=专属全套机制  🎨=已放入造物台专属像素包（未放自动用示例包）"
	legend.position = Vector2(122.0, 326.0)
	legend.add_theme_font_size_override("font_size", 9)
	legend.add_theme_color_override("font_color", Color("#94a3b8"))
	add_child(legend)

func _on_fighter_clicked(fid: String) -> void:
	AudioManager.play_sfx("ui_click", -5.0, 1.05)
	if _selecting_p2:
		GameManager.selected_p2 = fid
	else:
		GameManager.selected_p1 = fid
		_selecting_p2 = true
	_refresh_ui()

func _cycle_mode() -> void:
	AudioManager.play_sfx("ui_click", -5.0, 1.0)
	if GameManager.battle_mode == "ai" and GameManager.ai_difficulty == "normal":
		GameManager.ai_difficulty = "hard"
	elif GameManager.battle_mode == "ai" and GameManager.ai_difficulty == "hard":
		GameManager.battle_mode = "pvp"
	elif GameManager.battle_mode == "pvp":
		GameManager.battle_mode = "practice"
	else:
		GameManager.battle_mode = "ai"
		GameManager.ai_difficulty = "normal"
	_refresh_ui()

func _cycle_stage() -> void:
	AudioManager.play_sfx("ui_click", -5.0, 1.0)
	var idx: int = GameManager.STAGE_ORDER.find(GameManager.selected_stage)
	GameManager.selected_stage = GameManager.STAGE_ORDER[(idx + 1) % GameManager.STAGE_ORDER.size()]
	_refresh_ui()

func _refresh_ui() -> void:
	var m1: Dictionary = GameManager.get_fighter_meta(GameManager.selected_p1)
	var m2: Dictionary = GameManager.get_fighter_meta(GameManager.selected_p2)
	_p1_info.text = "[1P] %s\n%s\nHP:%d 速:%d" % [String(m1["name"]), String(m1["title"]), int(m1["hp"]), int(m1["speed"])]
	_p2_info.text = "[2P] %s\n%s\nHP:%d 速:%d" % [String(m2["name"]), String(m2["title"]), int(m2["hp"]), int(m2["speed"])]
	_turn_label.text = "当前正在选择：%s" % ("2P 对手" if _selecting_p2 else "1P 玩家")

	var slot := 2 if GameManager.selected_p2 == "enfj" and (_selecting_p2 or GameManager.selected_p1 != "enfj") else 1
	_enfj_guide.visible = GameManager.selected_p1 == "enfj" or GameManager.selected_p2 == "enfj"
	var keys := []
	for action in ["skill1", "skill2", "ult"]:
		keys.append(GameManager.get_action_key_label("p%d_%s" % [slot, action]))
	_enfj_guide.text = ("%dP  ENFJ    长按蓄力   ·   前方向为左或右    [%s] 万众一剑\n" % [slot, keys[2]]
		+ "[%s]  流光剑气    上  斜向剑气    下  弦月升斩    前  破晓光柱\n" % keys[0]
		+ "[%s]  战旗共鸣    上  落剑定身    下  盾墙反射    前  破阵突斩\n" % keys[1]
		+ "上 + %s    点按锁定对手当前位置，蓄力在身前布置落剑。" % keys[1])
	var mode_str: String = "单人 AI（普通）"
	if GameManager.battle_mode == "ai" and GameManager.ai_difficulty == "hard":
		mode_str = "单人 AI（困难）"
	elif GameManager.battle_mode == "pvp":
		mode_str = "本地双人 PvP"
	elif GameManager.battle_mode == "practice":
		mode_str = "自由练习场"
	_mode_btn.text = "模式: " + mode_str
	var st: Dictionary = GameManager.get_stage_meta(GameManager.selected_stage)
	_stage_btn.text = "地图: " + String(st["name"])
	queue_redraw()

func _start_battle() -> void:
	AudioManager.play_sfx("ui_confirm", -3.0, 1.05)
	GameManager.reset_match_state()
	get_tree().change_scene_to_file("res://scenes/BattleStage.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).physical_keycode
		if kc == KEY_ENTER or kc == KEY_KP_ENTER:
			_start_battle()

func _draw() -> void:
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color("#0f172a"), true)
	draw_rect(Rect2(436.0, 36.0, 194.0, 282.0), Color(0.11, 0.14, 0.24, 0.9), true)
	var icon := preload("res://assets/fighters/enfj/ultimate/salute.png")
	var sky := preload("res://assets/fighters/enfj/ultimate/dawn.png")
	for slot in 2:
		var id := GameManager.selected_p1 if slot == 0 else GameManager.selected_p2
		if id == "enfj":
			var box := Rect2(573, 40 + slot * 68, 51, 51)
			draw_texture_rect_region(sky, box, Rect2(190, 14, 260, 260))
			draw_texture_rect_region(icon, box, Rect2(464, 90, 134, 134))
