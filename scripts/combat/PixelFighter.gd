extends CharacterBody2D
class_name PixelFighter

## MBTI Brawl Pixel 2.0 通用平台大乱斗战斗底座（彻底解耦，无任何单角色硬编码）
## 完整移植原项目通用机制：护盾破防、完美格挡、快落空砸、受身、弹墙、连击递减、
## U/I 三档蓄力+4方向派生、O 必杀大招、手持武器与战术 Buff、练习场规则。

signal hp_changed(fighter: PixelFighter, new_hp: int, max_hp: int)
signal ep_changed(fighter: PixelFighter, new_ep: float)
signal shield_changed(fighter: PixelFighter, shield_hp: float)
signal perfect_guard
signal ko_triggered(victim: PixelFighter, attacker: PixelFighter, by_ultimate: bool)

enum State { IDLE, RUN, AIR, DASH, GUARD, CHARGE, ATTACK, HURT, SHIELD_BREAK, KNOCKDOWN }

@export var player_index: int = 1
@export var fighter_id: String = "enfj"
@export var fighter_name: String = "ENFJ"
@export var accent_color: Color = Color("#10b981")
@export var max_hp: int = 110
@export var move_speed: float = 136.0
@export var jump_velocity: float = -295.0
@export var gravity_force: float = 780.0

var hp: int = 110
var ep: float = 0.0
var shield_hp: float = 100.0
var facing: int = 1
var state: State = State.IDLE
var is_ko: bool = false
var battle_locked: bool = false

# AI 与练习场支持
var is_ai_controlled: bool = false
var ai_input: Dictionary = {}
var practice_full_energy: bool = false
var practice_skip_cooldowns: bool = false

# 平台大乱斗核心手感状态
var air_jumps_left: int = 1
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var attack_buffer: String = ""
var attack_buffer_timer: float = 0.0
var dash_timer: float = 0.0
var dash_cd: float = 0.0
var dash_ghost_timer: float = 0.0
var hurt_timer: float = 0.0
var shield_broken_timer: float = 0.0
var invincible_timer: float = 0.0
var parry_timer: float = 0.0
var _was_guarding: bool = false
var fast_falling: bool = false
var air_slamming: bool = false
var _tech_window_timer: float = 0.0
var _wall_bounced_in_stun: bool = false
var _was_on_floor: bool = true

# 连击统计与递减保护
var current_combo_hits: int = 0
var current_combo_damage: int = 0
var _combo_expire_timer: float = 0.0

# 技能冷却与三档蓄力状态机（U / I）
var skill1_cd: float = 0.0
var skill2_cd: float = 0.0
var charging_slot: String = ""
var charge_elapsed: float = 0.0
var charge_level: int = 1
var charge_dir: String = "neutral"
var _last_charge_level: int = 1

# 通用道具 Buff、手持武器与状态控制
var held_weapon: String = "" # "saber" / "hammer" / "blaster"
var weapon_ammo: int = 0
var speed_buff_timer: float = 0.0
var aegis_buff_timer: float = 0.0
var glide_buff_timer: float = 0.0
var paint_slow_timer: float = 0.0
var paint_slow_mult: float = 1.0
var movement_root_sources: Dictionary = {}

# 当前攻击阶段数据
var _current_attack_kind: String = ""
var _attack_hit_ids: Dictionary = {}
var _pending_strike_fallback: float = 0.0

var sprite_player: AtelierSpritePlayer

func _ready() -> void:
	add_to_group("fighters")
	collision_layer = 2
	collision_mask = 1 | 4
	_apply_roster_meta()
	hp = max_hp
	facing = 1 if player_index == 1 else -1
	_build_collision_and_visuals()
	load_character_pack(fighter_id)

func _apply_roster_meta() -> void:
	var meta: Dictionary = GameManager.get_fighter_meta(fighter_id)
	fighter_name = String(meta.get("name", fighter_id.to_upper()))
	accent_color = Color(String(meta.get("color", "#38bdf8")))
	max_hp = int(meta.get("hp", 100))
	move_speed = float(meta.get("speed", 136.0))
	jump_velocity = float(meta.get("jump", -295.0))

func _build_collision_and_visuals() -> void:
	if get_node_or_null("CollisionShape2D") == null:
		var col := CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var rect := RectangleShape2D.new()
		rect.size = Vector2(20.0, 44.0)
		col.shape = rect
		col.position = Vector2(0.0, -22.0)
		add_child(col)

	sprite_player = AtelierSpritePlayer.new()
	sprite_player.name = "AtelierSpritePlayer"
	sprite_player.pixel_scale = 0.5
	sprite_player.facing = facing
	if player_index == 2:
		sprite_player.tint_color = Color(1.0, 0.93, 0.96, 1.0)
	add_child(sprite_player)
	sprite_player.action_event.connect(_on_action_event)
	sprite_player.action_finished.connect(_on_action_finished)

