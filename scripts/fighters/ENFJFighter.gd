extends PixelFighter
class_name ENFJFighter

## ENFJ（主人公 · 耀光剑士）

const SkillFX := preload("res://scripts/fighters/ENFJSkillFX.gd")
const Command := preload("res://scripts/fighters/ENFJCommand.gd")
const CommandFX := preload("res://scripts/fighters/ENFJCommandFX.gd")
const COOLDOWNS := {"wave": 2.2, "pillar": 5.5, "resonate": 6.5, "decree": 6.5, "ward": 5.5, "rush": 4.5}
var _direction_cd := {"pillar": 0.0, "decree": 0.0, "ward": 0.0, "rush": 0.0}
var _cast_point: Vector2
var _salute_pending := false
var _finish_delay := -1.0
var _round_won := false
var morale_enabled := false
var morale := 0
const FollowUp := preload("res://scripts/fighters/ENFJInputBuffer.gd")
const LINK_MS := 50.0
const GROUND_ACCEL := 2040.0
const BRAKE := 2520.0
const TURN_ACCEL := 2880.0
var _follow_up := FollowUp.new()
var _move_axis := 0.0
var _light_connected := false
var _rush_ghost_ms := 0.0

const Formation := preload("res://scripts/fighters/ENFJDawnTrail.gd")
const CHARGE_START_MS := Formation.CHARGE_START_MS
const SWING_MS := Formation.SWING_MS
const STRIKE_MS := Formation.STRIKE_MS
const UltimateFX := preload("res://scripts/fighters/ENFJUltimateFX.gd")
const EMERALD := Color("#10b981")
const RADIANT_GOLD := Color("#facc15")

const MINT := Color("#76ffce")
var _phase := 0.0
var _slash_time := 0.0
var _slash_radius := 0.0
var _slash_rising := false
var _slash_gold := false
var aura_timer: float = 0.0

var _light_step := 0
var _heavy_step := 0
var _chain_time := 0.0

func _ready() -> void:
	super._ready()
	# 命中停顿会暂停角色的物理回调，短按仍应能被下一招读取。
	get_tree().physics_frame.connect(_sample_hitstop)
	perfect_guard.connect(_earn_morale)

func _earn_morale() -> void:
	if not morale_enabled or morale >= 3 or is_ko or battle_locked:
		return
	morale += 1
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_floating_label(global_position + Vector2(0, -65), "士气 +1", RADIANT_GOLD)

func register_combo_hit(dmg: int) -> void:
	super.register_combo_hit(dmg)
	if current_combo_hits == 3:
		_earn_morale()

func _sample_hitstop() -> void:
	if GameManager.hitstop_timer <= 0 or GameManager.is_pause_menu_open or is_ai_controlled or battle_locked or is_ko:
		return
	if state == State.ATTACK and _current_attack_kind != "ultimate":
		_follow_up.capture(super._read_player_input())

func _read_player_input() -> Dictionary:
	var inp := super._read_player_input()
	if inp.up_held and (inp.skill1_just or inp.skill2_just or state == State.CHARGE):
		inp.jump_just = false
	_move_axis = inp.horiz
	if state == State.ATTACK or state == State.DASH:
		_follow_up.capture(inp)
		if _can_link_light(inp):
			_enter_state(State.IDLE if is_on_floor() else State.AIR)
		else:
			# 此时只保留一个指令，避免再进入基类的跳跃和普通攻击缓冲。
			inp.jump_just = false
			inp.light_just = false
			inp.heavy_just = false
			return inp
	if state in [State.IDLE, State.RUN, State.AIR]:
		_follow_up.consume(inp)
	return inp

func _can_link_light(inp: Dictionary) -> bool:
	# 挥空、被格挡和第五段保留完整收招。
	if state != State.ATTACK or _current_attack_kind != "light" or not _light_connected or _light_step >= 5:
		return false
	var remaining := float(sprite_player.current_action.get("duration_ms", 0)) - sprite_player.elapsed_ms
	if remaining > LINK_MS:
		return false
	match _follow_up.key:
		"light_just", "heavy_just": return not (is_on_floor() and inp.down_held and absf(inp.horiz) < 0.1)
		"skill1_just", "skill2_just":
			var aim := inp.duplicate()
			_follow_up.restore_direction(aim)
			return can_charge(_follow_up.key.trim_suffix("_just"), aim)
	return false

