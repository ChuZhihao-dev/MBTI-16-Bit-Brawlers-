extends RefCounted

const Art := preload("res://scripts/fighters/ENFJSkillFX.gd")
const Dawn := preload("res://scripts/fighters/ENFJDawnTrail.gd")
const GOLD := Color("#ffc950")
const JADE := Color("#38ffbe")
const LIGHT := Color("#fffcd5")
const DEEP := Color("#005a57")

static func _seal(c: CanvasItem, foot: Vector2, radius: float, color: Color, alpha: float) -> void:
	c.draw_set_transform(foot, 0, Vector2(1, 0.2))
	c.draw_circle(Vector2.ZERO, radius, Color(color, 0.2 * alpha))
	c.draw_arc(Vector2.ZERO, radius, 0, TAU, 36, Color(color, alpha), 3)
	c.draw_set_transform(Vector2.ZERO)
	for side in [-1, 1]:
		Dawn.glint(c, foot + Vector2(side * radius, 0), 3.5 * alpha, LIGHT)

static func charge(c: PixelFighter, kind: String, point: Vector2) -> void:
	var t := c.charge_elapsed
	var power := smoothstep(0, 0.85, t)
	var alpha := smoothstep(0, 0.12, t)
	var axis := c.facing
	var color := JADE if kind == "pillar" else GOLD
	var foot := point - c.global_position
	var joint := Vector2(axis * 10, -23)
	var pulse := sin(13 * t)
	if kind == "ward":
		joint = Vector2(axis * 14, -17)
		Art._sprite(c, Art.Tile.WING, joint, Vector2(42, 34) * (0.8 + power), Color(1, 1, 1, alpha), -0.15 * axis, axis < 0, Vector2(0.9, 0.84))
		c.draw_arc(joint, 18 + 9 * power, -1.25 if axis > 0 else PI - 1.25, 1.25 if axis > 0 else PI + 1.25, 25, Color(GOLD, alpha), 1.5)
	elif kind == "decree":
		joint = Vector2(-2 * axis, -55)
		_seal(c, foot, 19, GOLD, alpha)
		Art._sprite(c, Art.Tile.CROWN, joint + Vector2(0, -11), Vector2(37, 18) * (0.78 + power * 0.5), Color(1, 1, 1, alpha))
		for side in [-1, 1]:
			var marker := foot + Vector2(side * 17, -12 + pulse * 2)
			c.draw_line(marker + Vector2(side * 5, -4), marker, Color(GOLD, alpha), 2)
			c.draw_line(marker, marker - Vector2(side * 5, -4), Color(GOLD, alpha), 2)
	else:
		joint = Vector2(5 * axis, -5)
		_seal(c, foot, 17, JADE, alpha)
		for i in 5:
			var u := fposmod(t * 1.4 + i * 0.24, 1.0)
			var start := foot + Vector2((i - 2) * 7, -u * (18 + 32 * power))
			c.draw_line(start, start - Vector2(0, 11), Color(JADE, alpha * (1 - u)), 2)
	Art._sprite(c, Art.Tile.GLOW, joint, Vector2.ONE * (52 + 40 * power), Color(color, 0.66 * alpha))
	for i in 10:
		var f := fposmod(t * 1.46 + i * 0.21, 1.0)
		var p := joint + Vector2.from_angle(i * 2.4 + t) * (40 * (1 - f))
		if p.y < -1:
			Dawn.glint(c, p, 3.3 * sin(PI * f) * alpha, color)
	Art.charge_meter(c, c.charge_level, t, -91 if kind == "decree" else -66, color)

static func decree(c: Node2D, age: float, hover: float, fall: float, lifetime: float, level: int) -> void:
	var plunge := clampf((age - hover) / fall, 0, 1)
	var impact := age - hover - fall
	var alpha := 1.0 - smoothstep(lifetime - 0.24, lifetime, age)
	var flare := smoothstep(0, 0.14, impact)
	var size := 66.0 + 6 * level
	var height := clampf(c.global_position.y - size - 22, 48, 100)
	var tip := Vector2(0, -height * (1.0 - plunge * plunge))
	_seal(c, Vector2.ZERO, 21 + 7 * flare, GOLD, alpha)
	Art._sprite(c, Art.Tile.GLOW, tip - Vector2(0, 24), Vector2(74, 116), Color(GOLD, alpha * 0.64))
	if impact < 0:
		c.draw_line(tip, Vector2.ZERO, Color(GOLD, 0.65), 1)
		for sign_x in [-1, 1]:
			c.draw_line(tip + Vector2(sign_x * 8, -17), Vector2(sign_x * 8, -height - 26), Color(JADE, plunge * 0.8), 2)
	else:
		var flash := 1 - smoothstep(0, 0.26, impact)
		c.draw_line(Vector2.ZERO, Vector2(0, -height - 43), Color(LIGHT, flash), 1.5)
		Dawn.glint(c, Vector2(0, -9), 14 * flash, GOLD)
		Art._sprite(c, Art.Tile.CRYSTALS, Vector2.ZERO, Vector2(62, 41) * (0.4 + 0.6 * flare), Color(1, 1, 1, alpha), 0, false, Vector2(0.5, 1))
		for i in 5:
			var p := Vector2(-18 + i * 9, -26 - sin(i * 3.5 + age * 9) * 4)
			Dawn.glint(c, p, 3 * alpha, GOLD)
	var joint := tip - Vector2(0, size * 0.74)
	Dawn.wings(c, joint, 28 + flare * 25, -0.18 + 0.36 * flare, alpha * 0.9)
	Art._sprite(c, Art.Tile.BLADE, tip, Vector2(size * 0.61, size), Color(1, 1, 1, alpha), 0, false, Vector2(0.5, 1))

