extends PixelFighter
class_name ISFPFighter

## ISFP（探险家 · 随性画师）：泼墨颜料弹（减速）、灵感涂鸦反制与彩墨狂想大招

const PAINT_COLORS: Array[Color] = [Color("#f59e0b"), Color("#ec4899"), Color("#38bdf8"), Color("#a855f7")]

var counter_window: float = 0.0
var _color_idx: int = 0

func _next_paint_color() -> Color:
	var c: Color = PAINT_COLORS[_color_idx % PAINT_COLORS.size()]
	_color_idx += 1
	return c

func get_active_buff_status() -> String:
	var parts: Array[String] = []
	if counter_window > 0.0:
		parts.append("灵感反制中!")
	var base_s: String = super.get_active_buff_status()
	if base_s != "":
		parts.append(base_s)
	return " · ".join(parts)

func reset_for_new_round(spawn_pos: Vector2, keep_ep_ratio: float = 0.3) -> void:
	counter_window = 0.0
	super.reset_for_new_round(spawn_pos, keep_ep_ratio)

func _physics_process(delta: float) -> void:
	if counter_window > 0.0:
		counter_window = maxf(0.0, counter_window - delta)
	super._physics_process(delta)

func _modify_incoming_damage(amount: int, attacker: PixelFighter, is_ultimate: bool, _is_projectile: bool) -> int:
	if counter_window > 0.0 and not is_ultimate and amount > 0 and is_instance_valid(attacker) and attacker != self:
		counter_window = 0.0
		invincible_timer = maxf(invincible_timer, 0.25)
		ep = minf(100.0, ep + 18.0)
		ep_changed.emit(self, ep)
		AudioManager.play_sfx("parry", -1.5, 1.2)
		var vfx := PixelVFX.get_current(get_tree())
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), _next_paint_color(), 20, true)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -40.0), "灵感反制!", Color("#f59e0b"))
		var push_x: float = signf(attacker.global_position.x - global_position.x)
		if push_x == 0.0:
			push_x = float(facing)
		attacker.paint_slow_timer = 2.6
		attacker.paint_slow_mult = 0.68
		attacker.take_damage(14, Vector2(push_x * 230.0, -165.0), self, true)
		return 0
	return amount

func on_charge_skill_release(slot: String, level: int, dir: String) -> void:
	var vfx := PixelVFX.get_current(get_tree())
	if slot == "skill1":
		skill1_cd = 0.0 if practice_skip_cooldowns else 2.2
		AudioManager.play_sfx("skill_wave", -3.0, 1.18)
		var dy: float = -0.45 if dir == "up" else (0.35 if dir == "down" else -0.08)
		for i in range(level):
			var col: Color = _next_paint_color()
			var vdir := Vector2(float(facing), dy + (float(i) - float(level - 1) * 0.5) * 0.16).normalized()
			var p := spawn_pixel_projectile(global_position + Vector2(float(facing) * 16.0, -24.0), vdir * (195.0 + float(level) * 28.0), 7 + level * 2, col, 6.0)
			p.on_hit_callback = func(enemy: PixelFighter) -> void:
				enemy.paint_slow_timer = 2.6
				enemy.paint_slow_mult = 0.68
				if vfx:
					vfx.spawn_floating_label(enemy.global_position + Vector2(0.0, -38.0), "颜料减速!", col)
	else:
		# 技能 2：灵感涂鸦反制姿态
		skill2_cd = 0.0 if practice_skip_cooldowns else 3.2
		counter_window = 0.38 + float(level) * 0.08
		AudioManager.play_sfx("charge_2", -3.0, 1.22)
		if vfx:
			vfx.spawn_hit_sparks(global_position + Vector2(0.0, -24.0), _next_paint_color(), 12, false)
			vfx.spawn_floating_label(global_position + Vector2(0.0, -38.0), "涂鸦反制!", Color("#f59e0b"))

func on_ultimate_cast() -> void:
	invincible_timer = maxf(invincible_timer, 0.55)
	AudioManager.play_sfx("ult_cast", -1.5, 1.10)
	var vfx := PixelVFX.get_current(get_tree())
	if vfx:
		vfx.spawn_floating_label(global_position + Vector2(0.0, -44.0), "彩墨狂想曲!!", Color("#ec4899"))
	for i in range(4):
		var col: Color = PAINT_COLORS[i]
		var ang: float = -0.35 + float(i) * 0.22
		var vdir := Vector2(float(facing) * cos(ang), sin(ang)).normalized()
		var p := spawn_pixel_projectile(global_position + Vector2(float(facing) * 18.0, -26.0), vdir * 270.0, 11, col, 10.0, true)
		p.pierce = true

func _draw() -> void:
	super._draw()
	if counter_window > 0.0 and not is_ko:
		draw_arc(Vector2(0.0, -24.0), 22.0, 0.0, TAU, 14, Color("#f59e0b"), 2.0, false)