static func _move(slot: String, dir: String) -> String:
	if slot == "skill1":
		return "pillar" if dir == "forward" else "wave"
	match dir:
		"up": return "decree"
		"down": return "ward"
		"forward": return "rush"
	return "resonate"

func cooldown(move: String) -> float:
	if practice_skip_cooldowns:
		return 0.0
	match move:
		"wave": return skill1_cd
		"resonate": return skill2_cd
	return _direction_cd[move]

func can_charge(slot: String, inp: Dictionary) -> bool:
	var dir := "neutral"
	if inp.get("up_held", false):
		dir = "up"
	elif inp.get("down_held", false):
		dir = "down"
	elif absf(inp.get("horiz", 0.0)) > 0.15:
		dir = "forward"
	return cooldown(_move(slot, dir)) <= 0.0

func _charge_pose() -> String:
	if charging_slot == "skill1" and charge_dir == "down":
		return "quake_charge"
	var move := _move(charging_slot, charge_dir)
	return move + "_charge" if move in _direction_cd else charging_slot + "_charge"

func _begin_charge(slot: String, dir: String) -> void:
	if is_on_floor():
		velocity.x *= 0.35
	super._begin_charge(slot, dir)
	jump_buffer_timer = 0.0
	var pose := _charge_pose()
	if pose != sprite_player.current_action_id:
		sprite_player.play(pose, true)

func _process_charge(delta: float, inp: Dictionary) -> void:
	var previous_level := charge_level
	super._process_charge(delta, inp)
	if state != State.CHARGE:
		return
	# 蓄力中仍能改向，换姿势时沿用已积累的时间。
	var pose := _charge_pose()
	var changed := sprite_player.current_action_id != pose
	if changed:
		if not sprite_player.play(pose, true):
			return
		var duration := float(sprite_player.current_action.duration_ms)
		var ms := charge_elapsed * 1000.0
		sprite_player.elapsed_ms = fmod(ms, duration) if sprite_player.current_action.loop else minf(ms, duration - 1.0)
	# 满蓄后保持亮剑帧，避免蓄力循环回到未点亮的起手。
	if pose == "skill1_charge" and charge_level == 3 and (previous_level < 3 or changed):
		var frames: Array = sprite_player.current_action.frames
		if frames.size() >= 3:
			sprite_player.elapsed_ms = float(frames[2].start_ms)
			sprite_player.speed_scale = 0.0

func _process_locomotion(delta: float, inp: Dictionary, rooted: bool) -> void:
	var before := velocity.x
	super._process_locomotion(delta, inp, rooted)
	if not is_on_floor() or state not in [State.IDLE, State.RUN] or rooted:
		return
	# move_and_slide 前仍接触地面，起跳这一帧就应显示腾空姿势。
	if velocity.y < 0.0:
		_enter_state(State.AIR)
		return
	var axis := float(inp.get("horiz", 0.0))
	if absf(before) > 88.0:
		if before * axis < 0:
			sprite_player.play("pivot")
		elif is_zero_approx(axis) and sprite_player.current_action_id != "brake":
			sprite_player.play("brake")
	elif sprite_player.current_action_id == "brake" and not is_zero_approx(axis):
		sprite_player.play("run")
	var accel := BRAKE if is_zero_approx(axis) else (TURN_ACCEL if before * axis < 0 else GROUND_ACCEL)
	velocity.x = move_toward(before, axis * get_effective_move_speed(), accel * delta)

func _process_guard(delta: float, inp: Dictionary) -> void:
	# 松开防御的同一帧就能移动、闪身或出招。
	if not inp.get("down_held", false) and is_on_floor():
		_was_guarding = false
		_process_locomotion(delta, inp, not movement_root_sources.is_empty())
		return
	super._process_guard(delta, inp)

