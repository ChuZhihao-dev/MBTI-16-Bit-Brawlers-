extends Node2D

const Cooldowns := preload("res://scripts/ui/ENFJCooldowns.gd")
var _skill_huds: Array[Control] = []
const MATCH_DURATION: float = 99.0

var p1: PixelFighter
var p2: PixelFighter
var p2_ai: PixelFighterAI
var vfx: PixelVFX
var cam: PixelCamera2D
var stage_meta: Dictionary = {}
var p1_spawn_pos: Vector2 = Vector2(180.0, 298.0)
var p2_spawn_pos: Vector2 = Vector2(460.0, 298.0)

var match_time: float = MATCH_DURATION
var round_ended: bool = false
var match_ended: bool = false
var _item_spawn_timer: float = 5.5

# HUD 控件
var _p1_hp_bar: ColorRect
var _p2_hp_bar: ColorRect
var _p1_ep_bar: ColorRect
var _p2_ep_bar: ColorRect
var _p1_sh_bar: ColorRect
var _p2_sh_bar: ColorRect
var _p1_label: Label
var _p2_label: Label
var _p1_buff: Label
var _p2_buff: Label
var _timer_label: Label
var _round_label: Label
var _combo_label: Label
var _banner_label: Label
var _result_panel: PanelContainer
var _result_text: Label
var _pause_panel: PanelContainer
var _practice_bar: HBoxContainer
var _rebinding_action: String = ""
var _rebind_buttons: Dictionary = {}
var _practice_dummy_mode: int = 1 # 默认站立木桩

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stage_meta = GameManager.get_stage_meta(GameManager.selected_stage)
	var spawns: Array = stage_meta.get("spawns", [Vector2(180.0, 298.0), Vector2(460.0, 298.0)]) as Array
	p1_spawn_pos = spawns[0] as Vector2
	p2_spawn_pos = spawns[1] as Vector2

	_build_stage_geometry_and_hazards()
	_build_vfx_and_camera()
	_build_hud()
	_spawn_fighters()
	GameManager.combo_updated.connect(_on_combo_updated)
	AudioManager.start_battle_bgm()

func _build_stage_geometry_and_hazards() -> void:
	var g_meta: Dictionary = stage_meta["ground"] as Dictionary
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	floor_body.position = g_meta["pos"] as Vector2
	var floor_col := CollisionShape2D.new()
	var floor_shape := RectangleShape2D.new()
	floor_shape.size = g_meta["size"] as Vector2
	floor_col.shape = floor_shape
	floor_body.add_child(floor_col)
	add_child(floor_body)

	for plat in (stage_meta["platforms"] as Array):
		var pd: Dictionary = plat as Dictionary
		var body := StaticBody2D.new()
		body.collision_layer = 4
		body.position = pd["pos"] as Vector2
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = pd["size"] as Vector2
		col.shape = shape
		col.one_way_collision = true
		body.add_child(col)
		add_child(body)

	var b_type: String = String(stage_meta.get("bouncer_type", "glowshroom"))
	for bpos in (stage_meta.get("bouncers", []) as Array):
		var haz := PixelArenaHazard.new()
		haz.kind = b_type
		haz.position = bpos as Vector2
		add_child(haz)

