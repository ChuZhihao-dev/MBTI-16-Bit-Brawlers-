extends PixelFighter
class_name ENTPFighter

## ENTP（辩论家 · 思维悖论）：因果欠账全图响指引爆、反转悖论球、折纸跃迁、
## 千纸鹤定身陷阱、莫比乌斯时间锚点/倒带、局部时间凝滞、时间错位防反、逻辑死循环大招！

const PARADOX_VIOLET := Color("#a855f7")
const PARADOX_GOLD := Color("#facc15")
const PARADOX_CYAN := Color("#38bdf8")

const MAX_STACKS: int = 5
const DEBT_DURATION: float = 4.5

var _clock_phase: float = 0.0
var _run_time: float = 0.0
var _causality_debts: Dictionary = {}
var _snap_links: Array[Dictionary] = []

var _anchor_active: bool = false
var _anchor_pos: Vector2 = Vector2.ZERO
var _anchor_timer: float = 0.0
var _anchor_duration: float = 5.0
var _anchor_level: int = 1
var _hp_history: Array[Dictionary] = []
var _hp_sample_timer: float = 0.0
var _phase_counter_timer: float = 0.0
var _frozen_targets: Dictionary = {}

func get_effective_move_speed() -> float:
	return super.get_effective_move_speed() * (1.06 if _anchor_active else 1.0)

func get_active_buff_status() -> String:
	var parts: Array[String] = []
	if _phase_counter_timer > 0.0:
		parts.append("时间错位防反!")
	if _anchor_active:
		parts.append("锚点Lv%d %.1fs" % [_anchor_level, _anchor_timer])
	var max_s: int = _get_max_stacks()
	if max_s > 0:
		parts.append("因果欠账×%d" % max_s)
	var base_s: String = super.get_active_buff_status()
	if base_s != "":
		parts.append(base_s)
	return " · ".join(parts)

func _get_max_stacks() -> int:
	var best: int = 0
	for k in _causality_debts.keys():
		var e: Dictionary = _causality_debts[k] as Dictionary
		var t: Variant = e.get("target")
		if is_instance_valid(t) and not (t as PixelFighter).is_ko:
			best = maxi(best, int(e.get("stacks", 0)))
	return best

func _clear_freezes() -> void:
	for k in _frozen_targets.keys():
		var e: Dictionary = _frozen_targets[k] as Dictionary
		var t: Variant = e.get("target")
		if is_instance_valid(t):
			(t as PixelFighter).movement_root_sources.erase(get_instance_id())
	_frozen_targets.clear()

func reset_for_new_round(spawn_pos: Vector2, keep_ep_ratio: float = 0.3) -> void:
	_causality_debts.clear()
	_snap_links.clear()
	_clear_freezes()
	_phase_counter_timer = 0.0
	_anchor_active = false
	_anchor_timer = 0.0
	_hp_history.clear()
	super.reset_for_new_round(spawn_pos, keep_ep_ratio)

func _exit_tree() -> void:
	_clear_freezes()

func _physics_process(delta: float) -> void:
	_run_time += delta
	_clock_phase += delta
	if _phase_counter_timer > 0.0:
		_phase_counter_timer = maxf(0.0, _phase_counter_timer - delta)

	_hp_sample_timer -= delta
	if _hp_sample_timer <= 0.0:
		_hp_sample_timer = 0.12
		_hp_history.append({"t": _run_time, "hp": hp})
		while _hp_history.size() > 24 or (_hp_history.size() > 1 and _run_time - float(_hp_history[0]["t"]) > 2.3):
			_hp_history.pop_front()

	if _anchor_active:
		_anchor_timer -= delta
		if _anchor_timer <= 0.0:
			_anchor_active = false
			_anchor_timer = 0.0

	for i in range(_snap_links.size() - 1, -1, -1):
		var link: Dictionary = _snap_links[i]
		link["t"] = float(link["t"]) - delta
		if float(link["t"]) <= 0.0:
			_snap_links.remove_at(i)

	_tick_freezes(delta)
	_tick_debts(delta)
	super._physics_process(delta)

func _tick_freezes(delta: float) -> void:
	for k in _frozen_targets.keys().duplicate():
		var e: Dictionary = _frozen_targets[k] as Dictionary
		var t: Variant = e.get("target")
		if not is_instance_valid(t) or (t as PixelFighter).is_ko:
			_frozen_targets.erase(k)
			continue
		var enemy := t as PixelFighter
		e["timer"] = float(e["timer"]) - delta
		if float(e["timer"]) <= 0.0:
			enemy.movement_root_sources.erase(get_instance_id())
			_frozen_targets.erase(k)
		else:
			enemy.velocity = Vector2.ZERO
			enemy.global_position = e["pos"] as Vector2