func load_character_pack(fid: String) -> void:
	fighter_id = fid
	var dir_path: String = GameManager.get_fighter_pack_dir(fid)
	var pack: Dictionary = AtelierCharacterLoader.load_character_pack(dir_path, fid)
	sprite_player.set_character_pack(pack)
	_enter_state(State.IDLE)

func get_active_buff_status() -> String:
	var parts: Array[String] = []
	if held_weapon != "" and weapon_ammo > 0:
		var w_label: String = "光剑" if held_weapon == "saber" else ("重锤" if held_weapon == "hammer" else "激光枪")
		parts.append("%s(%d)" % [w_label, weapon_ammo])
	if speed_buff_timer > 0.0:
		parts.append("疾风%.0fs" % ceilf(speed_buff_timer))
	if aegis_buff_timer > 0.0:
		parts.append("圣盾%.0fs" % ceilf(aegis_buff_timer))
	if glide_buff_timer > 0.0:
		parts.append("滑翔%.0fs" % ceilf(glide_buff_timer))
	return " · ".join(parts)

func reset_for_new_round(spawn_pos: Vector2, keep_ep_ratio: float = 0.3) -> void:
	global_position = spawn_pos.round()
	velocity = Vector2.ZERO
	hp = max_hp
	ep = 100.0 if practice_full_energy else clampf(ep * keep_ep_ratio, 0.0, 100.0)
	shield_hp = 100.0
	is_ko = false
	facing = 1 if player_index == 1 else -1
	sprite_player.facing = facing
	air_jumps_left = 1
	jump_buffer_timer = 0.0
	attack_buffer = ""
	attack_buffer_timer = 0.0
	_was_guarding = false
	parry_timer = 0.0
	_current_attack_kind = ""
	hurt_timer = 0.0
	shield_broken_timer = 0.0
	dash_timer = 0.0
	dash_cd = 0.0
	skill1_cd = 0.0
	skill2_cd = 0.0
	invincible_timer = 0.0
	charging_slot = ""
	charge_elapsed = 0.0
	charge_level = 1
	fast_falling = false
	air_slamming = false
	held_weapon = ""
	weapon_ammo = 0
	speed_buff_timer = 0.0
	aegis_buff_timer = 0.0
	glide_buff_timer = 0.0
	paint_slow_timer = 0.0
	paint_slow_mult = 1.0
	movement_root_sources.clear()
	current_combo_hits = 0
	current_combo_damage = 0
	_attack_hit_ids.clear()
	_enter_state(State.IDLE)
	hp_changed.emit(self, hp, max_hp)
	ep_changed.emit(self, ep)
	shield_changed.emit(self, shield_hp)

func get_effective_move_speed() -> float:
	var spd: float = move_speed
	if paint_slow_timer > 0.0:
		spd *= paint_slow_mult
	if speed_buff_timer > 0.0:
		spd *= 1.32
	return spd

func get_attack_speed_mult() -> float:
	return 1.18 if speed_buff_timer > 0.0 else 1.0

func apply_arena_item(item_kind: String) -> void:
	var vfx := PixelVFX.get_current(get_tree())
	var pos := global_position + Vector2(0.0, -34.0)
	GameManager.record_stat(player_index, "items", 1)
	AudioManager.play_sfx("item_pickup", -3.0, 1.08)
	match item_kind:
		"heal":
			var heal: int = 24
			hp = mini(max_hp, hp + heal)
			hp_changed.emit(self, hp, max_hp)
			if vfx:
				vfx.spawn_floating_label(pos, "+%d HP" % heal, Color("#4ade80"))
		"energy":
			ep = minf(100.0, ep + 42.0)
			ep_changed.emit(self, ep)
			if vfx:
				vfx.spawn_floating_label(pos, "+42 EP", Color("#facc15"))
		"speed":
			speed_buff_timer = 7.0
			if vfx:
				vfx.spawn_floating_label(pos, "疾风之靴!", Color("#38bdf8"))
		"aegis":
			aegis_buff_timer = 7.5
			if vfx:
				vfx.spawn_floating_label(pos, "圣盾护体!", Color("#a78bfa"))
		"glide":
			glide_buff_timer = 8.0
			if vfx:
				vfx.spawn_floating_label(pos, "滑翔翼!", Color("#2dd4bf"))
		"saber", "hammer", "blaster":
			held_weapon = item_kind
			weapon_ammo = 4
			if vfx:
				vfx.spawn_floating_label(pos, "装备 %s!" % item_kind.to_upper(), Color("#fb923c"))