func _build_vfx_and_camera() -> void:
	vfx = PixelVFX.new()
	vfx.name = "PixelVFX"
	add_child(vfx)
	cam = PixelCamera2D.new()
	cam.name = "PixelCamera2D"
	add_child(cam)
	cam.make_current()

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	# 1P 血条 / 护盾条 / 能量条
	_add_bar_bg(layer, Vector2(14.0, 10.0), Vector2(194.0, 11.0))
	_p1_hp_bar = _add_bar_fill(layer, Vector2(16.0, 12.0), Vector2(190.0, 7.0), Color("#38bdf8"))
	_add_bar_bg(layer, Vector2(14.0, 22.0), Vector2(140.0, 5.0))
	_p1_sh_bar = _add_bar_fill(layer, Vector2(15.0, 23.0), Vector2(138.0, 3.0), Color("#93c5fd"))
	_add_bar_bg(layer, Vector2(14.0, 28.0), Vector2(160.0, 6.0))
	_p1_ep_bar = _add_bar_fill(layer, Vector2(15.0, 29.0), Vector2(0.0, 4.0), Color("#facc15"))

	_p1_label = _make_label(layer, Vector2(14.0, 36.0), Vector2(200.0, 14.0), 9, Color("#e2e8f0"))
	_p1_buff = _make_label(layer, Vector2(14.0, 48.0), Vector2(220.0, 14.0), 8, Color("#facc15"))

	# 2P 血条 / 护盾条 / 能量条
	_add_bar_bg(layer, Vector2(432.0, 10.0), Vector2(194.0, 11.0))
	_p2_hp_bar = _add_bar_fill(layer, Vector2(434.0, 12.0), Vector2(190.0, 7.0), Color("#f43f5e"))
	_add_bar_bg(layer, Vector2(486.0, 22.0), Vector2(140.0, 5.0))
	_p2_sh_bar = _add_bar_fill(layer, Vector2(487.0, 23.0), Vector2(138.0, 3.0), Color("#fda4af"))
	_add_bar_bg(layer, Vector2(466.0, 28.0), Vector2(160.0, 6.0))
	_p2_ep_bar = _add_bar_fill(layer, Vector2(625.0, 29.0), Vector2(0.0, 4.0), Color("#facc15"))

	_p2_label = _make_label(layer, Vector2(426.0, 36.0), Vector2(200.0, 14.0), 9, Color("#e2e8f0"), HORIZONTAL_ALIGNMENT_RIGHT)
	_p2_buff = _make_label(layer, Vector2(406.0, 48.0), Vector2(220.0, 14.0), 8, Color("#facc15"), HORIZONTAL_ALIGNMENT_RIGHT)

	# 中央倒计时与 BO3 胜点
	_timer_label = _make_label(layer, Vector2(280.0, 8.0), Vector2(80.0, 22.0), 16, Color("#facc15"), HORIZONTAL_ALIGNMENT_CENTER)
	_round_label = _make_label(layer, Vector2(250.0, 28.0), Vector2(140.0, 14.0), 9, Color("#94a3b8"), HORIZONTAL_ALIGNMENT_CENTER)
	_combo_label = _make_label(layer, Vector2(220.0, 54.0), Vector2(200.0, 16.0), 11, Color("#fde047"), HORIZONTAL_ALIGNMENT_CENTER)
	_banner_label = _make_label(layer, Vector2(160.0, 122.0), Vector2(320.0, 36.0), 20, Color("#facc15"), HORIZONTAL_ALIGNMENT_CENTER)

	# 练习场快捷控制条
	if GameManager.battle_mode == "practice":
		_build_practice_bar(layer)

	# KO / MVP 结算弹窗
	_build_result_panel(layer)

	# Esc 暂停与改键面板
	_build_pause_panel(layer)

func _build_practice_bar(layer: CanvasLayer) -> void:
	_practice_bar = HBoxContainer.new()
	_practice_bar.position = Vector2(10.0, 332.0)
	_practice_bar.size = Vector2(620.0, 22.0)
	layer.add_child(_practice_bar)

	var b_reset := Button.new()
	b_reset.text = "重置站位(R)"
	b_reset.add_theme_font_size_override("font_size", 8)
	b_reset.pressed.connect(_reset_practice)
	_practice_bar.add_child(b_reset)

	var b_dummy := Button.new()
	b_dummy.text = "人偶:站立"
	b_dummy.add_theme_font_size_override("font_size", 8)
	b_dummy.pressed.connect(func() -> void:
		_practice_dummy_mode = (_practice_dummy_mode + 1) % 5
		var names: Array[String] = ["AI实战", "站立", "防御", "跳跃", "出招"]
		b_dummy.text = "人偶:" + names[_practice_dummy_mode]
		if is_instance_valid(p2_ai):
			p2_ai.practice_behavior = _practice_dummy_mode
	)
	_practice_bar.add_child(b_dummy)

	var b_cd := Button.new()
	b_cd.text = "免CD:开"
	b_cd.add_theme_font_size_override("font_size", 8)
	b_cd.pressed.connect(func() -> void:
		p1.practice_skip_cooldowns = not p1.practice_skip_cooldowns
		b_cd.text = "免CD:" + ("开" if p1.practice_skip_cooldowns else "关")
	)
	_practice_bar.add_child(b_cd)

	if GameManager.selected_p1 == "enfj":
		var trial := Button.new()
		trial.text = "试验士气  关"
		trial.add_theme_font_size_override("font_size", 8)
		trial.tooltip_text = "完美格挡、连击达三段或盾墙反射各积一层，上限三层。\n下次战旗每层额外回复 1 HP，增益延长 0.3 秒。"
		trial.pressed.connect(func() -> void:
			var hero := p1 as ENFJFighter
			hero.morale_enabled = not hero.morale_enabled
			hero.morale = 0
			trial.text = "试验士气  开" if hero.morale_enabled else "试验士气  关"
		)
		_practice_bar.add_child(trial)

	var b_back := Button.new()
	b_back.text = "返回选人"
	b_back.add_theme_font_size_override("font_size", 8)
	b_back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn"))
	_practice_bar.add_child(b_back)