func _tick_debts(delta: float) -> void:
	for k in _causality_debts.keys().duplicate():
		var e: Dictionary = _causality_debts[k] as Dictionary
		var t: Variant = e.get("target")
		if not is_instance_valid(t) or (t as PixelFighter).is_ko:
			_causality_debts.erase(k)
			continue
		e["timer"] = float(e["timer"]) - delta
		if float(e["timer"]) <= 0.0:
			var stacks: int = int(e["stacks"])
			_causality_debts.erase(k)
			_detonate_debt(t as PixelFighter, stacks, false)

func add_causality_stack(target: PixelFighter, amount: int = 1) -> void:
	if not is_instance_valid(target) or target == self or target.is_ko:
		return
	var tid: int = target.get_instance_id()
	var prev: int = int((_causality_debts[tid] as Dictionary).get("stacks", 0)) if _causality_debts.has(tid) else 0
	_causality_debts[tid] = {"target": target, "stacks": mini(MAX_STACKS, prev + amount), "timer": DEBT_DURATION}

func _detonate_debt(target: PixelFighter, stacks: int, by_snap: bool) -> void:
	if not is_instance_valid(target) or target.is_ko or stacks <= 0:
		return
	var dmg: int = mini(25, stacks * 5) if by_snap else mini(20, stacks * 4)
	var push_x: float = signf(target.global_position.x - global_position.x)
	if push_x == 0.0:
		push_x = float(facing)
	target.take_damage(dmg, Vector2(push_x * (165.0 + float(stacks) * 28.0), -135.0), self, by_snap)
	var vfx := PixelVFX.get_current(get_tree())
	var pos := target.global_position + Vector2(0.0, -24.0)
	if vfx:
		vfx.spawn_hit_sparks(pos, PARADOX_GOLD if by_snap else PARADOX_VIOLET, 14, true)
		vfx.spawn_floating_label(pos + Vector2(0.0, -18.0), ("因果结算×%d!" % stacks) if by_snap else ("欠账到期×%d" % stacks), PARADOX_GOLD)
	AudioManager.play_sfx("glass_shatter" if by_snap else "hit_heavy", -2.5, 1.15)
	if by_snap:
		_snap_links.append({"from": global_position + Vector2(float(facing) * 16.0, -24.0), "to": pos, "t": 0.28})

func _on_melee_hit_landed(enemy: PixelFighter, is_heavy: bool) -> void:
	if not is_heavy:
		add_causality_stack(enemy, 1)

func _on_action_event(action_id: String, event_type: String, frame_index: int) -> void:
	# 重击响指：无视距离全图引爆所有带因果欠账的敌人！
	if state == State.ATTACK and _current_attack_kind == "heavy" and (event_type == "strikes" or event_type == "releases"):
		AudioManager.play_sfx("parry", -2.5, 1.50)
		for k in _causality_debts.keys().duplicate():
			var e: Dictionary = _causality_debts[k] as Dictionary
			var t: Variant = e.get("target")
			var s: int = int(e.get("stacks", 0))
			_causality_debts.erase(k)
			if is_instance_valid(t) and not (t as PixelFighter).is_ko and s > 0:
				_detonate_debt(t as PixelFighter, s, true)
	super._on_action_event(action_id, event_type, frame_index)

func _modify_incoming_damage(amount: int, attacker: PixelFighter, is_ultimate: bool, _is_projectile: bool) -> int:
	if _phase_counter_timer > 0.0 and not is_ultimate and amount > 0 and is_instance_valid(attacker) and attacker != self:
		_phase_counter_timer = 0.0
		var behind_dir: float = -float(attacker.facing) if attacker.facing != 0 else -float(facing)
		global_position.x = clampf(attacker.global_position.x + behind_dir * 32.0, 28.0, 612.0)
		global_position.y = attacker.global_position.y
		facing = int(-behind_dir) if behind_dir != 0.0 else facing
		invincible_timer = maxf(invincible_timer, 0.26)
		ep = minf(100.0, ep + 15.0)
		ep_changed.emit(self, ep)
		add_causality_stack(attacker, 2)
		attacker.take_damage(10, Vector2(float(facing) * 140.0, -110.0), self, false)
		AudioManager.play_sfx("parry", -1.5, 1.25)
		var vfx := PixelVFX.get_current(get_tree())
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), PARADOX_GOLD, 16, true)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -40.0), "时间错位! 欠账+2", PARADOX_GOLD)
		return 0
	return amount

