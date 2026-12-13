extends Node2D

# Each 128 px cell has a two-pixel transparent gutter.
const ART := preload("res://assets/fighters/enfj/skill_fx.png")
const Formation := preload("res://scripts/fighters/ENFJDawnTrail.gd")
enum Tile { WING, FALCON, BLADE, CRYSTALS, ARC, FEATHER, KNIGHT, LION, CROWN, BURST, FLIGHT, GLOW = 14 }
const JADE := Color("#02eeac")
const MINT := Color("#acffe1")
const GOLD := Color("#ffbd38")
const IVORY := Color("#fffbd4")
const EMBER := Color("#ff6818")
const CENTER := Vector2(0, -24)
# 原版收剑蓄力四帧的剑尖坐标，光点跟随原图中的翡翠剑芒。
const BLADE_TIPS := [Vector2(-29, -30), Vector2(-24, -34), Vector2(-23, -35), Vector2(-24, -34)]
const LOW_TIPS := [Vector2(22, -7), Vector2(28, -1), Vector2(30, -2)]
const LIFETIME := {
	"wave": 0.41, "rise": 0.41, "quake": 0.38,
	"resonate": 0.76, "rush": 0.41, "impact": 0.24, "roar": 0.26,
	"slam_land": 0.4
}

var action: String
var direction: int
var level: int
var elapsed := 0.0
var source_fighter: PixelFighter
var origin: Vector2
var reach: float
var healed: bool
var tint: Color

func play(caster: PixelFighter, move: String, distance := 0.0, restored := false) -> void:
	action = move
	direction = caster.facing
	level = caster.charge_level
	source_fighter = caster
	origin = caster.global_position
	if move == "ultimate":
		# 命中帧暂停时也要刷新到挥剑姿势，演出时间仍完全由人物驱动。
		process_mode = Node.PROCESS_MODE_ALWAYS
	reach = distance
	healed = restored
	# Draw above the stage but behind both fighters, whichever player casts.
	var stage := caster.get_parent()
	stage.add_child(self)
	stage.move_child(self, 0)
	global_position = caster.global_position
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group("enfj_effects")

func impact(caster: PixelFighter, point: Vector2, color: Color, lion := false) -> void:
	play(caster, "roar" if lion else "impact")
	global_position = point
	tint = color

func _process(delta: float) -> void:
	elapsed += delta
	if not is_instance_valid(source_fighter):
		queue_free()
		return
	# 近身突进可跳过中间帧，因此剑阵直接读取人物动画的时间轴。
	if action == "ultimate":
		if source_fighter.sprite_player.current_action_id != action or source_fighter.is_ko:
			queue_free()
			return
		global_position = source_fighter.global_position
		queue_redraw()
		return
	if elapsed >= LIFETIME[action]:
		queue_free()
		return
	# Only the opening thrust follows the fighter. The dust and ground effects
	# stay where they were cast, even after moving or changing direction.
	if action == "rush" and elapsed < 0.16:
		global_position = source_fighter.global_position
	queue_redraw()

func _draw() -> void:
	if action == "ultimate":
		if is_instance_valid(source_fighter):
			Formation.draw_formation(self, direction, source_fighter.sprite_player.elapsed_ms, origin)
		return
	var t: float = elapsed / LIFETIME[action]
	match action:
		"wave", "rise": _flight(t)
		"quake": _rising_feathers(t)
		"resonate": _guardians(t)
		"rush": _lion(t)
		"impact": _shatter(t)
		"roar": _roar(t)
		"slam_land": Formation.draw_crater(self, t, reach)

static func _sprite(canvas: CanvasItem, cell: int, pos: Vector2, size: Vector2, color := Color.WHITE, angle := 0.0, mirror := false, pivot := Vector2(0.5, 0.5)) -> void:
	if color.a <= 0.005 or size.x < 1 or size.y < 1:
		return
	var source := Rect2(2 + (cell % 5) * 128, 2 + floori(cell / 5.0) * 128, 124, 124)
	canvas.draw_set_transform(pos.round(), angle, Vector2(-1 if mirror else 1, 1))
	canvas.draw_texture_rect_region(ART, Rect2(-size * pivot, size), source, color)
	canvas.draw_set_transform(Vector2.ZERO)