func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if battle_locked:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		velocity.y += gravity_force * delta
		move_and_slide()
		sprite_player.step(delta)
		return

	var inp: Dictionary = ai_input if is_ai_controlled else _read_player_input()
	if bool(inp.get("jump_just", false)):
		jump_buffer_timer = 0.10
	if bool(inp.get("light_just", false)):
		attack_buffer = "light"
		attack_buffer_timer = 0.10
	elif bool(inp.get("heavy_just", false)):
		attack_buffer = "heavy"
		attack_buffer_timer = 0.10

	var rooted: bool = not movement_root_sources.is_empty()
	match state:
		State.IDLE, State.RUN, State.AIR:
			_process_locomotion(delta, inp, rooted)
		State.DASH:
			_process_dash(delta)
		State.GUARD:
			_process_guard(delta, inp)
		State.CHARGE:
			_process_charge(delta, inp)
		State.ATTACK:
			_process_attack(delta)
		State.HURT:
			_process_hurt(delta, inp)
		State.SHIELD_BREAK:
			_process_shield_break(delta)
		State.KNOCKDOWN:
			velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
			velocity.y += gravity_force * delta

	if rooted and state != State.HURT and state != State.KNOCKDOWN:
		velocity.x = 0.0

	move_and_slide()

	# 墙角弹墙（Wall Bounce）
	if state == State.HURT and not _wall_bounced_in_stun and (global_position.x <= 28.0 or global_position.x >= 612.0) and absf(velocity.x) > 150.0:
		_wall_bounced_in_stun = true
		velocity.x = -velocity.x * 0.72
		velocity.y = minf(velocity.y, -110.0)
		hurt_timer += 0.16
		AudioManager.play_sfx("wall_bounce", -3.0, 1.0)
		GameManager.trigger_shake(4.0, 0.12, Vector2(signf(velocity.x), 0.0))
		var vfx_wb := PixelVFX.get_current(get_tree())
		if vfx_wb:
			vfx_wb.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), Color("#38bdf8"), 10, true)

	# 空中下砸落地爆发（Air Slam）
	if is_on_floor() and not _was_on_floor:
		if air_slamming:
			air_slamming = false
			fast_falling = false
			_resolve_air_slam_landing()
		elif state == State.HURT and _tech_window_timer > 0.0:
			# 落地受身翻滚（Tech Roll）
			hurt_timer = 0.0
			invincible_timer = maxf(invincible_timer, 0.22)
			velocity.x = float(facing) * 145.0
			AudioManager.play_sfx("tech_roll", -3.0, 1.1)
			var vfx_tr := PixelVFX.get_current(get_tree())
			if vfx_tr:
				vfx_tr.spawn_floating_label(global_position + Vector2(0.0, -34.0), "TECH!", Color("#38bdf8"))
			_enter_state(State.IDLE)
		fast_falling = false
	_was_on_floor = is_on_floor()

	global_position.x = clampf(global_position.x, 24.0, 616.0)
	if global_position.y > 410.0 and not is_ko:
		take_damage(max_hp, Vector2.ZERO, null)

	sprite_player.facing = facing
	sprite_player.step(delta)
	queue_redraw()