func _build_result_panel(layer: CanvasLayer) -> void:
	_result_panel = PanelContainer.new()
	_result_panel.position = Vector2(180.0, 96.0)
	_result_panel.size = Vector2(280.0, 152.0)
	_result_panel.visible = false
	layer.add_child(_result_panel)

	var vb := VBoxContainer.new()
	_result_panel.add_child(vb)
	_result_text = Label.new()
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text.add_theme_font_size_override("font_size", 10)
	vb.add_child(_result_text)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	var b_again := Button.new()
	b_again.text = "再来一局"
	b_again.add_theme_font_size_override("font_size", 10)
	b_again.pressed.connect(func() -> void:
		GameManager.reset_match_state()
		get_tree().reload_current_scene()
	)
	hb.add_child(b_again)
	var b_sel := Button.new()
	b_sel.text = "返回选人"
	b_sel.add_theme_font_size_override("font_size", 10)
	b_sel.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")
	)
	hb.add_child(b_sel)

func _build_pause_panel(layer: CanvasLayer) -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.position = Vector2(140.0, 42.0)
	_pause_panel.size = Vector2(360.0, 276.0)
	_pause_panel.visible = false
	layer.add_child(_pause_panel)

	var vb := VBoxContainer.new()
	_pause_panel.add_child(vb)
	var title := Label.new()
	title.text = "游戏暂停 · 1P 键位设置 (Esc 继续)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 10)
	vb.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	vb.add_child(grid)
	for meta in GameManager.ACTION_META:
		var act: String = "p1_" + String(meta["suffix"])
		var btn := Button.new()
		btn.text = "%s: %s" % [String(meta["label"]), GameManager.get_action_key_label(act)]
		btn.add_theme_font_size_override("font_size", 8)
		btn.pressed.connect(func() -> void:
			_rebinding_action = act
			btn.text = "%s: [按键...]" % String(meta["label"])
		)
		grid.add_child(btn)
		_rebind_buttons[act] = {"btn": btn, "label": String(meta["label"])}

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	var b_mute := Button.new()
	b_mute.text = "静音切换"
	b_mute.add_theme_font_size_override("font_size", 8)
	b_mute.pressed.connect(func() -> void: AudioManager.toggle_mute(); AudioManager.toggle_bgm())
	hb.add_child(b_mute)
	var b_def := Button.new()
	b_def.text = "恢复默认键"
	b_def.add_theme_font_size_override("font_size", 8)
	b_def.pressed.connect(func() -> void: GameManager.reset_default_keybindings(); _refresh_rebind_labels())
	hb.add_child(b_def)
	var b_resume := Button.new()
	b_resume.text = "继续战斗"
	b_resume.add_theme_font_size_override("font_size", 8)
	b_resume.pressed.connect(_toggle_pause)
	hb.add_child(b_resume)
	var b_exit := Button.new()
	b_exit.text = "返回选人"
	b_exit.add_theme_font_size_override("font_size", 8)
	b_exit.pressed.connect(func() -> void:
		GameManager.is_pause_menu_open = false
		GameManager.sync_battle_pause()
		get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")
	)
	hb.add_child(b_exit)

