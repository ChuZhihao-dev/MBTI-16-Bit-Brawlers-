extends Control

const ART := preload("res://assets/ui/roster.png")
const MODES := ["ai", "pvp", "practice"]
const NAMES := ["单人对战", "本地双人", "自由练习"]
const TAGS := ["1P vs CPU", "1P vs 2P", "TRAINING"]
# Seven-row block lettering. Each row is a bit mask.
const GLYPHS := {
	"M": [99,119,127,107,99,99,99], "B": [30,27,27,30,27,27,30],
	"T": [31,31,14,14,14,14,14], "I": [31,31,14,14,14,31,31],
	"R": [30,27,27,30,30,27,27], "A": [14,27,27,31,31,27,27],
	"W": [99,99,99,107,127,119,99], "L": [24,24,24,24,24,31,31]
}
const GOLD := Color("#ffdb83")
const INK := Color("#091329")
var _buttons: Array[Button] = []
var _selected := 0
var _time := 0.0
var _leaving := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_selected = maxi(0, MODES.find(GameManager.battle_mode))
	for i in MODES.size():
		var b := Button.new()
		b.name = MODES[i]
		b.flat = true
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		b.position = Vector2(228, 183 + 37*i)
		b.size = Vector2(185, 32)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.mouse_entered.connect(b.grab_focus)
		b.focus_entered.connect(_select.bind(i))
		b.pressed.connect(_start.bind(i))
		add_child(b)
		_buttons.append(b)
	for i in _buttons.size():
		_buttons[i].focus_neighbor_top = _buttons[(i+2)%3].get_path()
		_buttons[i].focus_neighbor_bottom = _buttons[(i+1)%3].get_path()
	_buttons[_selected].grab_focus()

func _select(index: int) -> void:
	if index != _selected:
		_selected = index
		AudioManager.play_sfx("ui_click", -9.0)

func _start(index: int) -> void:
	if _leaving:
		return
	_leaving = true
	GameManager.battle_mode = MODES[index]
	AudioManager.play_sfx("ui_confirm")
	get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		get_viewport().set_input_as_handled()
		_start(_selected)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_W, KEY_S:
				_buttons[(_selected + (1 if event.physical_keycode == KEY_S else 2)) % 3].grab_focus()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_start(_selected)
			_:
				return
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _word(word: String, y: int, scale_x: int, gold: bool) -> void:
	var x0 := 320 - (word.length()*6+1)*scale_x/2
	for layer in [0, 1, 2]:
		var offset := 0
		for i in word.length():
			var width := 7 if word[i] in ["M","W"] else 5
			for row in 7:
				for col in width:
					if not (GLYPHS[word[i]][row] & (1 << (width-1-col))):
						continue
					var pos := Vector2(x0 + (offset+col)*scale_x + 8-row*2, y + row*6)
					var box := Rect2(pos, Vector2(scale_x,6))
					if layer == 0:
						draw_rect(box.grow(2), Color("#060d23"))
						box.position.y += 5
						draw_rect(box.grow(2), Color("#060d23"))
					elif layer == 1:
						box.position.y += 4
						draw_rect(box, Color("#a13d21") if gold else Color("#4161a0"))
					else:
						var tint := Color("#fff9cc").lerp(Color("#ffac24"),row/6.0) if gold else Color.WHITE.lerp(Color("#a6dbff"),row/6.0)
						draw_rect(box,tint)
			offset += width+1

func _label(s: String, x: int, y: int, size_px: int, tint: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,tint)

func _spark(x: int, y: int, radius: int, tint: Color) -> void:
	draw_rect(Rect2(x-radius,y,2*radius+1,1),tint)
	draw_rect(Rect2(x,y-radius,1,2*radius+1),tint)

const COLORS := [Color("#d69aff"),Color("#65ffb5"),Color("#63d6ff"),Color("#ffc055")]

func _portraits() -> void:
	var cell := ART.get_size()/4.0
	for i in GameManager.ROSTER.size():
		var group := i / 4
		var right := group % 2 == 1
		var col := i % 2
		var row := (group / 2)*2 + (i % 4)/2
		var y := row*90
		var x := (454 if right else -4) + col*95
		var accent: Color = COLORS[group]
		var skew := 9 if right else -9
		var tile := PackedVector2Array([Vector2(x-skew,y),Vector2(x+93-skew,y),
			Vector2(x+93+skew,y+88),Vector2(x+skew,y+88)])
		var uv := PackedVector2Array()
		var origin := Vector2(i%4,group)*cell
		for point in tile:
			var src := origin + cell*0.5 + (point - Vector2(x+46,y+44))*2.75
			uv.append(src/ART.get_size())
		draw_colored_polygon(tile,Color.WHITE,uv,ART)
		draw_line(tile[2],tile[3],accent,1)
		var tag := x + (33 if right else 16)
		draw_colored_polygon(PackedVector2Array([Vector2(tag,y+74),Vector2(tag+44,y+74),
			Vector2(tag+40,y+88),Vector2(tag-4,y+88)]),Color("#06091bf2"))
		draw_string(ThemeDB.fallback_font,Vector2(tag,y+85),GameManager.ROSTER[i].name,
			HORIZONTAL_ALIGNMENT_CENTER,40,10,accent)

func _draw() -> void:
	draw_rect(Rect2(0,0,640,360),INK)
	for i in 4:
		var right := i%2 == 1
		var origin := Vector2(456 if right else 184,0 if i < 2 else 360)
		for j in 12:
			var length := (26 + (j*43)%97)*(-1 if right else 1)
			draw_line(origin,origin+Vector2(length,(j*7+18)*(1 if i<2 else -1)),Color(COLORS[i],0.055),2)
	for i in 48:
		var phase := fmod(_time*0.15+i*0.317,1.0)
		_spark(185+(i*91)%270,int(360-phase*360),1 if i%5==0 else 0,Color(COLORS[i%4],0.55*sin(phase*PI)))
	_portraits()
	_word("MBTI",39,8,false)
	_word("BRAWL",89,7,true)
	_label("十 六 型 人 格 像 素 大 乱 斗",247,160,11,GOLD)
	for x in [222,397]:
		draw_rect(Rect2(x,155,21,1),GOLD)
	for i in MODES.size():
		var on := i == _selected
		var y := 183 + i*37
		var x := 228 + (5 if on else 0)
		var panel := PackedVector2Array([Vector2(x+7,y),Vector2(x+185,y),Vector2(x+178,y+31),Vector2(x,y+31)])
		draw_colored_polygon(panel, GOLD if on else Color("#09132be6"))
		draw_rect(Rect2(x+8,y,177,1),Color("#fffac9") if on else Color("#566480"))
		draw_rect(Rect2(x,y+30,178,1),Color("#f29539") if on else Color("#394461"))
		var tint := INK if on else Color("#ebf6ff")
		_label(NAMES[i],x+21,y+21,14,tint)
		_label(TAGS[i],x+110,y+19,9,Color("#713c18") if on else Color("#a6bddb"))
		if on:
			var px := x - 13 + roundi(2*sin(_time*4))
			for j in 6:
				draw_rect(Rect2(px+j,y+10+j,1,11-2*j), GOLD)
	_label("↑ ↓  选择      ENTER  确认",257,321,10,Color("#e1eafc"))