func _attack_animation(kind: String) -> String:
	_light_connected = false
	_chain_time = 0.92
	var step: int
	if kind == "light":
		_heavy_step = 0
		_light_step = _light_step % 5 + 1
		step = _light_step
	else:
		_light_step = 0
		_heavy_step = _heavy_step % 3 + 1
		step = _heavy_step
	var action := "%s_%d" % [kind, step]
	return action if sprite_player.has_action(action) else super._attack_animation(kind)

func _on_action_event(action_id: String, event_type: String, frame_index: int) -> void:
	if state != State.ATTACK or is_ko or battle_locked:
		return
	if action_id == "ultimate":
		if event_type == "advance":
			AudioManager.play_sfx("dash", -2.0, 0.74)
		elif event_type == "strikes":
			_strike_ultimate()
		return
	if event_type != "strikes":
		return
	if action_id in ["decree", "ward", "pillar"]:
		var order := Command.new()
		order.reflected.connect(_earn_morale, CONNECT_ONE_SHOT)
		order.cast(self, action_id, _cast_point)
		return
	if action_id == "quake":
		# S + U 弦月升斩沿用原资源 ID，只在刃口由低位扫至腰间时结算一次。
		SkillFX.new().play(self, "quake")
		perform_melee_box(64.0, 10 + charge_level * 2, Vector2(facing * 124.0, -205.0 - 20.0 * charge_level), true)
		return
	var heavy := _current_attack_kind == "heavy"
	_slash_gold = heavy or _light_step == 5 or aura_timer > 0.0
	_slash_rising = _heavy_step == 2 if heavy else _light_step in [2, 5]
	_slash_time = 0.15
	_slash_radius = 48.0 if heavy else 35.0 + _light_step - 1
	if held_weapon == "saber":
		super._on_action_event(action_id, event_type, frame_index)
		return
	if _current_attack_kind == "heavy":
		var damage := 12 + _heavy_step + (2 if aura_timer > 0.0 else 0)
		perform_melee_box(48.0, damage, Vector2(facing * 210.0, -140.0), true)
		return
	var damage := 9 if _light_step >= 4 else 7
	if aura_timer > 0.0:
		damage += 1
	var finisher := _light_step == 5
	var push := Vector2(facing * (160.0 if finisher else 120.0), -135.0 if finisher else -72.0)
	perform_melee_box(35.0 + _light_step - 1, damage, push, false)
	# 普通挥空额外两帧，终结段本身已有更长的收招时间。
	if _attack_hit_ids.is_empty() and not finisher:
		sprite_player.speed_scale *= 9.0 / 11.0

func _play_cast(action: String) -> void:
	_attack_hit_ids.clear()
	_current_attack_kind = action
	if sprite_player.has_action(action):
		_enter_state(State.ATTACK)
		sprite_player.play(action, true)

func get_effective_move_speed() -> float:
	return super.get_effective_move_speed() * (1.14 if aura_timer > 0.0 else 1.0)

func get_attack_speed_mult() -> float:
	return super.get_attack_speed_mult() * (1.15 if aura_timer > 0.0 else 1.0)

func get_active_buff_status() -> String:
	var parts: Array[String] = []
	if morale_enabled:
		parts.append("士气 %d/3" % morale)
	if aura_timer > 0.0:
		parts.append("耀光气焰 %.1fs" % aura_timer)
	var base_s: String = super.get_active_buff_status()
	if base_s != "":
		parts.append(base_s)
	return " · ".join(parts)

func reset_for_new_round(spawn_pos: Vector2, keep_ep_ratio: float = 0.3) -> void:
	for fx in get_tree().get_nodes_in_group("enfj_effects"):
		if fx is Command and fx.owner_fighter == self:
			fx.dispel()
		elif fx is SkillFX and fx.source_fighter == self:
			fx.queue_free()
	for key in _direction_cd:
		_direction_cd[key] = 0.0
	_salute_pending = false
	_finish_delay = -1.0
	morale = 0
	aura_timer = 0.0
	_slash_time = 0.0
	_light_step = 0
	_heavy_step = 0
	_chain_time = 0.0
	_light_connected = false
	_move_axis = 0.0
	_follow_up.clear()
	super.reset_for_new_round(spawn_pos, keep_ep_ratio)
	if sprite_player.current_action_id != "idle":
		sprite_player.play("idle")

