extends RefCounted
class_name AtelierCharacterLoader

## Pixel Atelier（像素造物台）角色导出包零配置加载器
## 同时兼容：
##   1) 标准整套角色导出包：character.json + <aid>/animation.json + <aid>/atlas.png
##   2) 示例/简化导出包：manifest.json（动作数组）+ <aid>/atlas.png

const LOOP_ACTIONS: Array[String] = ["idle", "run", "guard", "climb"]

static func load_character_pack(dir_path: String, fighter_id: String = "") -> Dictionary:
	var clean_dir: String = dir_path.trim_suffix("/")
	var fid: String = fighter_id if fighter_id != "" else clean_dir.get_file()
	var char_json_path: String = clean_dir.path_join("character.json")
	if FileAccess.file_exists(char_json_path):
		return _load_from_character_json(clean_dir, fid, char_json_path)
	var manifest_path: String = clean_dir.path_join("manifest.json")
	if FileAccess.file_exists(manifest_path):
		return _load_from_manifest_json(clean_dir, fid, manifest_path)
	push_warning("AtelierCharacterLoader: 未在 %s 找到 character.json 或 manifest.json" % clean_dir)
	return {"id": fid, "name": fid.to_upper(), "palette": [], "actions": {}}

static func _read_json(path: String) -> Variant:
	var txt: String = FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return null
	var parser := JSON.new()
	if parser.parse(txt) != OK:
		push_error("AtelierCharacterLoader: JSON 解析失败 %s (%s)" % [path, parser.get_error_message()])
		return null
	return parser.data

static func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			return res as Texture2D
	# 允许热加载尚未被 Godot 编辑器 .import 的外部 PNG 文件
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(path)) == OK:
		return ImageTexture.create_from_image(img)
	return null

static func _load_from_character_json(base_dir: String, fid: String, json_path: String) -> Dictionary:
	var raw: Variant = _read_json(json_path)
	if not (raw is Dictionary):
		return {"id": fid, "name": fid.to_upper(), "palette": [], "actions": {}}
	var root: Dictionary = raw as Dictionary
	var spec: Dictionary = root.get("spec", {}) as Dictionary
	var palette: Array[Color] = _parse_palette(spec.get("palette", []))
	var actions_out: Dictionary = {}
	var actions_map: Dictionary = root.get("actions", {}) as Dictionary
	for aid_key in actions_map.keys():
		var aid: String = String(aid_key)
		var meta: Dictionary = actions_map[aid_key] as Dictionary
		var rel_anim: String = String(meta.get("path", aid + "/animation.json"))
		var anim_path: String = base_dir.path_join(rel_anim)
		var action_dir: String = anim_path.get_base_dir()
		var anim_raw: Variant = _read_json(anim_path)
		if anim_raw is Dictionary:
			var parsed: Dictionary = _parse_action_dict(aid, anim_raw as Dictionary, action_dir.path_join("atlas.png"))
			if not parsed.is_empty():
				actions_out[aid] = parsed
	return {
		"id": fid,
		"name": String(root.get("name", fid.to_upper())),
		"palette": palette,
		"actions": actions_out
	}

static func _load_from_manifest_json(base_dir: String, fid: String, json_path: String) -> Dictionary:
	var raw: Variant = _read_json(json_path)
	var actions_out: Dictionary = {}
	if raw is Array:
		var arr: Array = raw as Array
		for item in arr:
			if item is Dictionary:
				var d: Dictionary = item as Dictionary
				var aid: String = String(d.get("id", ""))
				if aid == "":
					continue
				var atlas_path: String = base_dir.path_join(aid).path_join("atlas.png")
				var parsed: Dictionary = _parse_action_dict(aid, d, atlas_path)
				if not parsed.is_empty():
					actions_out[aid] = parsed
	return {
		"id": fid,
		"name": fid.to_upper(),
		"palette": [],
		"actions": actions_out
	}