static func _spark(canvas: CanvasItem, pos: Vector2, size: float, color: Color) -> void:
	if size < 1:
		return
	_sprite(canvas, Tile.GLOW, pos, Vector2.ONE * size * 4, Color(color, color.a * 0.55))
	var p := pos.round()
	canvas.draw_line(p - Vector2(size, 0), p + Vector2(size, 0), color, 1)
	canvas.draw_line(p - Vector2(0, size * 1.4), p + Vector2(0, size * 1.4), color, 1)
	canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(IVORY, color.a))

static func _wings(canvas: CanvasItem, span: float, sweep: float, opacity: float) -> void:
	for side: int in [-1, 1]:
		var joint := Vector2(side * 7, -22)
		var angle: float = side * sweep
		_sprite(canvas, Tile.WING, joint, Vector2(span, span * 0.9), Color(Color.WHITE, opacity), angle, side == 1, Vector2(0.89, 0.88))

static func charge(canvas: PixelFighter, stage: int, time: float, rally: bool, aim: String, facing: int) -> void:
	var color := GOLD if rally else MINT
	var power := smoothstep(0, 0.85, time)
	var pulse := sin(time * 16)
	var fade := smoothstep(0, 0.15, time)
	var tier_time := time - (0.85 if stage == 3 else 0.36)
	var flash := 1 - smoothstep(0.0, 0.14, tier_time) if stage > 1 else 0.0
	_sprite(canvas, Tile.GLOW, CENTER, Vector2(136, 122), Color(color, 0.15 + power * 0.2))
	if rally:
		var crown := Vector2(0, -77 - 3 * pulse)
		_sprite(canvas, Tile.CROWN, crown, Vector2(58, 28) * (0.58 + power * 0.55), Color(Color.WHITE, fade))
		_spark(canvas, crown, flash * 10, IVORY)
		if aim == "forward":
			# A crouching lion pulls back along the banner before it leaps.
			var head := Vector2(-facing * (21 + 14 * power), -30 + pulse * 2)
			var size := (40 + 35 * power) * fade
			_sprite(canvas, Tile.GLOW, head, Vector2(105, 92), Color(EMBER, 0.48 * power))
			_sprite(canvas, Tile.LION, head, Vector2(size, size * 0.81), Color(1, 0.91, 0.6, fade * 0.8), 0, facing < 0)
			_spark(canvas, head + Vector2(facing * size * 0.19, -size * 0.116), (4 + pulse) * fade, IVORY)
		else:
			for side: int in [-1, 1]:
				var pos := Vector2(side * (39 + power * 9), -16 - 12 * power)
				_sprite(canvas, Tile.KNIGHT, pos, Vector2(43, 55), Color(1, 0.8, 0.37, fade * (0.16 + power * 0.52)), 0, side < 0)
	elif aim == "down":
		_low_guard(canvas, facing, time, power, fade, flash)
	else:
		_wings(canvas, (28 + stage * 9 + 12 * power) * fade, 0.38 - power * 0.42 + pulse * 0.06, fade * 0.95)
		var index := canvas.sprite_player.frame_index
		if index < BLADE_TIPS.size():
			var edge: Vector2 = BLADE_TIPS[index] * Vector2(facing, 1)
			_sprite(canvas, Tile.GLOW, edge, Vector2(36, 36), Color(JADE, fade * 0.55))
			_spark(canvas, edge, (2 + 2 * power + pulse + flash * 6) * fade, MINT)
		if aim == "up":
			var bird := Vector2(facing * (35 + power * 10), -69 - power * 15 + 3 * pulse)
			_sprite(canvas, Tile.FALCON, bird, Vector2(52, 37) * fade, Color(1, 1, 1, 0.85), -0.5 * facing, facing < 0)
	charge_meter(canvas, stage, time, -102 if rally else -76, color)
	if not rally and aim == "down":
		return
	for i in 17:
		var progress := fmod(time * (1.3 + power) + i / 17.0, 1.0)
		var axis := Vector2.from_angle(i * 2.4 + time * 0.85)
		var p := CENTER + axis * Vector2(72, 48) * (1.0 - progress * 0.83)
		if p.y <= 0:
			canvas.draw_line(p, p + axis * (3 + 6 * power), Color(color, sin(progress * PI)), 1.5)