func on_charge_skill_release(slot: String, level: int, dir: String) -> void:
	var vfx := PixelVFX.get_current(get_tree())
	if slot == "skill1":
		if dir == "up":
			# 折纸跃迁
			skill1_cd = 0.0 if practice_skip_cooldowns else 2.5
			if vfx:
				vfx.spawn_ghost(global_position, sprite_player.get_current_frame_snapshot(), PARADOX_CYAN, 0.22)
			global_position.x = clampf(global_position.x + float(facing) * 68.0, 28.0, 612.0)
			global_position.y = maxf(60.0, global_position.y - 58.0)
			velocity = Vector2(float(facing) * 70.0, -70.0)
			invincible_timer = maxf(invincible_timer, 0.14)
			AudioManager.play_sfx("jump_double", -2.5, 1.32)
			if vfx:
				vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), PARADOX_GOLD, 12, false)
				vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "折纸跃迁!", PARADOX_CYAN)
			return
		# 默认/前/下：反转悖论球（逆向拉扯 + 叠欠账）
		skill1_cd = 0.0 if practice_skip_cooldowns else 2.2
		var p := spawn_pixel_projectile(global_position + Vector2(float(facing) * 18.0, -24.0), Vector2(float(facing) * (185.0 + float(level) * 28.0), 0.0), 8 + level * 3, PARADOX_VIOLET, 6.0 + float(level) * 1.5)
		p.knockback = Vector2(-float(facing) * (120.0 + float(level) * 22.0), -115.0) # 反直觉拉回！
		p.on_hit_callback = func(enemy: PixelFighter) -> void:
			add_causality_stack(enemy, 2 if dir == "down" else 1)
			if vfx:
				vfx.spawn_floating_label(enemy.global_position + Vector2(0.0, -38.0), "逆向拉扯!", PARADOX_CYAN)
		AudioManager.play_sfx("skill_wave", -3.0, 1.18)
		return

	# 技能 2（4 方向差异化）
	if dir == "up":
		# 局部时间凝滞（凌空定格）
		skill2_cd = 0.0 if practice_skip_cooldowns else 3.6
		var center := global_position + Vector2(float(facing) * 20.0, -26.0)
		var rad: float = 72.0 + float(level) * 12.0
		AudioManager.play_sfx("parry", -2.5, 0.85)
		if vfx:
			vfx.spawn_hit_sparks(center, PARADOX_CYAN, 16, true)
		for node in get_tree().get_nodes_in_group("fighters"):
			if node is PixelFighter and node != self and not (node as PixelFighter).is_ko:
				var enemy := node as PixelFighter
				if (enemy.global_position + Vector2(0.0, -24.0)).distance_to(center) <= rad:
					if enemy.take_damage(7 + level * 2, Vector2.ZERO, self, false):
						enemy.velocity = Vector2.ZERO
						enemy.movement_root_sources[get_instance_id()] = true
						_frozen_targets[enemy.get_instance_id()] = {"target": enemy, "pos": enemy.global_position, "timer": 0.60 + float(level) * 0.12}
						add_causality_stack(enemy, 1)
						if vfx:
							vfx.spawn_floating_label(enemy.global_position + Vector2(0.0, -38.0), "时间凝滞!", PARADOX_CYAN)
		return
	if dir == "down":
		# 时间错位防反
		skill2_cd = 0.0 if practice_skip_cooldowns else 3.4
		_phase_counter_timer = 0.36 + float(level) * 0.06
		AudioManager.play_sfx("charge_2", -2.5, 1.38)
		if vfx:
			vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "时间错位!", PARADOX_GOLD)
		return
	if dir == "forward":
		# 时间回响穿刺
		skill2_cd = 0.0 if practice_skip_cooldowns else 3.0
		velocity = Vector2(float(facing) * (255.0 + float(level) * 25.0), -20.0)
		AudioManager.play_sfx("dash", -2.0, 1.25)
		if perform_melee_box(58.0, 9 + level * 2, Vector2(float(facing) * 145.0, -100.0), false):
			for node in get_tree().get_nodes_in_group("fighters"):
				if node is PixelFighter and node != self and (node as PixelFighter).global_position.distance_to(global_position) < 80.0:
					add_causality_stack(node as PixelFighter, 1)
		return

	# 中性 I：两段式莫比乌斯时间锚点 / 倒带
	if not _anchor_active:
		_anchor_active = true
		_anchor_pos = global_position
		_anchor_level = level
		_anchor_duration = 5.0 + float(level - 1) * 1.5
		_anchor_timer = _anchor_duration
		skill2_cd = 0.22
		AudioManager.play_sfx("charge_1", -2.5, 1.30)
		if vfx:
			vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "时间锚点Lv%d!" % level, PARADOX_GOLD)
	else:
		var leave_pos := global_position
		_anchor_active = false
		_anchor_timer = 0.0
		skill2_cd = 0.0 if practice_skip_cooldowns else 4.4
		for node in get_tree().get_nodes_in_group("fighters"):
			if node is PixelFighter and node != self and not (node as PixelFighter).is_ko:
				if (node as PixelFighter).global_position.distance_to(leave_pos) <= 52.0:
					(node as PixelFighter).take_damage(8 + _anchor_level * 3, Vector2(-float(facing) * 155.0, -125.0), self, true)
		var heal: int = _compute_rewind_heal(15 + (_anchor_level - 1) * 4)
		global_position = _anchor_pos
		velocity = Vector2.ZERO
		invincible_timer = maxf(invincible_timer, 0.20)
		if heal > 0:
			hp = mini(max_hp, hp + heal)
			hp_changed.emit(self, hp, max_hp)
		AudioManager.play_sfx("tech_roll", -1.5, 0.85)
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), PARADOX_CYAN, 14, false)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -40.0), ("时间倒带 +%dHP" % heal) if heal > 0 else "时间倒带!", PARADOX_CYAN)