func _refresh_rebind_labels() -> void:
	for hud in _skill_huds:
		hud.refresh_keys()
	for act in _rebind_buttons.keys():
		var d: Dictionary = _rebind_buttons[act] as Dictionary
		(d["btn"] as Button).text = "%s: %s" % [String(d["label"]), GameManager.get_action_key_label(String(act))]

func _spawn_fighters() -> void:
	p1 = GameManager.create_fighter_instance(GameManager.selected_p1)
	p1.name = "P1"
	p1.player_index = 1
	p1.fighter_id = GameManager.selected_p1
	p1.position = p1_spawn_pos
	p1.practice_full_energy = (GameManager.battle_mode == "practice")
	p1.practice_skip_cooldowns = (GameManager.battle_mode == "practice")
	add_child(p1)
	p1.hp_changed.connect(_on_hp_changed)
	p1.ep_changed.connect(_on_ep_changed)
	p1.shield_changed.connect(_on_shield_changed)
	p1.ko_triggered.connect(_on_ko_triggered)

	p2 = GameManager.create_fighter_instance(GameManager.selected_p2)
	p2.name = "P2"
	p2.player_index = 2
	p2.fighter_id = GameManager.selected_p2
	p2.position = p2_spawn_pos
	add_child(p2)
	p2.hp_changed.connect(_on_hp_changed)
	p2.ep_changed.connect(_on_ep_changed)
	p2.shield_changed.connect(_on_shield_changed)
	p2.ko_triggered.connect(_on_ko_triggered)

	if GameManager.battle_mode == "ai" or GameManager.battle_mode == "practice":
		p2_ai = PixelFighterAI.new()
		p2_ai.fighter = p2
		p2_ai.opponent = p1
		p2_ai.difficulty = GameManager.ai_difficulty
		p2_ai.practice_behavior = _practice_dummy_mode if GameManager.battle_mode == "practice" else 0
		add_child(p2_ai)

	for actor in [p1, p2]:
		if actor is ENFJFighter:
			var row := Cooldowns.new()
			row.setup(actor)
			_p1_label.get_parent().add_child(row)
			_p1_label.get_parent().move_child(row, _banner_label.get_index())
			_skill_huds.append(row)
	p1.reset_for_new_round(p1_spawn_pos, 0.0)
	p2.reset_for_new_round(p2_spawn_pos, 0.0)
	_open_round()

func _open_round() -> void:
	_combo_label.text = ""
	for actor in [p1, p2]:
		actor.battle_locked = false
		if actor is ENFJFighter and GameManager.battle_mode != "practice":
			actor.salute()
	_refresh_round_hud()

func _refresh_round_hud() -> void:
	_p1_label.text = "1P · %s" % p1.fighter_name
	var tag: String = "人偶" if GameManager.battle_mode == "practice" else ("AI" if GameManager.battle_mode == "ai" else "2P")
	_p2_label.text = "%s · %s" % [tag, p2.fighter_name]
	_round_label.text = "练习场" if GameManager.battle_mode == "practice" else ("R%d  [%d - %d]" % [GameManager.current_round, GameManager.p1_rounds, GameManager.p2_rounds])
	_timer_label.text = "∞" if GameManager.battle_mode == "practice" else ("%02d" % int(ceilf(match_time)))

func _process(delta: float) -> void:
	if is_instance_valid(p1):
		_p1_buff.text = p1.get_active_buff_status()
	if is_instance_valid(p2):
		_p2_buff.text = p2.get_active_buff_status()

	if GameManager.is_pause_menu_open or round_ended or match_ended:
		return
	if p1.current_combo_hits < 2 and p2.current_combo_hits < 2:
		_combo_label.text = ""

	# 定时在顶层浮台刷道具
	if GameManager.battle_mode != "practice":
		match_time = maxf(0.0, match_time - delta)
		_timer_label.text = "%02d" % int(ceilf(match_time))
		if match_time <= 0.0:
			var loser: PixelFighter = p1 if p1.hp < p2.hp else p2
			_on_ko_triggered(loser, p2 if loser == p1 else p1, false)
			return

	_item_spawn_timer -= delta
	if _item_spawn_timer <= 0.0:
		_item_spawn_timer = 7.5
		if get_tree().get_nodes_in_group("arena_items").size() < 2:
			var item := PixelArenaItem.new()
			item.kind = PixelArenaItem.KINDS[randi() % PixelArenaItem.KINDS.size()]
			item.position = Vector2(320.0 + randf_range(-90.0, 90.0), 146.0)
			add_child(item)