static func _parse_action_dict(aid: String, d: Dictionary, atlas_path: String) -> Dictionary:
	var tex: Texture2D = _load_texture(atlas_path)
	if tex == null:
		push_warning("AtelierCharacterLoader: 缺少图集 %s" % atlas_path)
		return {}
	var fsize_arr: Array = d.get("frame_size", [160, 160]) as Array
	var fsize := Vector2i(int(fsize_arr[0]), int(fsize_arr[1])) if fsize_arr.size() >= 2 else Vector2i(160, 160)
	var pivot_arr: Array = d.get("pivot", [fsize.x * 0.5, fsize.y * 0.85]) as Array
	var default_pivot := Vector2(float(pivot_arr[0]), float(pivot_arr[1])) if pivot_arr.size() >= 2 else Vector2(fsize.x * 0.5, fsize.y * 0.85)

	var raw_frames: Array = d.get("frames", []) as Array
	var frames_out: Array[Dictionary] = []
	var acc_ms: int = 0
	for i in range(raw_frames.size()):
		var rf: Dictionary = raw_frames[i] as Dictionary
		var rect_arr: Array = rf.get("rect", [0, 0, fsize.x, fsize.y]) as Array
		var r := Rect2(float(rect_arr[0]), float(rect_arr[1]), float(rect_arr[2]), float(rect_arr[3]))
		var dur_ms: int = maxi(16, int(rf.get("duration_ms", 100)))
		var start_ms: int = int(rf.get("start_ms", acc_ms))
		var fpivot: Vector2 = default_pivot
		if rf.has("pivot") and rf["pivot"] is Array and (rf["pivot"] as Array).size() >= 2:
			var pa: Array = rf["pivot"] as Array
			fpivot = Vector2(float(pa[0]), float(pa[1]))
		frames_out.append({
			"index": int(rf.get("index", i)),
			"rect": r,
			"pivot": fpivot,
			"duration_ms": dur_ms,
			"start_ms": start_ms
		})
		acc_ms = start_ms + dur_ms

	var total_ms: int = maxi(acc_ms, int(d.get("duration_ms", acc_ms)))
	var is_loop: bool = bool(d.get("loop_preview", LOOP_ACTIONS.has(aid)))
	if not LOOP_ACTIONS.has(aid) and aid in ["light", "heavy", "dash", "jump", "hurt", "knockdown", "death", "skill"]:
		is_loop = false

	# 解析事件时间轴（优先使用 event_timeline，其次从 events.strikes/releases 构建，最后为攻击类动作提供智能兜底）
	var timeline: Array[Dictionary] = []
	if d.has("event_timeline") and d["event_timeline"] is Array:
		for ev in (d["event_timeline"] as Array):
			if ev is Dictionary:
				var ed: Dictionary = ev as Dictionary
				timeline.append({
					"type": String(ed.get("type", "strikes")),
					"index": int(ed.get("index", 0)),
					"start_ms": int(ed.get("start_ms", 0))
				})
	elif d.has("events") and d["events"] is Dictionary:
		var ev_map: Dictionary = d["events"] as Dictionary
		for kind_key in ev_map.keys():
			var kind_str: String = String(kind_key)
			var indices: Array = ev_map[kind_key] as Array
			for idx_val in indices:
				var fi: int = clampi(int(idx_val), 0, maxi(0, frames_out.size() - 1))
				var s_ms: int = int(frames_out[fi]["start_ms"]) if not frames_out.is_empty() else 0
				timeline.append({"type": kind_str, "index": fi, "start_ms": s_ms})
	elif aid in ["light", "heavy", "skill"] and not frames_out.is_empty():
		var fallback_idx: int = clampi(int(floor(float(frames_out.size()) * 0.42)), 0, frames_out.size() - 1)
		timeline.append({
			"type": "strikes" if aid != "skill" else "releases",
			"index": fallback_idx,
			"start_ms": int(frames_out[fallback_idx]["start_ms"])
		})
	timeline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start_ms"]) < int(b["start_ms"]))

	return {
		"id": aid,
		"atlas": tex,
		"frame_size": fsize,
		"pivot": default_pivot,
		"duration_ms": total_ms,
		"loop": is_loop,
		"frames": frames_out,
		"event_timeline": timeline
	}

static func _parse_palette(raw_pal: Variant) -> Array[Color]:
	var out: Array[Color] = []
	if raw_pal is Array:
		for item in (raw_pal as Array):
			if item is String:
				out.append(Color(String(item)))
	return out
