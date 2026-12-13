extends Node
class_name PixelFighterAI

## 智能大乱斗 AI（支持 normal / hard 难度与练习场人偶 5 种行为模式）

var fighter: PixelFighter
var opponent: PixelFighter
var difficulty: String = "normal"
var practice_behavior: int = 0 # 0=AI实战, 1=站立木桩, 2=持续防御, 3=周期跳跃, 4=周期出招

var _think_timer: float = 0.0
var _charge_slot: String = ""
var _charge_left: float = 0.0
var _guard_timer: float = 0.0
var _cached_horiz: float = 0.0

func _physics_process(delta: float) -> void:
	if not is_instance_valid(fighter) or not is_instance_valid(opponent):
		return
	fighter.is_ai_controlled = true
	if fighter.is_ko or fighter.battle_locked:
		fighter.ai_input = {}
		return

	if practice_behavior > 0:
		fighter.ai_input = _build_practice_dummy_input(delta)
		return

	var inp: Dictionary = _empty_input()
	var is_hard: bool = (difficulty == "hard")

	# 正在蓄力中
	if _charge_slot != "":
		_charge_left -= delta
		inp[_charge_slot + "_held"] = _charge_left > 0.0
		if _charge_left <= 0.0:
			_charge_slot = ""
		fighter.ai_input = inp
		return

	# 正在持续防御中
	if _guard_timer > 0.0:
		_guard_timer -= delta
		inp["down_held"] = true
		fighter.ai_input = inp
		return

	_think_timer -= delta
	if _think_timer > 0.0:
		inp["horiz"] = _cached_horiz
		fighter.ai_input = inp
		return
	_think_timer = randf_range(0.08, 0.16) if is_hard else randf_range(0.16, 0.28)

	# 1. 优先抢近处非炸弹道具
	var target_pos: Vector2 = opponent.global_position
	var chasing_item: bool = false
	for item in get_tree().get_nodes_in_group("arena_items"):
		if item is PixelArenaItem and (item as PixelArenaItem).kind != "bomb":
			if (item as Node2D).global_position.distance_to(fighter.global_position) < 150.0:
				target_pos = (item as Node2D).global_position
				chasing_item = true
				break

	var dx: float = target_pos.x - fighter.global_position.x
	var dy: float = target_pos.y - fighter.global_position.y
	var dist_x: float = absf(dx)
	var dir_x: float = signf(dx) if dist_x > 8.0 else float(fighter.facing)

	# 2. 满能开大
	if fighter.ep >= 100.0 and not opponent.is_ko and dist_x < 210.0 and randf() < (0.65 if is_hard else 0.40):
		inp["horiz"] = dir_x
		inp["ult_just"] = true
		fighter.ai_input = inp
		return

	# 3. 反应格挡 / 闪避
	if opponent.state == PixelFighter.State.ATTACK and absf(opponent.global_position.x - fighter.global_position.x) < 68.0 and fighter.is_on_floor():
		if fighter.shield_hp < 28.0 and fighter.dash_cd <= 0.0:
			inp["horiz"] = -dir_x
			inp["dash_just"] = true
			fighter.ai_input = inp
			return
		if randf() < (0.48 if is_hard else 0.24):
			_guard_timer = randf_range(0.14, 0.28)
			inp["down_held"] = true
			fighter.ai_input = inp
			return

	# 4. 移动与跳台追击
	_cached_horiz = dir_x if dist_x > 36.0 else (0.0 if randf() < 0.35 else dir_x)
	inp["horiz"] = _cached_horiz
	if dy < -32.0 and randf() < 0.62:
		inp["jump_just"] = true
		inp["up_held"] = true
	elif dy > 42.0 and fighter.is_on_floor() and fighter.global_position.y < 275.0 and randf() < 0.42:
		inp["down_held"] = true
		inp["jump_just"] = true

	if chasing_item:
		fighter.ai_input = inp
		return

	# 5. 进攻决策
	var opp_dx: float = absf(opponent.global_position.x - fighter.global_position.x)
	var opp_dy: float = absf(opponent.global_position.y - fighter.global_position.y)
	if fighter is ENFJFighter and _try_command(inp, opp_dx, opp_dy, dir_x, is_hard):
		fighter.ai_input = inp
		return
	if opp_dx < 52.0 and opp_dy < 36.0:
		var r: float = randf()
		if r < 0.46:
			inp["light_just"] = true
		elif r < 0.76:
			inp["heavy_just"] = true
		elif fighter.skill2_cd <= 0.0:
			_charge_slot = "skill2"
			_charge_left = randf_range(0.12, 0.45)
			inp["skill2_just"] = true
			inp["skill2_held"] = true
		elif fighter.dash_cd <= 0.0:
			inp["dash_just"] = true
	elif opp_dx < 190.0 and opp_dy < 50.0 and fighter.skill1_cd <= 0.0 and randf() < (0.36 if is_hard else 0.22):
		_charge_slot = "skill1"
		_charge_left = randf_range(0.15, 0.55)
		# 中距离能布置光柱，远距离保留直射剑气。
		inp["horiz"] = dir_x
		if fighter is ENFJFighter and (opp_dx > 95.0 or fighter.cooldown("pillar") > 0):
			fighter.facing = int(dir_x)
			inp["horiz"] = 0.0
		inp["skill1_just"] = true
		inp["skill1_held"] = true
	fighter.ai_input = inp

func _try_command(inp: Dictionary, dx: float, dy: float, side: float, hard: bool) -> bool:
	var hero := fighter as ENFJFighter
	if not hero.is_on_floor() or hero.state not in [PixelFighter.State.IDLE, PixelFighter.State.RUN]:
		return false
	var seconds := 0.08
	var direction := "neutral"
	if hero.cooldown("ward") <= 0.0:
		for shot in get_tree().get_nodes_in_group("projectiles"):
			if not shot is PixelProjectile or shot.owner_fighter == hero:
				continue
			var delta_pos: Vector2 = shot.global_position - hero.global_position
			if absf(delta_pos.y + 24) < 26 and delta_pos.x * side > 55 and delta_pos.x * side < 124 and shot.velocity.x * side < 0:
				direction = "down"
				break
	if direction == "neutral":
		if dx < 56 or randf() > (0.26 if hard else 0.14):
			return false
		if hero.hp < hero.max_hp * 0.62 and hero.cooldown("resonate") <= 0 and dx > 130:
			seconds = 0.46
		elif hero.cooldown("decree") <= 0 and (dx > 100 or dy > 46):
			direction = "up"
		else:
			return false
	hero.facing = int(side)
	inp["horiz"] = 0.0
	inp["up_held"] = direction == "up"
	inp["down_held"] = direction == "down"
	inp["jump_just"] = false
	inp["skill2_just"] = true
	inp["skill2_held"] = true
	_charge_slot = "skill2"
	_charge_left = seconds
	return true

func _build_practice_dummy_input(delta: float) -> Dictionary:
	var inp: Dictionary = _empty_input()
	_think_timer -= delta
	match practice_behavior:
		2: # 持续防御
			inp["down_held"] = true
		3: # 周期跳跃
			if _think_timer <= 0.0:
				_think_timer = 1.1
				inp["jump_just"] = true
		4: # 周期轻击
			if _think_timer <= 0.0:
				_think_timer = 1.2
				inp["light_just"] = true
	return inp

func _empty_input() -> Dictionary:
	return {
		"horiz": 0.0, "up_held": false, "down_held": false,
		"jump_just": false, "light_just": false, "heavy_just": false,
		"dash_just": false, "skill1_just": false, "skill1_held": false,
		"skill2_just": false, "skill2_held": false, "ult_just": false
	}