static func charge_meter(canvas: CanvasItem, stage: int, time: float, height: int, color: Color) -> void:
	var pulse := sin(time * 16)
	var tier_time := time - (0.85 if stage == 3 else 0.36)
	var flash := 1 - smoothstep(0.0, 0.14, tier_time) if stage > 1 else 0.0
	for i in 3:
		var pos := Vector2((i - 1) * 14, height)
		var active := i < stage
		canvas.draw_circle(pos, 4, Color("#043b34"))
		canvas.draw_arc(pos, 4, 0, TAU, 5, color, 1)
		if active:
			var pop := flash * 3.0 if i == stage - 1 else 0.0
			_spark(canvas, pos, 4.5 + pulse + pop, IVORY if stage == 3 else color)
		elif i == stage:
			var progress := clampf(time / 0.36 if stage == 1 else (time - 0.36) / 0.49, 0.0, 1.0)
			canvas.draw_arc(pos, 5, -PI / 2, TAU * progress - PI / 2, 18, IVORY, 1.5)

static func cut(canvas: CanvasItem, center: Vector2, radius: float, phase: float, facing: int, rising: bool, gold: bool) -> void:
	var angle := facing * (-1 if rising else 1) * lerpf(-0.89, 0.86, sqrt(phase))
	var opacity := 0.88 * (1 - smoothstep(0.15, 1.0, phase))
	var size := Vector2.ONE * (radius * 2.15)
	if gold:
		Formation.art(canvas, Formation.Tile.ARC, center, size, opacity, angle, facing < 0)
	else:
		_sprite(canvas, Tile.ARC, center, size, Color(1, 1, 1, opacity), angle, facing < 0)

# The beak and the edges of the two feather blades share the projectile's
# physical center. Pitch the mirrored sprite in the opposite direction on the left.
static func draw_wave(projectile: PixelProjectile, age: float, bird: bool) -> void:
	var axis := projectile.velocity.normalized()
	var angle := axis.angle()
	var col := projectile.color
	var travel := projectile.velocity.length() * age
	var wake := minf(travel, 62)
	var opening := smoothstep(0, 43, travel)
	var side := Vector2(-axis.y, axis.x)
	for i in 10:
		var t := fmod(age * 3.8 + i * 0.27, 1.0)
		var point := -axis * (wake * t + 6) + side * sin(i * 13.7) * (6 + 10 * t)
		projectile.draw_line(point, point - axis * (4 + i % 9), Color(col, (1 - t) * opening), 1.5)
	_sprite(projectile, Tile.GLOW, -axis * 10, Vector2(86, 48), Color(col, 0.6 * opening), angle)
	if bird:
		var frame := int(age * 14) % 4
		var size := (42.0 + projectile.radius * 2) * lerpf(0.38, 1, opening)
		var heading := atan2(axis.y, absf(axis.x)) * signf(axis.x)
		_sprite(projectile, Tile.FLIGHT + frame, Vector2.ZERO, Vector2.ONE * size, Color.WHITE, heading, axis.x < 0, Vector2(0.91, 0.52))
		_spark(projectile, axis * 5, 3 + sin(age * 28), IVORY)
	else:
		var span := (2.8 * projectile.radius + 6) * lerpf(0.56, 1, opening)
		_sprite(projectile, Tile.ARC, -axis * 6, Vector2(span, span), Color.WHITE, angle)
		_sprite(projectile, Tile.FEATHER, -axis * 22, Vector2(17, 18), Color(MINT, opening), angle + PI * 0.25)