func _tick_timers(delta: float) -> void:
	if is_on_floor():
		coyote_timer = 0.10
		air_jumps_left = 1
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	attack_buffer_timer = maxf(0.0, attack_buffer_timer - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	skill1_cd = maxf(0.0, skill1_cd - delta)
	skill2_cd = maxf(0.0, skill2_cd - delta)
	invincible_timer = maxf(0.0, invincible_timer - delta)
	parry_timer = maxf(0.0, parry_timer - delta)
	_tech_window_timer = maxf(0.0, _tech_window_timer - delta)
	speed_buff_timer = maxf(0.0, speed_buff_timer - delta)
	aegis_buff_timer = maxf(0.0, aegis_buff_timer - delta)
	glide_buff_timer = maxf(0.0, glide_buff_timer - delta)
	paint_slow_timer = maxf(0.0, paint_slow_timer - delta)
	if paint_slow_timer <= 0.0:
		paint_slow_mult = 1.0
	if state != State.GUARD and state != State.SHIELD_BREAK and shield_hp < 100.0:
		shield_hp = minf(100.0, shield_hp + 14.0 * delta)
		shield_changed.emit(self, shield_hp)
	if _combo_expire_timer > 0.0:
		_combo_expire_timer -= delta
		if _combo_expire_timer <= 0.0:
			current_combo_hits = 0
			current_combo_damage = 0

func _process_locomotion(delta: float, inp: Dictionary, rooted: bool) -> void:
	var horiz: float = float(inp.get("horiz", 0.0))
	var down_held: bool = bool(inp.get("down_held", false))
	var up_held: bool = bool(inp.get("up_held", false))

	# 必杀大招（O / 6，满 100 EP）
	if bool(inp.get("ult_just", false)) and ep >= 100.0:
		if absf(horiz) > 0.1:
			facing = 1 if horiz > 0.0 else -1
		ep = 100.0 if practice_full_energy else 0.0
		ep_changed.emit(self, ep)
		on_ultimate_cast()
		return

	# 技能 1 / 技能 2 蓄力起手（U / I）
	if bool(inp.get("skill1_just", false)) and can_charge("skill1", inp):
		_begin_charge("skill1", _resolve_aim_dir(horiz, up_held, down_held))
		return
	if bool(inp.get("skill2_just", false)) and can_charge("skill2", inp):
		_begin_charge("skill2", _resolve_aim_dir(horiz, up_held, down_held))
		return

	# 闪身冲刺
	if bool(inp.get("dash_just", false)) and dash_cd <= 0.0 and not rooted:
		if absf(horiz) > 0.1:
			facing = 1 if horiz > 0.0 else -1
		_start_dash()
		return

	# 空中下砸（空中 ↓ + 重击）
	if not is_on_floor() and down_held and attack_buffer == "heavy" and attack_buffer_timer > 0.0:
		attack_buffer = ""
		attack_buffer_timer = 0.0
		air_slamming = true
		sprite_player.play("slam", true)
		fast_falling = true
		velocity.y = 390.0
		AudioManager.play_sfx("air_slam", -4.0, 1.05)
		return

	# 空中快落
	if not is_on_floor() and down_held and velocity.y > 0.0:
		fast_falling = true

	# 地面防御
	if is_on_floor() and down_held and absf(horiz) < 0.1 and jump_buffer_timer <= 0.0:
		if not _was_guarding:
			parry_timer = 0.14
		_was_guarding = true
		_enter_state(State.GUARD)
		return
	_was_guarding = false

	# 普攻 / 重击起手
	if attack_buffer_timer > 0.0 and attack_buffer != "":
		var atk: String = attack_buffer
		attack_buffer = ""
		attack_buffer_timer = 0.0
		if absf(horiz) > 0.1:
			facing = 1 if horiz > 0.0 else -1
		_start_attack(atk)
		return

	# 平台穿透下落（↓ + 跳）
	if is_on_floor() and down_held and jump_buffer_timer > 0.0 and global_position.y < 290.0:
		jump_buffer_timer = 0.0
		global_position.y += 4.0
		velocity.y = 70.0
		_enter_state(State.AIR)
		return

	# 跳跃 / 二段跳
	if jump_buffer_timer > 0.0 and not rooted:
		if coyote_timer > 0.0:
			jump_buffer_timer = 0.0
			coyote_timer = 0.0
			velocity.y = jump_velocity
			AudioManager.play_sfx("jump_double", -7.0, 0.92)
			_enter_state(State.AIR)
		elif air_jumps_left > 0:
			jump_buffer_timer = 0.0
			air_jumps_left -= 1
			sprite_player.play("jump", true)
			velocity.y = jump_velocity * 0.92
			AudioManager.play_sfx("jump_double", -5.0, 1.15)
			var vfx := PixelVFX.get_current(get_tree())
			if vfx:
				vfx.spawn_hit_sparks(global_position, accent_color, 6, false)
			_enter_state(State.AIR)

	var eff_spd: float = get_effective_move_speed()
	var accel: float = 1200.0 if is_on_floor() else 780.0
	velocity.x = move_toward(velocity.x, horiz * eff_spd, accel * delta)
	if absf(horiz) > 0.1:
		facing = 1 if horiz > 0.0 else -1

	var grav_mult: float = 1.65 if fast_falling else (0.38 if (glide_buff_timer > 0.0 and up_held and velocity.y > 0.0) else 1.0)
	velocity.y += gravity_force * grav_mult * delta
	if is_on_floor():
		_enter_state(State.RUN if absf(velocity.x) > 12.0 else State.IDLE)
	else:
		_enter_state(State.AIR)

func _resolve_aim_dir(horiz: float, up_held: bool, down_held: bool) -> String:
	if up_held:
		return "up"
	if down_held:
		return "down"
	if absf(horiz) > 0.15:
		facing = 1 if horiz > 0.0 else -1
		return "forward"
	return "neutral"

func can_charge(slot: String, _inp: Dictionary) -> bool:
	return skill1_cd <= 0.0 if slot == "skill1" else skill2_cd <= 0.0

func _begin_charge(slot: String, dir: String) -> void:
	charging_slot = slot
	charge_dir = dir
	charge_elapsed = 0.0
	charge_level = 1
	_last_charge_level = 1
	_enter_state(State.CHARGE)
	if not sprite_player.play(slot + "_charge", true) and not sprite_player.play("skill", true):
		sprite_player.play("heavy", true)

func _process_charge(delta: float, inp: Dictionary) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 720.0 * delta)
	velocity.y += gravity_force * delta
	var held: bool = bool(inp.get("skill1_held", false)) if charging_slot == "skill1" else bool(inp.get("skill2_held", false))
	var horiz: float = float(inp.get("horiz", 0.0))
	if can_charge(charging_slot, inp):
		var aim: String = _resolve_aim_dir(horiz, bool(inp.get("up_held", false)), bool(inp.get("down_held", false)))
		if aim != "neutral":
			charge_dir = aim
	charge_elapsed += delta
	charge_level = 3 if charge_elapsed >= 0.85 else (2 if charge_elapsed >= 0.36 else 1)
	if charge_level > _last_charge_level:
		_last_charge_level = charge_level
		AudioManager.play_sfx("charge_%d" % charge_level, -4.0, 1.0)
	if not held or charge_elapsed >= 1.15:
		var slot: String = charging_slot
		var lvl: int = charge_level
		var dir: String = charge_dir
		charging_slot = ""
		_enter_state(State.IDLE if is_on_floor() else State.AIR)
		on_charge_skill_release(slot, lvl, dir)