func _on_hp_changed(fighter: PixelFighter, new_hp: int, mhp: int) -> void:
	var ratio: float = clampf(float(new_hp) / maxf(1.0, float(mhp)), 0.0, 1.0)
	if fighter == p1:
		_p1_hp_bar.size.x = round(190.0 * ratio)
	elif fighter == p2:
		var w: float = round(190.0 * ratio)
		_p2_hp_bar.size.x = w
		_p2_hp_bar.position.x = 434.0 + (190.0 - w)

func _on_ep_changed(fighter: PixelFighter, new_ep: float) -> void:
	var ratio: float = clampf(new_ep / 100.0, 0.0, 1.0)
	var col: Color = Color("#fde047") if ratio >= 1.0 else Color("#f59e0b")
	if fighter == p1:
		_p1_ep_bar.size.x = round(158.0 * ratio)
		_p1_ep_bar.color = col
	elif fighter == p2:
		var w: float = round(158.0 * ratio)
		_p2_ep_bar.size.x = w
		_p2_ep_bar.position.x = 625.0 - w
		_p2_ep_bar.color = col

func _on_shield_changed(fighter: PixelFighter, sh: float) -> void:
	var ratio: float = clampf(sh / 100.0, 0.0, 1.0)
	if fighter == p1:
		_p1_sh_bar.size.x = round(138.0 * ratio)
	elif fighter == p2:
		var w: float = round(138.0 * ratio)
		_p2_sh_bar.size.x = w
		_p2_sh_bar.position.x = 625.0 - w

func _on_combo_updated(attacker_idx: int, hits: int, dmg: int) -> void:
	if hits >= 2:
		_combo_label.text = "%dP  %d HITS! (%d)" % [attacker_idx, hits, dmg]
	else:
		_combo_label.text = ""

func _on_ko_triggered(victim: PixelFighter, _attacker: PixelFighter, _by_ult: bool) -> void:
	if GameManager.battle_mode == "practice":
		get_tree().create_timer(0.8, false).timeout.connect(func() -> void:
			if is_instance_valid(victim) and victim.is_ko:
				victim.reset_for_new_round(p1_spawn_pos if victim == p1 else p2_spawn_pos, 1.0)
		)
		return
	if round_ended:
		return
	round_ended = true
	for actor in [p1, p2]:
		actor.battle_locked = true
		if actor is ENFJFighter:
			actor.finish_round(actor != victim)
	for projectile in get_tree().get_nodes_in_group("projectiles"):
		projectile.queue_free()
	if victim == p1:
		GameManager.p2_rounds += 1
	else:
		GameManager.p1_rounds += 1
	_banner_label.text = "K.O.!"
	_refresh_round_hud()

	if GameManager.p1_rounds >= GameManager.rounds_to_win or GameManager.p2_rounds >= GameManager.rounds_to_win:
		match_ended = true
		get_tree().create_timer(1.2, false).timeout.connect(_show_match_result)
	else:
		get_tree().create_timer(1.6, false).timeout.connect(_start_next_round)

func _start_next_round() -> void:
	if match_ended or not is_instance_valid(self):
		return
	_clear_field_entities()
	GameManager.current_round += 1
	match_time = MATCH_DURATION
	round_ended = false
	_banner_label.text = ""
	p1.reset_for_new_round(p1_spawn_pos, 0.35)
	p2.reset_for_new_round(p2_spawn_pos, 0.35)
	_open_round()

