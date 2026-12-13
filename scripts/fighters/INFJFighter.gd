extends PixelFighter
class_name INFJFighter

## INFJ（提倡者 · 绿老头）：表里双姿态切换、消失帧瞬移闪身、棱镜折射反弹与万花筒大招

enum Stance { SURFACE, SHADOW }

const SURFACE_COLOR := Color("#10b981")
const SHADOW_COLOR := Color("#8b5cf6")

var stance: Stance = Stance.SURFACE
var dual_persona_timer: float = 0.0

func get_effective_move_speed() -> float:
	var m: float = 1.06 if stance == Stance.SURFACE else 1.0
	if dual_persona_timer > 0.0:
		m += 0.10
	return super.get_effective_move_speed() * m

func get_attack_speed_mult() -> float:
	var m: float = 1.12 if stance == Stance.SHADOW else 1.0
	if dual_persona_timer > 0.0:
		m += 0.12
	return super.get_attack_speed_mult() * m

func get_active_buff_status() -> String:
	var parts: Array[String] = ["【表·共鸣】" if stance == Stance.SURFACE else "【里·洞察】"]
	if dual_persona_timer > 0.0:
		parts.append("表里双生 %.1fs" % dual_persona_timer)
	var base_s: String = super.get_active_buff_status()
	if base_s != "":
		parts.append(base_s)
	return " · ".join(parts)

func reset_for_new_round(spawn_pos: Vector2, keep_ep_ratio: float = 0.3) -> void:
	stance = Stance.SURFACE
	accent_color = SURFACE_COLOR
	dual_persona_timer = 0.0
	super.reset_for_new_round(spawn_pos, keep_ep_ratio)

func _physics_process(delta: float) -> void:
	if dual_persona_timer > 0.0:
		dual_persona_timer = maxf(0.0, dual_persona_timer - delta)
	super._physics_process(delta)

func _start_dash() -> void:
	# 专属「消失帧瞬移闪身」（支持按住上键斜上瞬移上浮台！）
	dash_timer = 0.16
	dash_cd = 0.42
	invincible_timer = maxf(invincible_timer, 0.18)
	var vfx := PixelVFX.get_current(get_tree())
	var inp: Dictionary = ai_input if is_ai_controlled else _read_player_input()
	var up_blink: bool = bool(inp.get("up_held", false))
	if vfx:
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), accent_color, 8, false)
		vfx.spawn_ghost(global_position, sprite_player.get_current_frame_snapshot(), accent_color, 0.20)
	global_position.x = clampf(global_position.x + float(facing) * (62.0 if up_blink else 84.0), 28.0, 612.0)
	if up_blink:
		global_position.y = maxf(68.0, global_position.y - 54.0)
	velocity = Vector2(float(facing) * 90.0, -35.0 if up_blink else 0.0)
	AudioManager.play_sfx("dash", -3.5, 1.28)
	if vfx:
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), Color("#facc15"), 10, false)
	_enter_state(State.DASH)

func _on_action_event(action_id: String, event_type: String, frame_index: int) -> void:
	if state == State.ATTACK and _current_attack_kind == "heavy" and (event_type == "strikes" or event_type == "releases"):
		if stance == Stance.SURFACE:
			# 表态重击：棱镜折射反弹一切敌方飞行道具！
			if _reflect_nearby_projectiles(global_position + Vector2(float(facing) * 24.0, -24.0), 58.0):
				ep = minf(100.0, ep + 14.0)
				ep_changed.emit(self, ep)
				AudioManager.play_sfx("parry", -2.0, 1.15)
				var vfx := PixelVFX.get_current(get_tree())
				if vfx:
					vfx.spawn_floating_label(global_position + Vector2(0.0, -40.0), "棱镜折射! +14EP", Color("#facc15"))
		else:
			# 里态重击：维度坍缩拉扯球
			var p := spawn_pixel_projectile(global_position + Vector2(float(facing) * 20.0, -24.0), Vector2(float(facing) * 165.0, 0.0), 13, SHADOW_COLOR, 8.0)
			p.knockback = Vector2(-float(facing) * 145.0, -155.0)
	super._on_action_event(action_id, event_type, frame_index)

func _reflect_nearby_projectiles(center: Vector2, rad: float) -> bool:
	var reflected: bool = false
	for proj in get_tree().get_nodes_in_group("projectiles"):
		if proj is PixelProjectile and (proj as PixelProjectile).owner_fighter != self:
			if (proj as Node2D).global_position.distance_to(center) <= rad:
				(proj as PixelProjectile).reflect(self)
				reflected = true
	return reflected

func on_charge_skill_release(slot: String, level: int, dir: String) -> void:
	var vfx := PixelVFX.get_current(get_tree())
	if slot == "skill1":
		skill1_cd = 0.0 if practice_skip_cooldowns else 2.2
		var col: Color = SURFACE_COLOR if stance == Stance.SURFACE else SHADOW_COLOR
		var dy: float = -0.45 if dir == "up" else (0.45 if dir == "down" else 0.0)
		var vdir := Vector2(float(facing), dy).normalized()
		var p := spawn_pixel_projectile(global_position + Vector2(float(facing) * 18.0, -24.0), vdir * (210.0 + float(level) * 32.0), 9 + level * 3, col, 6.0 + float(level))
		if stance == Stance.SHADOW:
			p.knockback = Vector2(-float(facing) * 130.0, -135.0)
		AudioManager.play_sfx("skill_wave", -3.0, 1.12)
	else:
		# 技能 2：表/里双姿态切换 + 灵能震荡
		skill2_cd = 0.0 if practice_skip_cooldowns else 2.0
		stance = Stance.SHADOW if stance == Stance.SURFACE else Stance.SURFACE
		accent_color = SURFACE_COLOR if stance == Stance.SURFACE else SHADOW_COLOR
		AudioManager.play_sfx("aura_buff", -3.0, 1.25 if stance == Stance.SHADOW else 0.95)
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), accent_color, 16, true)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -40.0), "表·共鸣态" if stance == Stance.SURFACE else "里·洞察态", accent_color)
		perform_melee_box(50.0, 8 + level * 2, Vector2(float(facing) * 165.0, -120.0), false)

func on_ultimate_cast() -> void:
	invincible_timer = maxf(invincible_timer, 0.60)
	dual_persona_timer = 6.5
	AudioManager.play_sfx("ult_cast", -1.5, 1.05)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -26.0), SURFACE_COLOR, 18, true)
		vfx.spawn_hit_sparks(global_position + Vector2(0.0, -26.0), SHADOW_COLOR, 18, true)
		vfx.spawn_floating_label(global_position + Vector2(0.0, -44.0), "万花筒·表里双生!!", Color("#facc15"))
	for node in get_tree().get_nodes_in_group("fighters"):
		if node is PixelFighter and node != self and not (node as PixelFighter).is_ko:
			var enemy := node as PixelFighter
			if enemy.global_position.distance_to(global_position) <= 220.0:
				enemy.take_damage(32, Vector2(float(facing) * 260.0, -195.0), self, true, true)
				if vfx:
					vfx.spawn_hit_sparks(enemy.global_position + Vector2(0.0, -24.0), SHADOW_COLOR, 20, true)
