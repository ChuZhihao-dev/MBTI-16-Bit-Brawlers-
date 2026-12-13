extends Node2D
class_name PixelVFX

## 原生 640×360 像素打击特效管理器（纯像素块粒子、锐利星芒、造物台帧残影）

var _particles: Array[Dictionary] = []
var _ghosts: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _rings: Array[Dictionary] = []

static func get_current(tree: SceneTree) -> PixelVFX:
	var list: Array[Node] = tree.get_nodes_in_group("pixel_vfx")
	if not list.is_empty() and list[0] is PixelVFX:
		return list[0] as PixelVFX
	return null

func _ready() -> void:
	add_to_group("pixel_vfx")
	z_index = 20
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func spawn_hit_sparks(pos: Vector2, col: Color, count: int = 12, heavy: bool = false) -> void:
	for i in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(65.0, 180.0 if heavy else 125.0)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"size": 3.0 if (heavy and i % 3 == 0) else 2.0,
			"col": col if i % 2 == 0 else Color.WHITE,
			"t": randf_range(0.14, 0.28),
			"max_t": 0.28
		})
	_stars.append({
		"pos": pos,
		"radius": 22.0 if heavy else 14.0,
		"col": col,
		"t": 0.14,
		"max_t": 0.14
	})
	_rings.append({
		"pos": pos,
		"r0": 4.0,
		"r1": 34.0 if heavy else 22.0,
		"col": col,
		"t": 0.18,
		"max_t": 0.18
	})

func spawn_ghost(pos: Vector2, snapshot: Dictionary, col: Color, duration: float = 0.18) -> void:
	if snapshot.is_empty():
		return
	_ghosts.append({
		"pos": pos,
		"snap": snapshot,
		"col": col,
		"t": duration,
		"max_t": duration
	})

func spawn_floating_label(pos: Vector2, text: String, col: Color = Color.WHITE) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.1, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.global_position = pos.round() + Vector2(-18.0, -10.0)
	add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 22.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.42)
	tw.chain().tween_callback(lbl.queue_free)

func _process(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["t"] = float(p["t"]) - delta
		if float(p["t"]) <= 0.0:
			_particles.remove_at(i)
		else:
			var vel: Vector2 = p["vel"] as Vector2
			vel.y += 280.0 * delta
			p["vel"] = vel
			p["pos"] = (p["pos"] as Vector2) + vel * delta

	for i in range(_ghosts.size() - 1, -1, -1):
		var g: Dictionary = _ghosts[i]
		g["t"] = float(g["t"]) - delta
		if float(g["t"]) <= 0.0:
			_ghosts.remove_at(i)

	for i in range(_stars.size() - 1, -1, -1):
		var s: Dictionary = _stars[i]
		s["t"] = float(s["t"]) - delta
		if float(s["t"]) <= 0.0:
			_stars.remove_at(i)

	for i in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[i]
		r["t"] = float(r["t"]) - delta
		if float(r["t"]) <= 0.0:
			_rings.remove_at(i)

	queue_redraw()

func _draw() -> void:
	# 1. 造物台残影
	for g in _ghosts:
		var ratio: float = clampf(float(g["t"]) / maxf(0.01, float(g["max_t"])), 0.0, 1.0)
		var snap: Dictionary = g["snap"] as Dictionary
		var atlas: Texture2D = snap.get("atlas") as Texture2D
		if atlas == null:
			continue
		var rect: Rect2 = snap["rect"] as Rect2
		var piv: Vector2 = snap["pivot"] as Vector2
		var sc: float = float(snap["pixel_scale"])
		var face: int = int(snap["facing"])
		var col: Color = g["col"] as Color
		col.a = ratio * 0.55
		draw_set_transform((g["pos"] as Vector2).round(), 0.0, Vector2(float(face) * sc, sc))
		draw_texture_rect_region(atlas, Rect2(-piv, rect.size), rect, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 像素十字星芒
	for s in _stars:
		var ratio: float = clampf(float(s["t"]) / maxf(0.01, float(s["max_t"])), 0.0, 1.0)
		var p: Vector2 = (s["pos"] as Vector2).round()
		var rad: float = float(s["radius"]) * (1.2 - ratio * 0.35)
		var col: Color = s["col"] as Color
		col.a = ratio
		draw_line(p + Vector2(-rad, 0.0), p + Vector2(rad, 0.0), col, 2.0, false)
		draw_line(p + Vector2(0.0, -rad), p + Vector2(0.0, rad), col, 2.0, false)
		draw_rect(Rect2(p - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), Color(1.0, 1.0, 1.0, ratio), true)

	# 3. 像素扩散环
	for r in _rings:
		var progress: float = 1.0 - clampf(float(r["t"]) / maxf(0.01, float(r["max_t"])), 0.0, 1.0)
		var rad: float = lerpf(float(r["r0"]), float(r["r1"]), progress)
		var col: Color = r["col"] as Color
		col.a = 1.0 - progress
		draw_arc((r["pos"] as Vector2).round(), rad, 0.0, TAU, 16, col, 1.5, false)

	# 4. 像素方块粒子
	for p in _particles:
		var ratio: float = clampf(float(p["t"]) / maxf(0.01, float(p["max_t"])), 0.0, 1.0)
		var sz: float = float(p["size"])
		var pos: Vector2 = (p["pos"] as Vector2).round()
		var col: Color = p["col"] as Color
		col.a = ratio
		draw_rect(Rect2(pos - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)), col, true)