func _compute_rewind_heal(cap: int) -> int:
	var best_hp: int = hp
	for s in _hp_history:
		if _run_time - float(s["t"]) <= 2.0:
			best_hp = maxi(best_hp, int(s["hp"]))
	return mini(cap, int(round(float(maxi(0, best_hp - hp)) * 0.30)))

func on_ultimate_cast() -> void:
	invincible_timer = maxf(invincible_timer, 0.65)
	AudioManager.play_sfx("ult_cast", -1.5, 1.08)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_floating_label(global_position + Vector2(0.0, -44.0), "莫比乌斯审判!!", PARADOX_VIOLET)
	var ult := spawn_pixel_projectile(global_position + Vector2(float(facing) * 22.0, -26.0), Vector2(float(facing) * 300.0, 0.0), 28, PARADOX_VIOLET, 14.0, true)
	ult.on_hit_callback = func(enemy: PixelFighter) -> void:
		var tid: int = enemy.get_instance_id()
		if _causality_debts.has(tid):
			var stacks: int = int((_causality_debts[tid] as Dictionary).get("stacks", 0))
			_causality_debts.erase(tid)
			_detonate_debt(enemy, stacks, true)

func _draw() -> void:
	super._draw()
	if is_ko:
		return
	if _phase_counter_timer > 0.0:
		draw_arc(Vector2(0.0, -24.0), 22.0, 0.0, TAU, 14, PARADOX_GOLD, 2.0, false)
	if _anchor_active:
		var la: Vector2 = to_local(_anchor_pos + Vector2(0.0, -22.0))
		draw_line(Vector2(0.0, -22.0), la, Color(PARADOX_CYAN.r, PARADOX_CYAN.g, PARADOX_CYAN.b, 0.45), 1.0, false)
		draw_arc(la, 12.0, 0.0, TAU, 12, PARADOX_GOLD, 1.5, false)
	for link in _snap_links:
		var lf: Vector2 = to_local(link["from"] as Vector2)
		var lt: Vector2 = to_local(link["to"] as Vector2)
		draw_line(lf, lt, PARADOX_GOLD, 2.0, false)
	for k in _causality_debts.keys():
		var e: Dictionary = _causality_debts[k] as Dictionary
		var t: Variant = e.get("target")
		if not is_instance_valid(t) or (t as PixelFighter).is_ko:
			continue
		var stacks: int = int(e.get("stacks", 0))
		var head: Vector2 = to_local((t as PixelFighter).global_position + Vector2(0.0, -54.0))
		draw_rect(Rect2(head - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), PARADOX_VIOLET, true)
		for idx in range(stacks):
			var ang: float = -PI * 0.5 + float(idx) * (TAU / float(MAX_STACKS)) + _clock_phase * 2.5
			draw_rect(Rect2(head + Vector2(cos(ang), sin(ang)) * 10.0 - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), PARADOX_GOLD, true)
