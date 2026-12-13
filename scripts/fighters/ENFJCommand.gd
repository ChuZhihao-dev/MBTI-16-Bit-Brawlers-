extends Node2D

## 号令落地后独立计时。所有落点都是世界坐标，定身只移除本次落剑施加的来源。
signal reflected

const FX := preload("res://scripts/fighters/ENFJCommandFX.gd")
const HALF_WIDTH := 16.0
const HEIGHT := 100.0
const PULSE_INTERVAL := 0.40
const FALL := 0.22
var owner_fighter: PixelFighter
var kind: String
var level: int
var direction: int
var age := 0.0
var lifetime := 0.0
var hover := 0.0
var landed := false
var pulses := 0
var flash := 0.0
var _contacts: Array[PixelFighter] = []

static func landing(caster: PixelFighter, move: String, seconds: float) -> Vector2:
	var meta := GameManager.get_stage_meta(GameManager.selected_stage)
	var ground: Dictionary = meta.ground
	var feet := caster.global_position
	var x := feet.x + caster.facing * (32.0 if move == "ward" else 74.0)
	var y := feet.y
	if move == "decree":
		# 点按瞄准对手当前站位。长按可在前方预置，贴身时立即锁定近敌。
		var nearest := INF
		for other in caster.get_tree().get_nodes_in_group("fighters"):
			if not (other is PixelFighter) or other == caster or other.is_ko:
				continue
			var gap: Vector2 = other.global_position - feet
			if seconds >= 0.18 and (gap.x * caster.facing < -6 or absf(gap.x) > 42 or absf(gap.y) > 40):
				continue
			if gap.length_squared() < nearest:
				nearest = gap.length_squared()
				x = other.global_position.x
				y = other.global_position.y
	if move != "ward":
		var limit: float = ground.size.x * 0.5 - HALF_WIDTH
		x = clampf(x, ground.pos.x - limit, ground.pos.x + limit)
		var floor_y: float = ground.pos.y - ground.size.y * 0.5
		for platform in meta.platforms:
			var top: float = platform.pos.y - platform.size.y * 0.5
			if absf(x - platform.pos.x) <= platform.size.x * 0.5 and top >= y - 3.0:
				floor_y = minf(floor_y, top)
		y = floor_y
	return Vector2(x, y).round()

func cast(caster: PixelFighter, move: String, point: Vector2) -> void:
	owner_fighter = caster
	kind = move
	level = caster.charge_level
	direction = caster.facing
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_physics_priority = -10 if kind == "ward" else 0
	caster.get_parent().add_child(self)
	caster.get_parent().move_child(self, 0)
	global_position = point
	add_to_group("enfj_effects")
	match kind:
		"decree":
			hover = [0.65, 1.25, 2.0][level - 1] if caster.charge_elapsed >= 0.18 else 0.0
			lifetime = hover + FALL + _root_time() + 0.24
			AudioManager.play_sfx("charge_3", -6.0, 0.79)
		"ward":
			lifetime = 0.63 + 0.19 * level
			AudioManager.play_sfx("block", -5.0, 0.77)
			_ward(0.0)
		"pillar":
			lifetime = (1 + level) * PULSE_INTERVAL + 0.36
			_pulse()

func _root_time() -> float:
	return 0.44 + 0.12 * level

func _inside(enemy: PixelFighter, height: float, width: float) -> bool:
	var offset := enemy.global_position - global_position
	return absf(offset.x) <= width + 9 and offset.y >= -height and offset.y <= 38

func _opponents() -> Array[PixelFighter]:
	var targets: Array[PixelFighter] = []
	for node in get_tree().get_nodes_in_group("fighters"):
		if node is PixelFighter and node != owner_fighter and not node.is_ko and not node.battle_locked:
			targets.append(node)
	return targets

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or not is_instance_valid(owner_fighter) or owner_fighter.is_ko or owner_fighter.battle_locked:
		dispel()
		return
	age += delta
	flash = maxf(0, flash - delta)
	if age >= lifetime:
		dispel()
		return
	match kind:
		"decree": _drop()
		"ward":
			if age < lifetime - 0.14:
				_ward(delta)
		"pillar":
			if pulses < 2 + level and age >= pulses * PULSE_INTERVAL:
				_pulse()
	queue_redraw()

func _drop() -> void:
	if age < hover:
		for enemy in _opponents():
			if _inside(enemy, HEIGHT, HALF_WIDTH):
				hover = age
				lifetime = hover + FALL + _root_time() + 0.24
				break
	if age >= hover + FALL and not landed:
		landed = true
		AudioManager.play_sfx("glass_shatter", -7.0, 0.86)
		for enemy in _opponents():
			if _inside(enemy, 55.0, HALF_WIDTH) and enemy.take_damage(11, Vector2(direction * 26, 0), owner_fighter, true) and not enemy.is_ko:
				enemy.movement_root_sources[get_instance_id()] = true
				_contacts.append(enemy)
	if age >= hover + FALL + _root_time():
		_unbind()

func _pulse() -> void:
	pulses += 1
	var last := pulses == 2 + level
	flash = 0.18
	AudioManager.play_sfx("skill_wave" if last else "charge_1", -7.0, 0.72 + 0.1 * pulses)
	for enemy in _opponents():
		if _inside(enemy, HEIGHT, HALF_WIDTH):
			var push := Vector2(direction * 114, -175) if last else Vector2.ZERO
			enemy.take_damage(5 if last else 3, push, owner_fighter, last)

func _ward(delta: float) -> void:
	# 在飞行物移动之前检查它下一帧经过的线段，避免高速穿过盾面。
	for shot in get_tree().get_nodes_in_group("projectiles"):
		if not (shot is PixelProjectile) or shot.is_queued_for_deletion() or shot.owner_fighter == owner_fighter:
			continue
		var p: Vector2 = shot.global_position - global_position
		if shot.velocity.x * direction >= 0 or p.x * direction < -shot.radius:
			continue
		var next: Vector2 = p + shot.velocity * delta
		if next.x * direction > shot.radius + 3:
			continue
		var y: float = clampf(-p.x / shot.velocity.x, 0.0, delta) * shot.velocity.y + p.y
		if y < -58 - shot.radius or y > shot.radius:
			continue
		shot.reflect(owner_fighter)
		reflected.emit()
		flash = 0.18
		AudioManager.play_sfx("parry", -4.0)
	for enemy in _opponents():
		if enemy in _contacts or not _inside(enemy, 53, 13) or enemy.invincible_timer > 0:
			continue
		_contacts.append(enemy)
		enemy.velocity = Vector2(direction * 180.0, -80.0)
		flash = 0.14

func _unbind() -> void:
	for enemy in _contacts:
		if kind == "decree" and is_instance_valid(enemy):
			enemy.movement_root_sources.erase(get_instance_id())
	_contacts.clear()

func dispel() -> void:
	_unbind()
	queue_free()

func _exit_tree() -> void:
	_unbind()

func _draw() -> void:
	if kind == "decree":
		FX.decree(self, age, hover, FALL, lifetime, level)
	elif kind == "ward":
		FX.ward(self, direction, age, lifetime, flash)
	else:
		FX.pillar(self, age, lifetime, flash, pulses == 2 + level)
