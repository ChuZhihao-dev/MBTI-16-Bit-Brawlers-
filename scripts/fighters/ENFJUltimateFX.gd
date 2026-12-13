extends Node2D

const Dawn := preload("res://scripts/fighters/ENFJDawnTrail.gd")
const CAPTAIN := preload("res://assets/fighters/enfj/ultimate/salute.png")
const GOLD := Color("#ffc63d")
const LIGHT := Color("#fff8bd")
const JADE := Color("#54ffd3")
const NIGHT := Color("#021f20")
const SCREEN := Rect2(0, 0, 640, 360)

var direction: int
var duration: float
var elapsed := 0.0
var impact := false
var finish := false
var center: Vector2

func play(fighter: PixelFighter, target: PixelFighter = null) -> void:
	direction = fighter.facing
	impact = target != null
	finish = impact and target.is_ko
	duration = (0.46 if finish else 0.14) if impact else 0.82
	if impact:
		center = target.get_global_transform_with_canvas().origin + Vector2(0, -24)
	var overlay := CanvasLayer.new()
	overlay.layer = 9 if impact else 15
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.add_to_group("enfj_effects")
	fighter.get_parent().add_child(overlay)
	overlay.add_child(self)
	texture_filter = TEXTURE_FILTER_NEAREST
	GameManager.trigger_hitstop(duration)

func _process(delta: float) -> void:
	visible = not GameManager.is_pause_menu_open
	if not visible:
		GameManager.trigger_hitstop(duration - elapsed)
		return
	elapsed += delta
	if elapsed >= duration:
		get_parent().queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var t := clampf(elapsed / duration, 0.0, 1.0)
	if impact:
		_draw_impact(t)
		return
	var reveal := smoothstep(0, 0.11, t) * (1.0 - smoothstep(0.87, 1.0, t))
	var salute := smoothstep(0.23, 0.46, t)
	var order := smoothstep(0.72, 0.88, t)
	var step := 0 if t < 0.17 else (1 if t < 0.33 else (2 if t < 0.79 else 3))
	modulate.a = reveal
	draw_texture(Dawn.SKY, Vector2.ZERO)
	draw_rect(SCREEN, Color(NIGHT, 0.45 * (1 - salute)))
	_draw_company(t)
	# 集合时剑尖对准太阳的中轴，所有光束都在这里会合。
	var point := Vector2(320, 107)
	Dawn.wings(self, Vector2(320, 213), 102 + 74 * salute, 0.46 - 0.64 * salute, salute * (1 - order))
	if step == 2:
		_draw_oaths(t, point)
	var base := Vector2(320 + direction * (14 if step == 2 else 0), 278)
	draw_set_transform(Vector2(320, 278), 0.0, Vector2(1, 0.12))
	draw_circle(Vector2.ZERO, 68, Color(NIGHT, 0.78))
	draw_arc(Vector2.ZERO, 77 + 24 * salute, 0, TAU, 52, GOLD, 5)
	draw_set_transform(base, 0, Vector2(direction, 1))
	draw_texture_rect_region(CAPTAIN, Rect2(-112, -202, 269, 224), Rect2(384 * step, 0, 384, 320))
	draw_set_transform(Vector2.ZERO)
	if step == 2:
		var length := 48 + 62 * smoothstep(0.42, 0.72, t)
		var tip := Vector2(320, 149 - 0.77 * length)
		Dawn.art(self, Dawn.Tile.SWORD, tip, Vector2(0.44 * length, length), salute, 0, false, Vector2(0.5, 0))
		Dawn.glint(self, tip, 11 + 11 * sin(t * 13.0) ** 2, LIGHT)
	elif step == 3:
		var tip := base + Vector2(104 * direction, -75)
		Dawn.glint(self, tip, 23, LIGHT)
		draw_line(tip, tip + Vector2(direction * 240, 0), Color(GOLD, 0.85), 3)
	for i in 50:
		var pos := Vector2(fposmod(i * 83 + direction * 44 * t, 640), fposmod(i * 137 - t * (76 + i), 315))
		if absf(pos.x - 320) > 68:
			Dawn.glint(self, pos, 2.5 + sin(i + 8 * t) * 1.7, GOLD if i % 3 else JADE)
	_draw_title(t)
	# 上下收幕。转场只盖住演出层，不改变场内位置。
	var edge := roundf(180 * (1 - reveal))
	if edge > 0:
		draw_rect(Rect2(0, 0, 640, edge), NIGHT)
		draw_rect(Rect2(0, 360 - edge, 640, edge), NIGHT)
		for y in [edge, 360 - edge]:
			draw_line(Vector2(0, y), Vector2(640, y), GOLD, 2)

func _draw_company(t: float) -> void:
	for side: int in [-1, 1]:
		for i in 2:
			var pole := Vector2(320 + side * (150 + 82 * i), 265 + 11 * i)
			var flag := Dawn.Tile.FLAG + (int(t * 8) + i) % 2
			Dawn.art(self, flag, pole, Vector2(103, 168 + 32 * i), 1.0, side * 0.12, side > 0, Vector2(0.84, 1.0))
		for rank in 4:
			var time := t - 0.042 * rank
			var pose := Dawn.Tile.KNEEL if time < 0.17 else (Dawn.Tile.RISE if time < 0.31 else Dawn.Tile.SALUTE)
			var feet := Vector2(320 + side * (107 + 59 * rank + 13 * (1 - smoothstep(0, 0.46, t))), 264 + rank * 9)
			var size := 91 + rank * 14
			Dawn.art(self, pose, feet, Vector2(size, size), 1.0, 0, side > 0, Vector2(0.52, 0.97))

