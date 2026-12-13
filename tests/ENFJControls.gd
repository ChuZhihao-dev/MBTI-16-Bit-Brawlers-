extends Node

## 运行 godot --headless --fixed-fps 60 res://tests/ENFJControls.tscn
## 通过实际按键路径测试，命中停顿期间测试时钟仍然运行。
var stage = preload("res://scenes/BattleStage.tscn").instantiate()
var player: ENFJFighter
var target: PixelFighter
var actions: Array[String] = []
var failures := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManager.muted = true
	AudioManager.bgm_muted = true
	GameManager.battle_mode = "pvp"
	GameManager.selected_p1 = "enfj"
	GameManager.selected_p2 = "enfj"
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(stage)
	stage._item_spawn_timer = 999
	player = stage.p1
	target = stage.p2
	await _frames(8)
	await _test_movement_and_chain()
	await _test_buffer()
	await _test_charge()
	await _test_upswing()
	await _test_orders()
	await _test_balance()
	await _test_round()
	print("ENFJ controls / failures = ", failures)
	get_tree().quit(1 if failures else 0)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		var action := player.sprite_player.current_action_id
		if actions.is_empty() or actions.back() != action:
			actions.append(action)

func _setup(distance := 37) -> void:
	stage._clear_field_entities()
	player.reset_for_new_round(Vector2(210, 302), 0)
	target.reset_for_new_round(Vector2(210 + distance, 302), 0)
	await _frames(10)
	actions.clear()

func _tap(key: String, duration := 1) -> void:
	Input.action_press("p1_" + key)
	await _frames(duration)
	Input.action_release("p1_" + key)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("%s %s" % [label, actions])

func _test_movement_and_chain() -> void:
	await _setup(240)
	var speed := player.get_effective_move_speed()
	await _tap("right", 4)
	_check(is_equal_approx(player.velocity.x, speed), "起跑")
	await _tap("left", 7)
	_check(is_equal_approx(player.velocity.x, -speed), "反向")
	await _frames(4)
	_check(is_zero_approx(player.velocity.x), "停步")
	await _setup()
	Input.action_press("p1_right")
	for i in 5:
		await _tap("light")
		await _frames(14)
	Input.action_release("p1_right")
	await _frames(17)
	_check(player.current_combo_hits == 5 and "light_5" in actions, "主动跟步五连")

func _test_buffer() -> void:
	await _setup()
	await _tap("light")
	await _frames(6)
	_check(get_tree().paused, "命中停顿")
	await _tap("light")
	await _frames(36)
	_check(actions.count("light_2") == 1, "停顿期间预输入")
	for blocked in [false, true]:
		await _setup(37 if blocked else 240)
		if blocked:
			Input.action_press("p2_down")
			await _frames(15)
		await _tap("light")
		await _frames(7)
		await _tap("heavy", 2)
		await _frames(5)
		_check(not player._light_connected and actions.back() == "light", "挥空或格挡完整收招")
		await _frames(30)
		Input.action_release("p2_down")
		_check(actions.count("heavy") == 1, "只执行一次")
	await _setup(240)
	await _tap("light")
	await _frames(7)
	await _tap("dash", 2)
	player.take_damage(5, Vector2.ZERO, target)
	await _frames(40)
	_check("hurt" in actions and "dash" not in actions, "受击清除指令")

func _test_charge() -> void:
	await _setup(240)
	await _tap("dash", 6)
	Input.action_press("p1_skill1")
	await _frames(3)
	await _tap("up", 2)
	await _frames(10)
	Input.action_release("p1_skill1")
	await _frames(25)
	_check("rise" in actions and "takeoff" not in actions and "jump" not in actions, "闪身后上挑")
	for slot in ["skill1", "skill2"]:
		await _setup(240)
		Input.action_press("p1_" + slot)
		await _frames(26)
		_check(player.charge_level == 2, "二段蓄力")
		await _frames(35)
		_check(player.charge_level == 3, "三段蓄力")
		if slot == "skill1":
			_check(player.sprite_player.frame_index == 2, "满蓄亮剑")
		await _frames(20)
		Input.action_release("p1_" + slot)
		await _frames(30)
		var release := "wave" if slot == "skill1" else "resonate"
		_check(actions.count(release) == 1 and actions.back() == "idle", "满蓄自动释放并收招")