func _flight(t: float) -> void:
	var fade := 1 - smoothstep(0.15, 0.92, t)
	_wings(self, (48 + level * 10) * (1 - t * 0.3), -0.28 + t * 1.6, fade)
	var turn := -0.48 if action == "rise" else 0.0
	var sweep := direction * (turn - 1.12 + 1.7 * smoothstep(0, 0.62, t))
	var arc_size := 72.0 + 13 * level
	var anchor := CENTER + Vector2(direction * 9, -13)
	_sprite(self, Tile.ARC, anchor, Vector2.ONE * arc_size, Color(1, 1, 1, fade), sweep, direction < 0)
	for i in 9:
		var axis := Vector2.from_angle(-PI + i * PI / 8)
		var point := CENTER + axis * ((38 + i % 3 * 15) * sqrt(t)) + Vector2(0, 30 * t * t)
		_sprite(self, Tile.FEATHER, point, Vector2(8, 11), Color(1, 1, 1, 1 - t), t * 4 + i)

# 压剑时单翼向身后收拢，浮光从地面汇到剑尖，向上卷出第一段弧线。
static func _low_guard(canvas: PixelFighter, facing: int, time: float, power: float, fade: float, flash: float) -> void:
	var tip: Vector2 = LOW_TIPS[mini(canvas.sprite_player.frame_index, 2)] * Vector2(facing, 1)
	_low_wing(canvas, facing, power, fade, 0.0)
	_sprite(canvas, Tile.GLOW, tip, Vector2(54, 29) * (1.0 + power), Color(JADE, fade * 0.8))
	Formation.glint(canvas, tip, fade * (4 + 2 * power + 5 * flash + sin(20 * time)), IVORY)
	for i in 12:
		var u := fposmod(time * 1.6 + i * 0.37, 1.0)
		var p := tip - Vector2(facing * (1 - u) * (48 + i * 3), sin(PI * u) * (3 + i % 4 * 3))
		canvas.draw_line(p, p + Vector2(facing * (3 + i % 5), 0), Color(GOLD if i % 3 == 0 else MINT, fade * sin(PI * u)), 1)
	for i in 3:
		var u := fposmod(time * 1.45 + i / 3.0, 1.0)
		var sweep := (0.54 + power * 0.96) * fade
		var radii := Vector2(31 + power * 12, 22 + power * 12)
		_ribbon(canvas, tip, facing, radii, u * sweep * 0.5, u * sweep, 2.5 + power, Color(GOLD if i == 0 else JADE, fade * sin(PI * u)))

static func _low_wing(canvas: CanvasItem, facing: int, power: float, fade: float, lift: float) -> void:
	var span := (42 + 32 * power) * fade
	var angle := facing * (-0.47 + 0.32 * power + 0.7 * lift)
	var back := Vector2(2 * facing, -14 - 9 * lift)
	_sprite(canvas, Tile.WING, back, Vector2(span, span * 0.78), Color(Color.WHITE, 0.85 * fade), angle, facing < 0, Vector2(0.89, 0.88))

# 同心弧带共用起点和转向，镜像只改横轴。两端削尖，弧顶沿角色的出剑方向移动。
static func _ribbon(canvas: CanvasItem, base: Vector2, facing: int, radii: Vector2, start: float, end: float, width: float, color: Color) -> void:
	if end - start < 0.04 or color.a < 0.02:
		return
	var path := PackedVector2Array()
	var center := base - Vector2(0, radii.y)
	const SEGMENTS := 28
	path.resize(SEGMENTS * 2)
	for i in range(SEGMENTS + 1):
		var u := float(i) / SEGMENTS
		var angle := lerpf(start, end, u)
		var normal := Vector2(facing * sin(angle), cos(angle))
		var p := center + normal * radii
		path[i] = p
		if i > 0 and i < SEGMENTS:
			path[SEGMENTS * 2 - i] = p - normal * (width * sin(PI * u))
	canvas.draw_colored_polygon(path, color)