func _start_dash() -> void:
	dash_timer = 0.20
	dash_cd = 0.44
	dash_ghost_timer = 0.0
	invincible_timer = maxf(invincible_timer, 0.15)
	velocity = Vector2(float(facing) * 315.0, 0.0)
	AudioManager.play_sfx("dash", -4.0, 1.10)
	_enter_state(State.DASH)

func _process_dash(delta: float) -> void:
	dash_timer -= delta
	dash_ghost_timer -= delta
	if dash_ghost_timer <= 0.0:
		dash_ghost_timer = 0.042
		var vfx := PixelVFX.get_current(get_tree())
		if vfx:
			vfx.spawn_ghost(global_position, sprite_player.get_current_frame_snapshot(), accent_color, 0.16)
	velocity.x = move_toward(velocity.x, float(facing) * 155.0, 620.0 * delta)
	velocity.y = 0.0
	if dash_timer <= 0.0:
		_enter_state(State.IDLE if is_on_floor() else State.AIR)

func _process_guard(delta: float, inp: Dictionary) -> void:
	if (inp.get("skill1_just", false) and can_charge("skill1", inp)) or (inp.get("skill2_just", false) and can_charge("skill2", inp)):
		_was_guarding = false
		_process_locomotion(delta, inp, not movement_root_sources.is_empty())
		return
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	velocity.y += gravity_force * delta
	shield_hp = maxf(0.0, shield_hp - 12.0 * delta)
	shield_changed.emit(self, shield_hp)
	if shield_hp <= 0.0:
		_trigger_shield_break()
		return
	if not bool(inp.get("down_held", false)) or not is_on_floor():
		_was_guarding = false
		_enter_state(State.IDLE if is_on_floor() else State.AIR)

func _trigger_shield_break() -> void:
	shield_hp = 0.0
	shield_broken_timer = 1.65
	AudioManager.play_sfx("shield_break", -2.0, 1.0)
	GameManager.trigger_hitstop(0.09)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), Color("#facc15"), 18, true)
		vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "SHIELD BREAK!", Color("#facc15"))
	_enter_state(State.SHIELD_BREAK)

func _process_shield_break(delta: float) -> void:
	shield_broken_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	velocity.y += gravity_force * delta
	if shield_broken_timer <= 0.0:
		shield_hp = 60.0
		shield_changed.emit(self, shield_hp)
		_enter_state(State.IDLE if is_on_floor() else State.AIR)

func _attack_animation(kind: String) -> String:
	return kind if sprite_player.has_action(kind) else ("light" if sprite_player.has_action("light") else "idle")

func _start_attack(kind: String) -> void:
	_current_attack_kind = kind
	_attack_hit_ids.clear()
	_pending_strike_fallback = 0.0
	var spd: float = get_attack_speed_mult()
	if is_on_floor():
		velocity.x = float(facing) * (62.0 if kind == "light" else 44.0)
	AudioManager.play_sfx("swing_light" if kind == "light" else "swing_heavy", -5.0, 1.04)
	_enter_state(State.ATTACK)
	sprite_player.play(_attack_animation(kind), true, spd)
	_trigger_held_weapon_bonus(kind == "heavy")