func _test_upswing() -> void:
	for level in [1, 2, 3]:
		var side := -1 if level == 2 else 1
		await _setup(60 * side)
		player.facing = side
		Input.action_press("p1_down")
		await _tap("skill1", [8, 28, 62][level - 1])
		Input.action_release("p1_down")
		_check(actions.back() == "quake_charge" and player.charge_level == level, "低位蓄力分档")
		await _frames(2)
		_check(actions.back() == "quake" and target.hp == target.max_hp, "起手不抢先命中")
		await _frames(5)
		_check(target.velocity.x * side > 0 and target.velocity.y < -160, "朝前上方挑起")
		await _frames(38)
		_check(target.hp == target.max_hp - 10 - level * 2 and player.current_combo_hits == 1, "升斩单次伤害")
		_check(player.skill1_cd > 0 and get_tree().get_nodes_in_group("enfj_effects").is_empty(), "冷却和特效回收")

	await _setup(240)
	Input.action_press("p1_skill1")
	await _frames(32)
	await _tap("down", 24)
	_check(actions.back() == "quake_charge" and player.charge_level == 3, "中途改为下蓄保留进度")
	await _tap("up", 3)
	_check(actions.back() == "skill1_charge" and player.sprite_player.frame_index == 2, "切回上方向亮剑满蓄")
	Input.action_release("p1_skill1")
	await _frames(25)
	_check("rise" in actions and "quake" not in actions, "按最终方向释放")

	await _setup(60)
	Input.action_press("p1_down")
	await _tap("skill1", 15)
	Input.action_release("p1_down")
	await _frames(1)
	player.take_damage(5, Vector2.ZERO, target)
	await _frames(32)
	_check("hurt" in actions and target.hp == target.max_hp, "升斩起手被打断后取消命中")

func _cast(dir: String, button: String, ticks: int) -> void:
	Input.action_press("p1_" + dir)
	await _tap(button, ticks)
	Input.action_release("p1_" + dir)

func _test_orders() -> void:
	await _setup(178)
	await _cast("up", "skill2", 6)
	await _frames(26)
	_check("decree" in actions and "takeoff" not in actions, "落剑起手不误跳")
	_check(target.hp == target.max_hp - 11 and not target.movement_root_sources.is_empty(), "点按落剑锁定并定身")
	_check(player.cooldown("decree") > 0 and player.skill2_cd == 0, "落剑与战旗独立冷却")
	await _frames(42)
	_check(target.movement_root_sources.is_empty(), "定身自动解除")

	await _setup(75)
	Input.action_press("p2_down")
	await _cast("up", "skill2", 56)
	await _frames(28)
	Input.action_release("p2_down")
	_check(target.hp > target.max_hp - 11 and target.movement_root_sources.is_empty(), "格挡落剑不会被定身")

	await _setup(175)
	await _cast("up", "skill2", 56)
	await _frames(35)
	_check(target.hp == target.max_hp and not get_tree().get_nodes_in_group("enfj_effects").is_empty(), "远离预置点可避开落剑")
	target.position.x = player.position.x + 74
	await _frames(20)
	_check(not target.movement_root_sources.is_empty(), "进入落剑阵触发")
	player.reset_for_new_round(player.position, 0)
	_check(target.movement_root_sources.is_empty(), "重置施法者立即解除定身")

	await _setup(74)
	await _cast("right", "skill1", 56)
	await _frames(145)
	_check("pillar" in actions and not "wave" in actions and player.current_combo_hits == 5, "满蓄光柱五次判定")
	_check(target.hp < target.max_hp and player.cooldown("pillar") > 0 and player.skill1_cd == 0, "光柱冷却独立")
	_check(get_tree().get_nodes_in_group("enfj_effects").is_empty(), "光柱完全回收")
	await _setup(74)
	await _cast("right", "skill1", 9)
	await _frames(2)
	player.take_damage(4, Vector2.ZERO, target)
	await _frames(56)
	_check(target.hp == target.max_hp, "光柱起手受击可打断")

	await _setup(-74)
	await _cast("left", "skill1", 5)
	await _frames(95)
	_check(player.current_combo_hits == 3 and target.hp < target.max_hp, "向左点按光柱三段")
	await _setup(132)
	await _cast("down", "skill2", 18)
	await _frames(7)
	var shot := target.spawn_pixel_projectile(player.position + Vector2(47,-22), Vector2(-970,0), 10, Color.WHITE)
	await _frames(3)
	_check(is_instance_valid(shot) and shot.owner_fighter == player and shot.velocity.x > 0, "盾墙反射高速弹道")
	await _frames(34)
	_check(player.hp == player.max_hp and target.hp == target.max_hp - 12, "反射只结算一次")
	await _frames(30)
	_check(get_tree().get_nodes_in_group("enfj_effects").is_empty(), "盾墙到时消失")
	await _setup(38)
	await _cast("down", "skill2", 12)
	await _frames(14)
	_check(target.position.x > player.position.x + 46 and target.hp == target.max_hp, "盾推不造成额外伤害")