# 主弧读取角色时间轴，命中停顿时刃口与人物一起定格。
static func upswing(canvas: PixelFighter, facing: int, level: int, ms: float) -> void:
	var start := 3.7 * smoothstep(113, 252, ms)
	var end := 3.86 * minf(ms / 153.0, 1.0)
	var fade := 1.0 - smoothstep(143, 224, ms)
	var base := Vector2(21 * facing, -2)
	var radii := Vector2(45 + level * 4, 30 + level * 5)
	var tip := base + Vector2(facing * sin(end), cos(end) - 1.0) * radii
	var width := (12 + level * 4) * smoothstep(0, 2.1, end - start) * fade
	if width < 0.2:
		return
	# 内弧贴近实体剑，从脚下随手臂抬升，外弧继续扫到头顶。
	var lift := smoothstep(0, 108, ms)
	_low_wing(canvas, facing, smoothstep(0, 0.85, canvas.charge_elapsed), (1.0 - lift) * smoothstep(0, 0.15, canvas.charge_elapsed), lift)
	var swing := smoothstep(25, 164, ms)
	var size := Vector2.ONE * (62.0 + 2.0 * level)
	var center := Vector2(7 * facing, -30.0 - 7 * swing)
	var arc_alpha := smoothstep(25, 86, ms) * (1.0 - smoothstep(112, 190, ms))
	_sprite(canvas, Tile.ARC, center, size, Color(Color.WHITE, arc_alpha), facing * (0.73 - swing * 2.4), facing < 0)
	_sprite(canvas, Tile.GLOW, tip, Vector2(49, 44), Color(JADE, fade * 0.7))
	_ribbon(canvas, base, facing, radii, start, end, width, Color("#00ac86", fade * 0.65))
	_ribbon(canvas, base, facing, radii, start, end, width * 0.65, Color(JADE, fade))
	_ribbon(canvas, base, facing, radii, start, end, width * 0.34, Color(MINT, fade))
	_ribbon(canvas, base, facing, radii, start, end, width * 0.18, Color(IVORY, fade))
	_ribbon(canvas, base, facing, radii + Vector2(4, 2), start + 0.05, end - 0.12, 2, Color(GOLD, fade))
	Formation.glint(canvas, tip, (6 + level) * fade, IVORY)

func _rising_feathers(t: float) -> void:
	var fade := 1.0 - smoothstep(0.28, 1.0, t)
	var lift := 1.0 - pow(1.0 - t, 2)
	for i in 14:
		var p := Vector2(direction * (21 + i * 13 % 44 - lift * (i % 4) * 12), -5 - lift * (39 + i * 19 % 48 + 6 * level))
		var drift := Vector2(direction * (2 - 9 * t), -4 - i % 7) * fade
		draw_line(p, p + drift, Color(GOLD if i % 3 == 0 else MINT, fade), 1.5)
	for i in level:
		var pos := Vector2(direction * (38 + 6 * i + (28 * i - 49) * lift), -12 - lift * (74 + 23 * (i % 2)))
		var angle := direction * (i * 0.65 - 1.9 * lift)
		_sprite(self, Tile.FEATHER, pos, Vector2(17, 22), Color(Color.WHITE, fade * smoothstep(0.0, 0.26, t)), angle, direction < 0)

func _guardians(t: float) -> void:
	var fade := 1.0 - smoothstep(0.53, 1, t)
	var entrance := smoothstep(0, 0.26, t)
	var radius := reach * (0.18 + 0.82 * smoothstep(0, 0.34, t))
	var height := 60 + level * 10
	# A foreshortened seal on the floor stays centered on the cast location.
	draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.18))
	draw_circle(Vector2.ZERO, radius, Color(JADE, 0.24 * fade))
	for r in [radius, radius * 0.86]:
		draw_arc(Vector2.ZERO, r, 0, TAU, 56, Color(GOLD, fade), 3)
	draw_set_transform(Vector2.ZERO)
	for i in 16:
		var x := sin(i * 3.7) * radius
		var h := (24 + i * 19 % 93) * entrance
		var bottom := Vector2(x, 0)
		var top := Vector2(x + 3, -h)
		draw_line(bottom, top, Color(GOLD, 0.1 * fade), 2 + i % 6)
		_spark(self, top, 3 * fade, IVORY)
	_sprite(self, Tile.GLOW, CENTER, Vector2(210, 150), Color(GOLD, 0.35 * fade))
	for side: int in [-1, 1]:
		var spacing := lerpf(36 + level * 4, 0.68 * reach, entrance)
		var pos := Vector2(side * spacing, -lerpf(25, height * 0.52, entrance) - 12 * t)
		var glow := Vector2(height, height * 1.45)
		_sprite(self, Tile.GLOW, pos, glow, Color(EMBER, 0.62 * fade))
		var knight_size := lerpf(55, height, entrance)
		_sprite(self, Tile.KNIGHT, pos, Vector2(0.76, 1) * knight_size, Color(1, 1, 1, fade * (0.55 + 0.45 * entrance)), 0, side < 0)
		_spark(self, pos + Vector2(20 * side, 5), (6 + 3 * sin(18 * t)) * fade, IVORY)
	var emblem := Vector2(0, -75 - 13 * entrance - 12 * t)
	_sprite(self, Tile.CROWN, emblem, Vector2(79, 38) * (0.68 + 0.32 * entrance), Color(1, 1, 1, fade))
	if healed:
		for i in 7:
			var p := Vector2((i - 3) * 9, -5 - fmod(t * 82 + i * 33, 65.0)).round()
			draw_rect(Rect2(p - Vector2(4,1), Vector2(9,3)), Color(MINT, fade))
			draw_rect(Rect2(p - Vector2(1,4), Vector2(3,9)), Color(MINT, fade))
	# The shock front reaches the same radius as the damage check.
	draw_arc(CENTER, radius, -PI, 0, 60, Color(MINT, 0.8 * fade), 2)