func _trigger_held_weapon_bonus(is_heavy: bool) -> void:
	if held_weapon == "" or weapon_ammo <= 0:
		return
	weapon_ammo -= 1
	var w: String = held_weapon
	if weapon_ammo <= 0:
		held_weapon = ""
	if w == "blaster":
		spawn_pixel_projectile(global_position + Vector2(float(facing) * 18.0, -24.0), Vector2(float(facing) * 280.0, 0.0), 11, Color("#38bdf8"), 6.0)
	elif w == "hammer" and is_heavy:
		perform_melee_box(58.0, 18, Vector2(float(facing) * 260.0, -170.0), true)

func _process_attack(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
	velocity.y += gravity_force * delta

func _process_hurt(delta: float, inp: Dictionary) -> void:
	hurt_timer -= delta
	if bool(inp.get("dash_just", false)):
		_tech_window_timer = 0.18
	velocity.x = move_toward(velocity.x, 0.0, 320.0 * delta)
	velocity.y += gravity_force * delta
	if hurt_timer <= 0.0:
		_wall_bounced_in_stun = false
		_enter_state(State.IDLE if is_on_floor() else State.AIR)

func _resolve_air_slam_landing() -> void:
	AudioManager.play_sfx("hit_heavy", -3.0, 0.88)
	GameManager.trigger_shake(4.5, 0.14, Vector2(0.0, 1.0))
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(global_position, accent_color, 12, true)
	for node in get_tree().get_nodes_in_group("fighters"):
		if node is PixelFighter and node != self and not (node as PixelFighter).is_ko:
			var enemy := node as PixelFighter
			if enemy.global_position.distance_to(global_position) <= 58.0:
				var push_x: float = signf(enemy.global_position.x - global_position.x)
				if push_x == 0.0:
					push_x = float(facing)
				enemy.take_damage(12, Vector2(push_x * 185.0, -145.0), self, true)

func _enter_state(next_state: State) -> void:
	if state == next_state and state != State.ATTACK:
		return
	state = next_state
	match state:
		State.IDLE:
			sprite_player.play("idle")
		State.RUN:
			if not sprite_player.play("run"):
				sprite_player.play("idle")
		State.AIR:
			if not sprite_player.play("jump"):
				sprite_player.play("idle")
		State.DASH:
			if not sprite_player.play("dash", true):
				sprite_player.play("run")
		State.GUARD:
			if not sprite_player.play("guard"):
				sprite_player.play("idle")
		State.HURT, State.SHIELD_BREAK:
			if not sprite_player.play("hurt", true):
				sprite_player.play("idle")
		State.KNOCKDOWN:
			if not sprite_player.play("knockdown", true):
				sprite_player.play("hurt", true)

func _on_action_event(_action_id: String, event_type: String, _frame_index: int) -> void:
	if state != State.ATTACK or is_ko:
		return
	if event_type == "strikes" or event_type == "releases":
		_attack_hit_ids.clear()
		var is_heavy: bool = _current_attack_kind == "heavy"
		var reach: float = (56.0 if held_weapon == "saber" else 48.0) if is_heavy else (48.0 if held_weapon == "saber" else 40.0)
		var dmg: int = (18 if held_weapon == "saber" else 14) if is_heavy else (11 if held_weapon == "saber" else 8)
		var kb := Vector2(float(facing) * (210.0 if is_heavy else 120.0), -140.0 if is_heavy else -72.0)
		perform_melee_box(reach, dmg, kb, is_heavy)

func perform_melee_box(reach: float, dmg: int, kb: Vector2, is_heavy: bool, is_ult: bool = false) -> bool:
	var strike_center := global_position + Vector2(float(facing) * (reach * 0.55), -24.0)
	var hit_any: bool = false
	for node in get_tree().get_nodes_in_group("fighters"):
		if not (node is PixelFighter) or node == self:
			continue
		var enemy := node as PixelFighter
		if enemy.is_ko:
			continue
		var eid: int = enemy.get_instance_id()
		if _attack_hit_ids.has(eid):
			continue
		var enemy_center := enemy.global_position + Vector2(0.0, -24.0)
		if absf(enemy_center.x - strike_center.x) <= reach * 0.68 and absf(enemy_center.y - strike_center.y) <= 34.0:
			_attack_hit_ids[eid] = true
			if enemy.take_damage(dmg, kb, self, is_heavy, is_ult):
				hit_any = true
				_on_melee_hit_landed(enemy, is_heavy)
	return hit_any

func _on_melee_hit_landed(_enemy: PixelFighter, _is_heavy: bool) -> void:
	pass

func _modify_incoming_damage(amount: int, _attacker: PixelFighter, _is_ultimate: bool, _is_projectile: bool) -> int:
	return amount

func register_combo_hit(dmg: int) -> void:
	current_combo_hits += 1
	current_combo_damage += dmg
	_combo_expire_timer = 1.45
	GameManager.record_stat(player_index, "max_combo", current_combo_hits)
	GameManager.combo_updated.emit(player_index, current_combo_hits, current_combo_damage)

func take_damage(amount: int, kb: Vector2, attacker: PixelFighter, is_heavy: bool = false, is_ultimate: bool = false, is_projectile: bool = false) -> bool:
	if battle_locked or is_ko or invincible_timer > 0.0:
		return false
	var eff_amount: int = maxi(1, int(round(float(amount) * 0.65))) if aegis_buff_timer > 0.0 else amount
	eff_amount = _modify_incoming_damage(eff_amount, attacker, is_ultimate, is_projectile)
	if eff_amount <= 0:
		return false

	var vfx := PixelVFX.get_current(get_tree())
	var hit_pos := global_position + Vector2(0.0, -24.0)

	# 完美格挡 / 普通格挡
	if state == State.GUARD and not is_ultimate and attacker != null:
		if parry_timer > 0.0:
			ep = minf(100.0, ep + 18.0)
			ep_changed.emit(self, ep)
			GameManager.record_stat(player_index, "parries", 1)
			perfect_guard.emit()
			AudioManager.play_sfx("parry", -2.0, 1.15)
			GameManager.trigger_hitstop(0.07)
			if vfx:
				vfx.spawn_hit_sparks(hit_pos, Color("#facc15"), 14, true)
				vfx.spawn_floating_label(hit_pos + Vector2(0.0, -16.0), "PARRY!", Color("#facc15"))
			return false
		var chip: int = maxi(1, int(round(float(eff_amount) * 0.22)))
		hp = maxi(1, hp - chip)
		shield_hp = maxf(0.0, shield_hp - float(eff_amount) * 1.8)
		hp_changed.emit(self, hp, max_hp)
		shield_changed.emit(self, shield_hp)
		velocity.x = signf(kb.x) * 85.0
		AudioManager.play_sfx("block", -3.0, 1.0)
		GameManager.trigger_hitstop(0.03)
		if vfx:
			vfx.spawn_hit_sparks(hit_pos, Color("#38bdf8"), 6, false)
		if shield_hp <= 0.0:
			_trigger_shield_break()
		return false

	# 连击伤害递减 & 防无限连击退递增
	var scaled_dmg: int = eff_amount
	var kb_mult: float = 1.0
	if attacker != null and not is_ultimate and attacker.current_combo_hits >= 1:
		kb_mult = 1.0 + float(attacker.current_combo_hits - 1) * 0.16
		if attacker.current_combo_hits >= 2:
			var mult: float = maxf(0.55, 1.0 - float(attacker.current_combo_hits - 1) * 0.07)
			scaled_dmg = maxi(2, int(round(float(eff_amount) * mult)))

	hp = maxi(0, hp - scaled_dmg)
	hp_changed.emit(self, hp, max_hp)
	ep = minf(100.0, ep + float(scaled_dmg) * 0.85)
	ep_changed.emit(self, ep)
	if attacker != null:
		if not is_ultimate:
			attacker.ep = minf(100.0, attacker.ep + float(scaled_dmg) * 1.05)
			attacker.ep_changed.emit(attacker, attacker.ep)
		attacker.register_combo_hit(scaled_dmg)
		GameManager.record_stat(attacker.player_index, "damage", scaled_dmg)

	charging_slot = ""
	sprite_player.trigger_flash(0.09)
	velocity = Vector2(kb.x * kb_mult, kb.y)
	AudioManager.play_sfx("hit_heavy" if (is_heavy or is_ultimate) else "hit_light", -2.5, 1.0)
	GameManager.trigger_hitstop(0.075 if is_ultimate else (0.06 if is_heavy else 0.035))
	GameManager.trigger_shake(6.0 if is_ultimate else (4.5 if is_heavy else 2.2), 0.12, kb.normalized())
	if vfx:
		vfx.spawn_hit_sparks(hit_pos, Color("#facc15") if (is_heavy or is_ultimate) else accent_color, 14 if is_heavy else 8, is_heavy or is_ultimate)
		vfx.spawn_floating_label(hit_pos + Vector2(0.0, -14.0), "-%d" % scaled_dmg, Color("#fde047") if is_heavy else Color.WHITE)

	if hp <= 0:
		is_ko = true
		AudioManager.play_sfx("ko", -2.0, 1.0)
		_enter_state(State.KNOCKDOWN)
		ko_triggered.emit(self, attacker, is_ultimate)
	else:
		hurt_timer = 0.28 if is_ultimate else (0.24 if is_heavy else 0.17)
		_enter_state(State.HURT)
	return true

func _on_action_finished(action_id: String) -> void:
	if state == State.ATTACK and action_id == sprite_player.current_action_id:
		_enter_state(State.IDLE if is_on_floor() else State.AIR)

## 子类可覆写的技能 1/2 释放与必杀大招入口
func on_charge_skill_release(slot: String, level: int, dir: String) -> void:
	if slot == "skill1":
		skill1_cd = 0.0 if practice_skip_cooldowns else 2.2
		var dir_vec := Vector2(float(facing), -0.55 if dir == "up" else (0.45 if dir == "down" else 0.0)).normalized()
		spawn_pixel_projectile(global_position + Vector2(float(facing) * 18.0, -24.0), dir_vec * (200.0 + float(level) * 35.0), 8 + level * 3, accent_color, 5.0 + float(level) * 2.0)
		AudioManager.play_sfx("skill_wave", -3.0, 1.0 + float(level) * 0.08)
	else:
		skill2_cd = 0.0 if practice_skip_cooldowns else 3.2
		ep = minf(100.0, ep + 12.0 * float(level))
		ep_changed.emit(self, ep)
		AudioManager.play_sfx("aura_buff", -3.5, 1.08)
		var vfx := PixelVFX.get_current(get_tree())
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), Color("#facc15"), 14, true)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "共鸣爆发!", accent_color)
		perform_melee_box(52.0, 9 + level * 2, Vector2(float(facing) * 180.0, -135.0), true)