func _resolve_air_slam_landing() -> void:
	super._resolve_air_slam_landing()
	SkillFX.new().play(self, "slam_land", 58.0)
	if state == State.AIR and sprite_player.current_action_id == "slam":
		sprite_player.play("slam_land", true)

func _enter_state(next_state: State) -> void:
	if next_state in [State.HURT, State.KNOCKDOWN, State.SHIELD_BREAK]:
		_follow_up.clear()
		_light_connected = false
		_chain_time = 0.0
	if _salute_pending and next_state in [State.IDLE, State.AIR] and velocity.y >= 0 and is_zero_approx(velocity.x):
		state = next_state
		return
	if next_state in [State.IDLE, State.RUN] and sprite_player.current_action_id in ["pivot", "brake", "touchdown"]:
		state = next_state
		return
	# 已有下一招时，多显示一帧收势，避免中间闪过待机或跳跃姿势。
	if state in [State.ATTACK, State.DASH] and next_state in [State.IDLE, State.AIR] and not _follow_up.key.is_empty():
		state = next_state
		return
	# 按住下键落地仍立即架防，短暂保留触地姿势。其余输入照常打断收招。
	if next_state in [State.IDLE, State.GUARD] and sprite_player.current_action_id == "slam_land":
		state = next_state
		return
	super._enter_state(next_state)

func _on_action_finished(action_id: String) -> void:
	if battle_locked:
		return
	if action_id in ["slam_land", "salute", "recover", "brake", "pivot", "touchdown"] and state in [State.IDLE, State.RUN]:
		sprite_player.play("idle" if state == State.IDLE else "run")
		return
	super._on_action_finished(action_id)
	if state == State.IDLE and _follow_up.key.is_empty() and action_id in ["light_5", "heavy", "heavy_2", "heavy_3"]:
		sprite_player.play("recover")

func salute() -> void:
	_salute_pending = true
	sprite_player.play("salute", true)

func finish_round(won: bool) -> void:
	_salute_pending = false
	_round_won = won
	_finish_delay = 0.22 if won else 0.08

func _update_pose(was_grounded: bool) -> void:
	if battle_locked:
		queue_redraw()
		if is_zero_approx(_finish_delay) and is_on_floor():
			_finish_delay = -1.0
			state = State.IDLE if _round_won else State.KNOCKDOWN
			sprite_player.play("victory" if _round_won else "defeat", true)
		return
	# 开场礼只占用空闲时间。移动、出招、跳跃仍由原状态机立即响应。
	if _salute_pending:
		if state not in [State.IDLE, State.AIR] or velocity.y < 0 or not is_zero_approx(velocity.x):
			_salute_pending = false
		else:
			_salute_pending = not (is_on_floor() and state == State.IDLE)
			return
	if state != State.AIR or air_slamming or sprite_player.current_action_id == "slam_land":
		return
	if is_on_floor() and not was_grounded and velocity.y >= 0:
		sprite_player.play("touchdown")
	elif not is_on_floor():
		var pose := "takeoff" if velocity.y < -108 else ("descend" if velocity.y > 65 else "float_peak")
		if sprite_player.current_action_id != pose:
			sprite_player.play(pose)

func _tick_timers(delta: float) -> void:
	super._tick_timers(delta)
	for key in _direction_cd:
		_direction_cd[key] = 0.0 if practice_skip_cooldowns else maxf(0.0, _direction_cd[key] - delta)
	if practice_skip_cooldowns:
		skill1_cd = 0.0
		skill2_cd = 0.0

func _physics_process(delta: float) -> void:
	# 先恢复默认动画。有效指令会在本帧渲染前覆盖它，过期或冷却中的指令也不会卡住收势。
	if state in [State.IDLE, State.AIR] and not _follow_up.key.is_empty():
		sprite_player.play("idle" if state == State.IDLE else "jump")
	if is_ai_controlled or battle_locked or is_ko:
		_follow_up.clear()
		_move_axis = 0.0
	else:
		_follow_up.tick(delta)
	_phase += delta
	_slash_time = maxf(0.0, _slash_time - delta)
	if aura_timer > 0.0:
		aura_timer = maxf(0.0, aura_timer - delta)
	_chain_time = maxf(0.0, _chain_time - delta)
	if _chain_time <= 0.0 and state != State.ATTACK:
		_light_step = 0
		_heavy_step = 0
	var grounded := is_on_floor()
	if _finish_delay > 0:
		_finish_delay = maxf(0, _finish_delay - delta)
	super._physics_process(delta)
	_update_pose(grounded)
	if state == State.GUARD and sprite_player.current_action_id == "slam_land" and sprite_player.elapsed_ms >= 100:
		sprite_player.play("guard")