func _draw_oaths(t: float, focus: Vector2) -> void:
	for side: int in [-1, 1]:
		for j in 4:
			var p := clampf((t - 0.34 - 0.042 * j) / 0.28, 0.0, 1.0)
			if p <= 0.0 or p >= 1.0:
				continue
			var start := Vector2(320 + side * (67 + j * 52), 176 - j * 5)
			var prev := start
			for i in 10:
				var u := maxf(p - (9 - i) * 0.063, 0.0)
				var pt := start.lerp(focus, u) - Vector2(0, sin(PI * u) * (30 + j * 18))
				if i > 0:
					draw_line(prev, pt, Color(LIGHT if j % 2 else JADE, i * 0.1), 1 + i * 0.2)
				prev = pt
			Dawn.glint(self, prev, 7.0 * sin(p * PI), LIGHT)

func _draw_title(t: float) -> void:
	var font := ThemeDB.fallback_font
	for side: int in [-1, 1]:
		var start := Vector2(320 + side * 117, 324)
		var end := start + Vector2(123 * side * smoothstep(0.08, 0.4, t), 0)
		draw_line(start, end, GOLD, 1)
		Dawn.glint(self, start, 7, GOLD)
	for i in 4:
		var show := smoothstep(0.06 + 0.043 * i, 0.19 + 0.043 * i, t)
		var p := Vector2(216 + i * 52, roundf(339 + 12 * (1 - show)))
		var letter := "万众一剑"[i]
		draw_string_outline(font, p, letter, HORIZONTAL_ALIGNMENT_CENTER, 52, 42, 5, Color(NIGHT, show))
		draw_string(font, p, letter, HORIZONTAL_ALIGNMENT_CENTER, 52, 42, Color(LIGHT.lerp(GOLD, i * 0.16), show))

static func sun(canvas: CanvasItem, origin: Vector2, radius: float, phase: float, opacity: float) -> void:
	var color := Color(GOLD, opacity)
	canvas.draw_arc(origin,radius*0.55,0,TAU,32,color,1.5)
	for i in 8:
		var axis := Vector2.from_angle(i*TAU/8 + phase)
		var side := axis.orthogonal() * radius * 0.12
		var base := origin + axis * radius * 0.27
		var tip := origin + axis * radius * (1.0 if i%2 == 0 else 0.73)
		canvas.draw_colored_polygon(PackedVector2Array([base-side,tip,base+side]),color)
	canvas.draw_circle(origin, radius*0.29, Color(LIGHT,opacity))


func _draw_impact(t: float) -> void:
	# 剑痕以实际命中点为轴。只有终结一击才贯穿整屏。
	var fade := 1 - smoothstep(0.48, 1.0, t)
	var axis := Vector2(direction * 0.89, -0.456)
	var normal := axis.orthogonal()
	var length := (750.0 if finish else 150.0) * (0.18 + 0.82 * smoothstep(0, 0.42, t))
	draw_rect(SCREEN, Color(NIGHT, fade * (0.35 if finish else 0.14)))
	# 先在实际命中点收束，再沿剑锋方向裂开。挥空不触发这一层。
	var expand := 1 - pow(1.0 - t, 3)
	var radius := lerpf(9, 105 if finish else 58, expand)
	for side: int in [-1, 1]:
		var angle := axis.angle() + side * (0.4 + t)
		draw_arc(center, radius, angle, angle + 2.2 * side, 23, Color(GOLD, fade), 2)
		for i in 4:
			var ray := Vector2.from_angle(angle + side * i * 0.58)
			Dawn.glint(self, center + ray * radius, (3 + int(finish) * 2) * fade, LIGHT)
	if finish:
		var bloom := smoothstep(0.02, 0.48, t)
		for side: int in [-1, 1]:
			for i in 5:
				var direction_angle := axis.angle() + i * 0.067 * side
				var ray := Vector2.from_angle(direction_angle)
				var p := center + ray * (68 + bloom * (89 + i * 34)) * side
				var height := 88.0 - 8.0 * i
				Dawn.art(self, Dawn.Tile.SWORD, p, Vector2(0.46 * height, height), fade * bloom, direction_angle + PI * 0.5 * side)
				Dawn.glint(self, p + ray * side * height * 0.47, 6 * fade * bloom, GOLD)
	for i in 28:
		var ray := Vector2.from_angle(i * 2.4)
		var dist := (32.0 + 6 * (i % 9)) * sqrt(t) * (2.8 if finish else 1.0)
		var p := center + ray * (dist + 9)
		var col := Color(JADE if i % 2 else GOLD, fade)
		draw_line(p, p + ray * (6 + i * 13 % 39), col, 1 + i % 3)
		Dawn.glint(self, p, (2 + i % 4) * fade, col)
	for side: int in [-1, 1]:
		var end := center + axis * length * side
		var offset := normal * side * (11 + 12 * t)
		draw_line(center + offset, end * 0.88 + center * 0.12, Color(JADE, fade), 2)
		var width := normal * (6 if finish else 4) * fade
		draw_colored_polygon(PackedVector2Array([center - width, end, center + width]), Color(GOLD, 0.54 * fade))
		draw_line(center, end, Color(LIGHT, fade), 2)
	Dawn.glint(self, center, (29 if finish else 19) * fade, LIGHT)