func on_ultimate_cast() -> void:
	invincible_timer = maxf(invincible_timer, 0.45)
	AudioManager.play_sfx("ult_cast", -1.5, 1.0)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), Color("#facc15"), 24, true)
		vfx.spawn_floating_label(global_position + Vector2(0.0, -42.0), "%s 必杀!" % fighter_name, Color("#facc15"))
	spawn_pixel_projectile(global_position + Vector2(float(facing) * 24.0, -26.0), Vector2(float(facing) * 290.0, 0.0), 30, Color("#facc15"), 14.0, true)

func spawn_pixel_projectile(spawn_pos: Vector2, vel: Vector2, dmg: int, col: Color, rad: float = 6.0, is_ult: bool = false) -> PixelProjectile:
	var proj := PixelProjectile.new()
	proj.owner_fighter = self
	proj.global_position = spawn_pos
	proj.velocity = vel
	proj.damage = dmg
	proj.color = col
	proj.radius = rad
	proj.is_ultimate = is_ult
	get_parent().add_child(proj)
	return proj

func _read_player_input() -> Dictionary:
	var p: String = "p%d_" % player_index
	return {
		"horiz": Input.get_axis(p + "left", p + "right"),
		"up_held": Input.is_action_pressed(p + "up"),
		"down_held": Input.is_action_pressed(p + "down"),
		"jump_just": Input.is_action_just_pressed(p + "up"),
		"light_just": Input.is_action_just_pressed(p + "light"),
		"heavy_just": Input.is_action_just_pressed(p + "heavy"),
		"dash_just": Input.is_action_just_pressed(p + "dash"),
		"skill1_just": Input.is_action_just_pressed(p + "skill1"),
		"skill1_held": Input.is_action_pressed(p + "skill1"),
		"skill2_just": Input.is_action_just_pressed(p + "skill2"),
		"skill2_held": Input.is_action_pressed(p + "skill2"),
		"ult_just": Input.is_action_just_pressed(p + "ult")
	}

func _draw() -> void:
	draw_rect(Rect2(-10.0, -2.0, 20.0, 3.0), Color(0.0, 0.0, 0.0, 0.32), true)
	if state == State.GUARD:
		var col: Color = Color("#facc15") if parry_timer > 0.0 else Color("#38bdf8")
		draw_rect(Rect2(float(facing) * 14.0 - 2.0, -38.0, 4.0, 32.0), col, true)
	elif state == State.CHARGE:
		var c_col: Color = Color("#facc15") if charge_level == 3 else (Color("#38bdf8") if charge_level == 2 else accent_color)
		draw_arc(Vector2(0.0, -24.0), 16.0 + float(charge_level) * 4.0, 0.0, TAU, 14, c_col, 1.5, false)
	elif state == State.SHIELD_BREAK:
		draw_arc(Vector2(0.0, -48.0), 8.0, 0.0, TAU, 10, Color("#facc15"), 1.5, false)