func _process_attack(delta: float) -> void:
	if _current_attack_kind == "ultimate" and sprite_player.elapsed_ms < STRIKE_MS:
		_lead_charge(delta)
		return
	super._process_attack(delta)
	if _current_attack_kind == "light" and _light_step < 5 and is_on_floor() and _move_axis * facing > 0.15:
		_step_forward(delta)
	if _current_attack_kind == "rush" and sprite_player.elapsed_ms < 150.0:
		_check_rush_hit()
		if sprite_player.elapsed_ms >= _rush_ghost_ms:
			_rush_ghost_ms += 45.0
			var vfx := PixelVFX.get_current(get_tree())
			if vfx:
				vfx.spawn_ghost(global_position, sprite_player.get_current_frame_snapshot(), MINT, 0.12)

func _step_forward(delta: float) -> void:
	# 按住前方向才跟步，不自动追踪、转身或改变判定框。
	var speed := get_effective_move_speed() * absf(_move_axis)
	var stride := speed if _light_connected else speed * 0.68
	for other in get_tree().get_nodes_in_group("fighters"):
		if other is PixelFighter and other != self and not other.is_ko:
			var gap: Vector2 = other.global_position - global_position
			if gap.x * facing >= 0.0 and absf(gap.y) <= 34:
				stride = minf(stride, maxf(0, gap.x * facing - 24) / delta)
	velocity.x = facing * stride

func _check_rush_hit() -> void:
	# 正面碰上迎面闪身时用盾截停，后方和擦身而过的闪身仍能避开。
	for foe in get_tree().get_nodes_in_group("fighters"):
		if not (foe is PixelFighter) or foe.state != State.DASH or foe.facing == facing or foe.battle_locked or _attack_hit_ids.has(foe.get_instance_id()):
			continue
		var gap: Vector2 = foe.global_position - global_position
		if gap.x * facing >= 0 and gap.x * facing <= 34 and absf(gap.y) < 29:
			foe.dash_timer = 0.0
			foe.invincible_timer = 0.0
	# 与起手共用命中记录，冲刺途中接触同一目标只结算一次。
	perform_melee_box(58.0, 11 + charge_level * 2, Vector2(facing * 215.0, -145.0), true)

func _on_melee_hit_landed(enemy: PixelFighter, _is_heavy: bool) -> void:
	if _current_attack_kind == "light":
		_light_connected = true
	if _current_attack_kind == "rush":
		SkillFX.new().impact(self, enemy.global_position + Vector2(0, -24), RADIANT_GOLD, true)