static func ward(c: CanvasItem, facing: int, age: float, lifetime: float, flash: float) -> void:
	var alpha := 1.0 - smoothstep(lifetime - 0.14, lifetime, age)
	var opening := 0.64 + 0.36 * smoothstep(0, 0.12, age)
	var center := Vector2(0, -30)
	Art._sprite(c, Art.Tile.GLOW, center, Vector2(69, 99), Color(GOLD, (0.33 + 3 * flash) * alpha))
	Art._sprite(c, Art.Tile.WING, center, Vector2(54, 48) * opening, Color(1, 1, 1, alpha * 0.9), -0.28 * facing, facing < 0, Vector2(0.9, 0.85))
	c.draw_set_transform(center, 0, Vector2(facing, opening))
	var rim := PackedVector2Array([Vector2(-17, -20), Vector2(0, -30), Vector2(14, -22), Vector2(13, 4), Vector2(7, 17), Vector2(-2, 28), Vector2(-14, 10), Vector2(-17, -20)])
	c.draw_colored_polygon(rim, Color(DEEP, 0.9 * alpha))
	c.draw_polyline(rim, Color(GOLD, alpha), 2.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(-14,-18), Vector2(0,-26), Vector2(-2,21), Vector2(-11,9)]),Color(JADE, 0.25 * alpha))
	c.draw_polyline(PackedVector2Array([Vector2(-12,0), Vector2(-2,13), Vector2(10,0)]),Color(GOLD,0.85 * alpha), 1.5)
	c.draw_line(Vector2(0, -27), Vector2(-2, 25), Color(JADE, alpha), 1)
	c.draw_line(Vector2(-15, -11), Vector2(12, -11), Color(JADE, alpha), 1)
	c.draw_set_transform(Vector2.ZERO)
	Art._sprite(c, Art.Tile.CROWN, center + Vector2(0, -8), Vector2(26,15) * opening, Color(1,1,1,alpha))
	Dawn.glint(c, center - Vector2(0, 7), (5 + flash * 69) * alpha, GOLD)
	Dawn.glint(c, center - Vector2(0, 7), 5 * alpha, LIGHT)
	if flash > 0:
		c.draw_arc(center, 18 + (0.18 - flash) * 128, 0, TAU, 32, Color(LIGHT, flash * 5), 2)

static func pillar(c: CanvasItem, age: float, lifetime: float, flash: float, last: bool) -> void:
	var alpha := 1.0 - smoothstep(lifetime - 0.29, lifetime, age)
	var burst := flash / 0.18
	var height := (100 + (24 if last else 6) * burst) * (0.65 + 0.35 * smoothstep(0, 0.08, age))
	var top := Vector2(0, -height)
	_seal(c, Vector2.ZERO, 21 + 8 * burst, JADE, alpha)
	Art._sprite(c, Art.Tile.GLOW, top * 0.5, Vector2(86, 178), Color(JADE, alpha * 0.86))
	c.draw_rect(Rect2(-16, -height, 32, height), Color(JADE, (0.25 + burst * 0.37) * alpha))
	for side in [-1, 1]:
		var base := Vector2(side * 16, 0)
		c.draw_line(base, base + top, Color(GOLD, alpha), 1.5)
	c.draw_line(Vector2.ZERO, top, Color(LIGHT, alpha * (0.25 + burst * 0.68)), 2 + burst * 13)
	for i in 6:
		var f := fposmod(age * 1.3 + i / 6.0, 1.0)
		var p := top * f + Vector2(22 * sin(6 * f + age * 5 + i * PI), 0)
		Dawn.glint(c, p, (3.5 + 2 * burst) * alpha, GOLD)
	for i in 14:
		var u := fposmod(age * 1.9 + i * 0.317, 1.0)
		var origin := Vector2(13 * sin(i * 4.31), 0) + top * u
		c.draw_line(origin, origin + Vector2.UP * (9 + i % 11), Color(LIGHT if i % 3 else JADE, sin(PI * u) * alpha))
	Dawn.wings(c, top + Vector2(0, 4), 28 + 12 * burst, -0.38 + burst * 0.26, alpha)
	Art._sprite(c, Art.Tile.CROWN, top, Vector2(51, 25), Color(1, 1, 1, alpha))
	Dawn.glint(c, top, 13 * alpha * burst, LIGHT)
