extends RefCounted

# 共用的金色剑翼、前景骑士和落地碎岩。图块自带两像素透明边。
const ATLAS := preload("res://assets/fighters/enfj/ultimate/oath.png")
const SKY := preload("res://assets/fighters/enfj/ultimate/dawn.png")
enum Tile { KNEEL, RISE, SALUTE, FLAG, FLAG_FLY, SWORD, ARC, WING, ROCK }
const JADE := Color("#46ffc1")
const GOLD := Color("#ffbf38")
const LIGHT := Color("#ffffcc")
const NIGHT := Color("#011a24")
const CHARGE_START_MS := 300.0
const SWING_MS := 670.0
const STRIKE_MS := 740.0

static func art(c: CanvasItem, tile: int, pos: Vector2, size: Vector2, alpha := 1.0, angle := 0.0, flip := false, pivot := Vector2(0.5, 0.5)) -> void:
	if alpha <= 0 or size.x < 1 or size.y < 1:
		return
	var src := Rect2(2 + tile % 3 * 160, 2 + floori(tile / 3.0) * 160, 156, 156)
	c.draw_set_transform(pos.round(), angle, Vector2(-1 if flip else 1, 1))
	c.draw_texture_rect_region(ATLAS, Rect2(-pivot * size, size), src, Color(1, 1, 1, alpha))
	c.draw_set_transform(Vector2.ZERO)

static func glint(c: CanvasItem, pos: Vector2, r: float, col: Color) -> void:
	if r < 1:
		return
	var p := pos.round()
	var x := Vector2.RIGHT * r
	var y := Vector2.DOWN * r * 1.45
	c.draw_colored_polygon(PackedVector2Array([p - x, p - y * 0.12, p + x, p + y * 0.12]), col)
	c.draw_colored_polygon(PackedVector2Array([p - y, p + x * 0.15, p + y, p - x * 0.15]), col)
	c.draw_line(p - x * 0.53, p + x * 0.53, Color(LIGHT, col.a))
	c.draw_line(p - y * 0.53, p + y * 0.53, Color(LIGHT, col.a))

static func wings(c: CanvasItem, joint: Vector2, span: float, spread: float, opacity: float) -> void:
	for side: int in [-1, 1]:
		var point := joint + Vector2(6 * side, 0)
		art(c, Tile.WING, point, Vector2(span, span * 0.95), opacity, side * spread, side == 1, Vector2(0.89, 0.78))

# 出场的剑列先在背后展开，冲刺时转为平行流光，抵达后回到剑尖。
static func draw_formation(c: Node2D, facing: int, ms: float, origin: Vector2) -> void:
	var center := Vector2(0, -25)
	var fade := 1.0 - smoothstep(STRIKE_MS + 90, STRIKE_MS + 365, ms)
	var screen := -c.global_position
	c.draw_rect(Rect2(screen - Vector2(16, 16), Vector2(672, 392)), Color(NIGHT, 0.62 * fade))
	c.draw_texture(SKY, screen, Color(0.68, 0.82, 0.76, (0.35 - 0.19 * smoothstep(0, 300, ms)) * fade))
	var gather := smoothstep(0, 145, ms)
	var launch := smoothstep(CHARGE_START_MS - 72, CHARGE_START_MS + 36, ms)
	var land := smoothstep(SWING_MS, STRIKE_MS, ms)
	# 骑士留在发令处，避免把远处的虚影误读为伤害范围。
	var line_start := origin - c.global_position
	var rank_fade := 0.88 * (1.0 - smoothstep(400, STRIKE_MS + 150, ms))
	art(c, Tile.FLAG + int(ms / 116) % 2, line_start - Vector2(facing * 68, 0), Vector2(72, 101), rank_fade, 0.08 * facing, facing < 0, Vector2(0.84, 1.0))
	for i in 3:
		var pose := Tile.KNEEL if ms < 36 * i else (Tile.RISE if ms < 90 + 38 * i else Tile.SALUTE)
		var feet := line_start - Vector2(facing * (34 + i * 32), 0)
		art(c, pose, feet, Vector2(51, 54), rank_fade, 0, facing < 0, Vector2(0.5, 0.97))
	var span := 64 + 18 * gather
	if ms < STRIKE_MS:
		wings(c, center, span, -0.22 + 0.38 * gather, (1 - launch) * 0.9)
		for i in 7:
			var offset := i - 3
			var angle := offset * 0.37 * facing
			var path := Vector2.UP.rotated(angle)
			var fan := center + path * (45 + gather * 34 + (i % 2) * 9)
			var line := center + Vector2((-53 - 19 * absi(offset)) * facing, offset * 10 - 9)
			var pos := fan.lerp(line, launch).lerp(center + Vector2(facing * 10, -15), land)
			var pitch := lerpf(angle, facing * PI * 0.5, launch)
			var height := (34 + i % 2 * 9) * (1 - land * 0.6)
			if launch > 0:
				var tail := pos - Vector2(facing * (34 + fposmod(ms * 0.53 + i * 35, 110)), 0)
				var width := Vector2(0, 2.7)
				c.draw_colored_polygon(PackedVector2Array([tail, pos - width, pos + width]), Color(JADE if i % 2 else GOLD, 0.58 * launch * (1 - land)))
			art(c, Tile.SWORD, pos, Vector2(height * 0.45, height), 1 - land, pitch)
			glint(c, pos + Vector2.UP.rotated(pitch) * height * 0.44, 3.5 * (1 - land), LIGHT)
		if ms >= CHARGE_START_MS:
			art(c, Tile.WING, center, Vector2(98, 78), 0.92 - land * 0.56, -0.31 * facing, facing < 0, Vector2(0.86, 0.78))
		if ms >= SWING_MS:
			glint(c, center + Vector2(-32 * facing, -17), 18 * land, GOLD)
	else:
		var t := clampf((ms - STRIKE_MS) / 390.0, 0, 1)
		var sweep := smoothstep(0, 0.4, t)
		var alpha := 1 - smoothstep(0.27, 0.97, t)
		wings(c, center, 105 + 15 * sweep, 0.02 + t * 0.46, 0.86 * alpha)
		var joint := Vector2(facing * 6, -43)
		art(c, Tile.ARC, joint, Vector2(139, 140), alpha, facing * (0.36 - sweep * 1.39), facing < 0)
		for i in 15:
			var angle := -1.22 + i * 0.14
			var axis := Vector2(cos(angle) * facing, sin(angle))
			var p := joint + axis * ((36 + i * 11 % 33) * (1 + t * 1.05))
			c.draw_line(p, p + axis * (6 + i % 7), Color(GOLD if i % 3 else JADE, alpha), 2)
			glint(c, p, (2 + i % 4) * alpha, LIGHT)