func on_charge_skill_release(slot: String, level: int, dir: String) -> void:
	charge_level = level
	var move := _move(slot, dir)
	if cooldown(move) > 0:
		return
	var cd := 0.0 if practice_skip_cooldowns else float(COOLDOWNS[move])
	if move in _direction_cd:
		_direction_cd[move] = cd
		if move != "rush":
			_cast_point = Command.landing(self, move, charge_elapsed)
			_play_cast(move)
			return
	elif slot == "skill1":
		skill1_cd = cd
	else:
		skill2_cd = cd
	var vfx := PixelVFX.get_current(get_tree())
	if slot == "skill1":
		_play_cast("quake" if dir == "down" else ("rise" if dir == "up" else "wave"))
		if dir == "down":
			AudioManager.play_sfx("wind_boost", -3.0, 1.24 - 0.06 * level)
			AudioManager.play_sfx("swing_heavy", -4.0, 1.26)
			return
		SkillFX.new().play(self, _current_attack_kind)
		# 猎隼占用原有的一条弹道，二、三段蓄力分别追加一、两道羽刃。
		AudioManager.play_sfx("skill_wave", -5.0, 1.05 + float(level) * 0.08)
		AudioManager.play_sfx("enfj_falcon", -5.5, 1.14 if dir == "up" else 1.0)
		var dir_y: float = -0.52 if dir == "up" else 0.0
		for i in range(level):
			var spread: float = (float(i) - float(level - 1) * 0.5) * 0.19
			var vdir := Vector2(float(facing), dir_y + spread).normalized()
			var main := i == floori(level * 0.5)
			var damage := 8 + level * 2 if main else 6
			var start := global_position + Vector2(facing * (16 + i * 8), -24)
			var p := spawn_pixel_projectile(start, vdir * (220 + level * 28), damage, EMERALD if i < 2 else RADIANT_GOLD, 5.0 + level)
			p.draw_effect = SkillFX.draw_wave.bind(main)
			p.on_hit_callback = _wave_impact.bind(p.color)
			p.knockback = Vector2(float(facing) * 145.0, -95.0)
	else:
		_rush_ghost_ms = 0.0
		_play_cast("rush" if dir == "forward" else "resonate")
		if dir == "forward":
			SkillFX.new().play(self, "rush")
			# 前冲破阵突斩
			velocity = Vector2(float(facing) * 290.0, -40.0)
			invincible_timer = maxf(invincible_timer, 0.14)
			AudioManager.play_sfx("enfj_lion", -5.5, 1.12 - 0.055 * level)
			_check_rush_hit()
		else:
			var previous_hp := hp
			aura_timer = maxf(aura_timer, 2.0 + level * 0.7 + morale * 0.3)
			var heal := 2 + level * 2 + morale
			morale = 0
			hp = mini(max_hp, hp + heal)
			SkillFX.new().play(self, "resonate", _rally_radius(), hp > previous_hp)
			hp_changed.emit(self, hp, max_hp)
			ep = minf(100.0, ep + 4.0 * level)
			ep_changed.emit(self, ep)
			AudioManager.play_sfx("aura_buff", -2.5, 1.05)
			if vfx:
				vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), RADIANT_GOLD, 18, true)
				var label := "+%d HP" % (hp - previous_hp) if hp > previous_hp else "战旗共鸣"
				var label_pos := global_position + Vector2(0, -127)
				label_pos.y = maxf(65.0, label_pos.y)
				vfx.spawn_floating_label(label_pos, label, MINT)
			for enemy in get_tree().get_nodes_in_group("fighters"):
				if enemy is PixelFighter and enemy != self and global_position.distance_to(enemy.global_position) <= _rally_radius():
					var side := signf(enemy.global_position.x - global_position.x)
					enemy.take_damage(4 + level * 2, Vector2((side if side else facing) * 185.0, -135.0), self, true)

func _wave_impact(enemy: PixelFighter, tint: Color) -> void:
	SkillFX.new().impact(self, enemy.global_position + Vector2(0, -24), tint)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(enemy.global_position + Vector2(0,-24), tint, 5)

func _rally_radius() -> float:
	return 54.0 + charge_level * 12.0

func on_ultimate_cast() -> void:
	velocity = Vector2.ZERO
	invincible_timer = maxf(invincible_timer, 0.78)
	aura_timer = maxf(aura_timer, 6.0)
	AudioManager.play_sfx("enfj_dawn", -1.5, 1.0)
	UltimateFX.new().play(self)
	_play_cast("ultimate")
	if sprite_player.has_action("ultimate"):
		SkillFX.new().play(self, "ultimate")
	else:
		_strike_ultimate()

func _lead_charge(delta: float) -> void:
	velocity = Vector2.ZERO
	var ms := sprite_player.elapsed_ms
	if ms < CHARGE_START_MS or ms >= SWING_MS:
		return
	# 水平突进受平台边缘和近身距离限制，敌人可以跳出攻击线路。
	var ground: Dictionary = GameManager.get_stage_meta(GameManager.selected_stage)["ground"]
	var edge: float = ground.pos.x + facing * (ground.size.x * 0.5 - 11)
	var distance := (edge - global_position.x) * facing
	for enemy in get_tree().get_nodes_in_group("fighters"):
		if enemy is PixelFighter and enemy != self and not enemy.is_ko:
			var offset: Vector2 = enemy.global_position - global_position
			if absf(offset.y) <= 40 and offset.x * facing >= -10:
				distance = minf(distance, offset.x * facing - 32.0)
	if distance <= 0.5:
		# 提前抵达时直接进入举剑帧，沿用同一次斩击事件。
		sprite_player.elapsed_ms = SWING_MS
		invincible_timer = minf(invincible_timer, 0.11)
		return
	velocity.x = facing * minf(1360.0, distance / delta)