func _test_balance() -> void:
	await _setup(60)
	await _tap("skill1", 61)
	await _frames(64)
	_check(target.hp == target.max_hp - 26 and player.current_combo_hits == 3, "剑气主刃和羽刃分开计算")
	await _setup(60)
	player.hp -= 30
	await _tap("skill2", 61)
	await _frames(32)
	_check(player.hp == player.max_hp - 22 and target.hp == target.max_hp - 10, "满蓄战旗基础回复和伤害")
	_check(player.aura_timer < player.skill2_cd and is_equal_approx(player.ep, 22.5), "增益短于冷却且回能受限")
	await _cast("down", "skill2", 6)
	await _frames(12)
	_check("ward" in actions and player.cooldown("ward") > 0, "战旗冷却时仍能架盾")
	await _setup(95)
	await _cast("right", "skill2", 30)
	await _frames(36)
	_check("rush" in actions and player.current_combo_hits == 1 and player.cooldown("rush") > 0, "突斩命中去重")
	await _setup(90)
	player.morale_enabled = true
	Input.action_press("p1_down")
	await _frames(3)
	player.take_damage(4, Vector2.ZERO, target)
	Input.action_release("p1_down")
	await _frames(18)
	_check(player.morale == 1, "完美格挡积攒士气")
	for i in 3:
		player.register_combo_hit(1)
	_check(player.morale == 2, "三连击积攒士气")
	player.hp -= 20
	await _tap("skill2", 6)
	await _frames(35)
	_check(player.hp == player.max_hp - 14 and player.morale == 0, "战旗消耗士气")
	player.morale_enabled = false

func _test_round() -> void:
	await _setup(92)
	player.salute()
	await _frames(7)
	_check(actions.back() == "salute", "开场礼")
	await _tap("right", 8)
	_check(actions.back() == "run", "移动立即取消开场礼")
	await _tap("left", 12)
	await _frames(12)
	_check("pivot" in actions and "brake" in actions, "急停与转身")
	await _tap("up", 2)
	await _frames(60)
	_check("takeoff" in actions and "float_peak" in actions and "descend" in actions and "touchdown" in actions, "完整跳跃")
	await _setup(64)
	target.hp = 10
	player.ep = 100
	await _tap("ult", 3)
	await _frames(147)
	_check(stage.round_ended and player.battle_locked and target.is_ko, "大招终结后锁定回合")
	_check(actions.back() == "victory" and target.sprite_player.current_action_id == "defeat", "胜负动作")
	await _frames(114)
	_check(not stage.round_ended and not player.battle_locked and target.hp == target.max_hp, "下一回合正常恢复")