static func draw_dive(c: CanvasItem, frame: int, ms: float, facing: int) -> void:
	var dive := smoothstep(0, 85, ms)
	var tip := Vector2(6 * facing, -2)
	for i in 12:
		var age := fposmod(ms * 0.009 + i * 0.37, 1)
		var offset := (9 + i * 5 % 14) * (1 if i % 2 else -1)
		var p := Vector2(offset * (0.55 + age), -11 - 62 * age)
		var col := Color(JADE if i % 3 else GOLD, (1.0 - age) * dive)
		c.draw_line(p, p + Vector2(offset * 0.22, -12 - i % 8), col, 1 + i % 2)
	if frame < 2:
		art(c, Tile.ARC, Vector2(0, -28), Vector2(54, 60), 0.72, facing * (-1.38 + ms * 0.03), facing < 0)
	else:
		for side: int in [-1, 1]:
			var pos := tip + Vector2(6 * side, -15)
			art(c, Tile.WING, pos, Vector2(32, 52), 0.78 * dive, -side * 0.36, side > 0, Vector2(0.89, 0.78))
			var trail := PackedVector2Array([tip, tip + Vector2(15 * side, -38), tip + Vector2(24 * side, -71), tip + Vector2(8 * side, -35)])
			c.draw_colored_polygon(trail, Color(JADE, 0.72 * dive))
		glint(c, tip, 8, LIGHT)

static func draw_crater(c: CanvasItem, t: float, reach: float) -> void:
	var open := smoothstep(0, 0.26, t)
	var fade := 1.0 - smoothstep(0.3, 1.0, t)
	var size := Vector2(reach * 2, 40 + 25 * open)
	art(c, Tile.ROCK, Vector2(0, 4), size, fade, 0, false, Vector2(0.5, 0.95))
	for side: int in [-1, 1]:
		var front := Vector2(side * reach * (0.32 + open * 0.68), -3)
		c.draw_line(Vector2.ZERO, front, Color(GOLD, fade), 2)
		glint(c, front, 9 * fade, LIGHT)
		for i in 7:
			var offset := Vector2((9 + i * 7) * side * sqrt(t), -(12 + (i * 19) % 47) * 4 * t * (1 - t))
			var length := 2.0 + i % 4
			c.draw_set_transform(offset.round(), side * (t * 7 + i))
			c.draw_rect(Rect2(-length, -length, 2 * length, length * 1.5), Color(NIGHT, fade))
			c.draw_line(Vector2(-length, -length), Vector2(length, -length), Color(GOLD if i % 2 else JADE, fade))
			c.draw_set_transform(Vector2.ZERO)
	glint(c, Vector2(0, -4), 14 * (1 - open), LIGHT)