func _strike_ultimate() -> void:
	velocity.x = 0
	AudioManager.play_sfx("skill_wave", -4.0, 0.74)
	GameManager.trigger_shake(4.0, 0.18, Vector2(facing, 0))
	for target in get_tree().get_nodes_in_group("fighters"):
		if not (target is PixelFighter) or target == self or target.is_ko:
			continue
		var offset: Vector2 = target.global_position - global_position
		if offset.x * facing < -10 or offset.x * facing > 64 or absf(offset.y) > 40:
			continue
		if target.take_damage(34, Vector2(facing * 290.0, -210.0), self, true, true, false):
			AudioManager.play_sfx("glass_shatter" if target.is_ko else "block", -7.0, 0.68)
			UltimateFX.new().play(self, target)
			GameManager.trigger_shake(6.0, 0.2, Vector2(facing, 0))

func _draw() -> void:
	if state not in [State.CHARGE, State.GUARD]:
		super._draw()
	if sprite_player.current_action_id == "victory":
		var t := sprite_player.elapsed_ms / 1000.0
		var reveal := smoothstep(0.25, 0.52, t)
		Formation.wings(self, Vector2(0,-25), 48 * reveal, -0.32, 0.74 * reveal)
		Formation.glint(self, Vector2(facing * 12,-44), reveal * (5 + 2 * sin(t * 12)), RADIANT_GOLD)
	if is_ko or (battle_locked and _finish_delay < 0):
		return
	var center := Vector2(0,-23)
	if aura_timer > 0.0:
		for i in 6:
			var t := fmod(_phase * 0.85 + i / 6.0, 1.0)
			var pos := Vector2(18 * cos(i * 2.4 + t), -5 - 45 * t)
			draw_rect(Rect2(pos.round(),Vector2(2,3)),Color(RADIANT_GOLD, sin(t*PI)))
	if state == State.GUARD and parry_timer > 0:
		UltimateFX.sun(self,center+Vector2(13*facing,0),21,0,parry_timer/0.14)
	if state == State.CHARGE:
		var move := _move(charging_slot, charge_dir)
		if move in ["decree", "ward", "pillar"]:
			CommandFX.charge(self, move, Command.landing(self, move, charge_elapsed))
		else:
			SkillFX.charge(self, charge_level, charge_elapsed, charging_slot == "skill2", charge_dir, facing)
	if air_slamming and sprite_player.current_action_id == "slam":
		Formation.draw_dive(self, sprite_player.frame_index, sprite_player.elapsed_ms, facing)
	if state != State.ATTACK:
		return
	if _current_attack_kind == "quake":
		SkillFX.upswing(self, facing, charge_level, sprite_player.elapsed_ms)
	if _current_attack_kind in ["light", "heavy"] and _slash_time > 0:
		_draw_cut(center,1-_slash_time/0.15,_slash_radius,RADIANT_GOLD if _slash_gold else MINT,_slash_rising)

func _draw_cut(center: Vector2, t: float, radius: float, col: Color, rising: bool) -> void:
	if t >= 1:
		return
	SkillFX.cut(self, center, radius, t, facing, rising, _slash_gold)
	draw_set_transform(center,0,Vector2(facing,-1 if rising else 1))
	var angle := lerpf(-0.3,1.48,sqrt(t))
	draw_arc(Vector2.ZERO,radius,angle-1.65,angle,20,Color(col,0.42*(1-t)),6)
	draw_arc(Vector2.ZERO,radius+2,angle-1.35,angle,18,Color(col,1-t),2)
	draw_arc(Vector2.ZERO,radius+1,angle-0.68,angle,10,Color.WHITE,1)