func _show_match_result() -> void:
	_banner_label.text = ""
	var winner: String = "1P (%s)" % p1.fighter_name if GameManager.p1_rounds >= GameManager.rounds_to_win else "2P (%s)" % p2.fighter_name
	var s1: Dictionary = GameManager.match_stats[1] as Dictionary
	var s2: Dictionary = GameManager.match_stats[2] as Dictionary
	_result_text.text = "胜者: %s  (%d - %d)\n\n1P 伤害:%d  最大连击:%d  弹反:%d\n2P 伤害:%d  最大连击:%d  弹反:%d" % [
		winner, GameManager.p1_rounds, GameManager.p2_rounds,
		int(s1["damage"]), int(s1["max_combo"]), int(s1["parries"]),
		int(s2["damage"]), int(s2["max_combo"]), int(s2["parries"])
	]
	_result_panel.visible = true

func _clear_field_entities() -> void:
	for grp in ["arena_items", "projectiles", "fighter_constructs", "enfj_effects"]:
		for node in get_tree().get_nodes_in_group(grp):
			if is_instance_valid(node):
				node.queue_free()

func _reset_practice() -> void:
	_combo_label.text = ""
	_clear_field_entities()
	p1.reset_for_new_round(p1_spawn_pos, 1.0)
	p2.reset_for_new_round(p2_spawn_pos, 1.0)

func _toggle_pause() -> void:
	GameManager.is_pause_menu_open = not GameManager.is_pause_menu_open
	_pause_panel.visible = GameManager.is_pause_menu_open
	_rebinding_action = ""
	_refresh_rebind_labels()
	GameManager.sync_battle_pause()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var kev := event as InputEventKey
	if _rebinding_action != "":
		if kev.physical_keycode != KEY_ESCAPE:
			GameManager.rebind_action(_rebinding_action, kev.physical_keycode)
		_rebinding_action = ""
		_refresh_rebind_labels()
		return
	if kev.physical_keycode == KEY_ESCAPE and not match_ended:
		_toggle_pause()
	elif kev.physical_keycode == KEY_R and GameManager.battle_mode == "practice":
		_reset_practice()

func _add_bar_bg(parent: Node, pos: Vector2, sz: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.06, 0.08, 0.13, 0.92)
	r.position = pos
	r.size = sz
	parent.add_child(r)
	return r

func _add_bar_fill(parent: Node, pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.position = pos
	r.size = sz
	parent.add_child(r)
	return r

func _make_label(parent: Node, pos: Vector2, sz: Vector2, font_sz: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l

func _draw() -> void:
	var top_c := Color(String(stage_meta.get("sky_top", "#0c1b1e")))
	var bot_c := Color(String(stage_meta.get("sky_bot", "#17332e")))
	var acc_c := Color(String(stage_meta.get("accent", "#10b981")))
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), top_c, true)
	draw_rect(Rect2(0.0, 200.0, 640.0, 160.0), bot_c, true)
	for i in range(28):
		var sx: float = float((i * 73 + 29) % 620) + 10.0
		var sy: float = float((i * 41 + 17) % 180) + 14.0
		draw_rect(Rect2(sx, sy, 2.0, 2.0), Color(acc_c.r, acc_c.g, acc_c.b, 0.45), true)

	var g_meta: Dictionary = stage_meta["ground"] as Dictionary
	var g_pos: Vector2 = g_meta["pos"] as Vector2
	var g_sz: Vector2 = g_meta["size"] as Vector2
	var g_tl: Vector2 = g_pos - g_sz * 0.5
	draw_rect(Rect2(g_tl, g_sz), Color("#1e293b"), true)
	draw_rect(Rect2(g_tl, Vector2(g_sz.x, 4.0)), acc_c, true)

	for plat in (stage_meta["platforms"] as Array):
		var pd: Dictionary = plat as Dictionary
		var p_pos: Vector2 = pd["pos"] as Vector2
		var p_sz: Vector2 = pd["size"] as Vector2
		var tl: Vector2 = p_pos - p_sz * 0.5
		draw_rect(Rect2(tl, p_sz), Color("#334155"), true)
		draw_rect(Rect2(tl, Vector2(p_sz.x, 2.0)), acc_c.lightened(0.25), true)