func _lion(t: float) -> void:
	var leap := 1.0 - pow(1.0 - minf(t / 0.42, 1.0), 2.0)
	var fade := 1.0 - smoothstep(0.52, 1.0, t)
	var head := Vector2(direction * (-12 + leap * 47), -32 - 6 * sin(PI * t))
	var size := (54.0 + level * 10) * (0.8 + 0.2 * leap)
	_sprite(self, Tile.GLOW, head, Vector2(158, 110), Color(EMBER, 0.64 * fade))
	for i in 19:
		var progress := fmod(t * 1.8 + i / 19.0, 1.0)
		var offset := (i * 17 % 49) - 24
		var pos := head + Vector2(-direction * (16 + 108 * progress), offset + 6 * sin(t * 13 + i))
		var streak := Color(GOLD if i % 3 else EMBER, fade * (1 - progress))
		draw_line(pos, pos + Vector2(direction * (38 - 23 * progress), -offset * 0.3), streak, 1 + i % 3)
	_sprite(self, Tile.LION, head, Vector2(size, size * 0.84), Color(1, 1, 1, fade), 0, direction < 0)
	_spark(self, head + Vector2(direction * size * 0.19, -size * 0.116), 7 * fade, IVORY)

func _roar(t: float) -> void:
	# Only a confirmed hit produces the three diagonal claw marks.
	var fade := 1.0 - smoothstep(0.08, 0.88, t)
	_sprite(self, Tile.BURST, Vector2.ZERO, Vector2(78, 66) * (0.6 + 0.68 * sqrt(t)), Color(1, 1, 1, fade))
	for i in 3:
		var phase := clampf((t - 0.075 * i) * 1.2, 0, 1)
		var axis := Vector2(direction * 0.51, -0.86)
		var mid := Vector2((i - 1) * 12 * direction, 0)
		var length := 45.0 if i == 1 else 35.0
		var start := mid - axis * length * (1 - 2 * phase * phase)
		var end := mid + axis * length * (2 * sqrt(phase) - 1)
		draw_line(start, end, Color(EMBER, fade * 0.86), 5)
		draw_line(start, end, Color(IVORY, fade), 2)
		_spark(self, end, sin(phase * PI) * 5.0, tint)

func _shatter(t: float) -> void:
	var fade := 1.0 - t
	_sprite(self, Tile.BURST, Vector2.ZERO, Vector2(70,54) * (0.48 + t), Color(0.7, 1, 0.87, fade))
	for i in 5:
		var point := Vector2.from_angle(TAU * i / 5.0) * (9 + 31 * sqrt(t))
		_sprite(self, Tile.FEATHER, point, Vector2(10,14), Color(1, 1, 1, fade), i + t * 3)
	_spark(self, Vector2.ZERO, 18 * fade, tint)
