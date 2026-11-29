extends Control

const DATA = preload("res://scripts/unit_data.gd")
const OCCUPANCY_MAX := 1000

var page := "home"
var title_label: Label
var status_label: Label
var ip_label: Label
var detail_label: Label
var deck_select := 0
var selected_unit := "Pawn"
var selected_king := "King"
var king_detail_label: Label
var selected_slot := -1
var detail_expanded := false
var replay_files: Array[String] = []
var discovery_timer := 0.0
var discovery_joining := false
var galaxy_time := 0.0
var redraw_accumulator := 0.0
var cheat_sequence: Array[int] = []
const CHEAT_CODE: Array[int] = [KEY_UP,KEY_UP,KEY_DOWN,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_LEFT,KEY_RIGHT,KEY_A,KEY_B]
var unit_data: Dictionary = DATA.get_all_units()
var name_edit: LineEdit
var capacity_bar: ProgressBar
var capacity_label: Label
var unit_scroll: ScrollContainer
var ui_theme: Theme

func _ready() -> void:
	_setup_theme()
	Session.load_decks()
	_show_home()
	set_process(true)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		print("[操作輸入] 按鍵：%s" % OS.get_keycode_string(event.keycode))
		cheat_sequence.append(int(event.keycode))
		if cheat_sequence.size() > CHEAT_CODE.size(): cheat_sequence.pop_front()
		if cheat_sequence == CHEAT_CODE:
			Session.cheat_enabled = true
			print("[作弊] 已啟用：下一場單機對戰兵力永久滿且可跨半場部署")
	elif event is InputEventMouseButton and event.pressed:
		print("[操作輸入] 鼠標按鍵%d，位置(%d, %d)" % [event.button_index, roundi(event.position.x), roundi(event.position.y)])

func _setup_theme() -> void:
	ui_theme = Theme.new()
	ui_theme.default_font_size = 18
	var button_normal := StyleBoxFlat.new()
	button_normal.bg_color = Color("#203957")
	button_normal.border_color = Color("#7195c4")
	button_normal.set_border_width_all(1)
	button_normal.set_corner_radius_all(11)
	button_normal.shadow_color = Color(0, 0, 0, 0.28)
	button_normal.shadow_size = 4
	var button_hover := button_normal.duplicate() as StyleBoxFlat
	button_hover.bg_color = Color("#2e527c")
	button_hover.border_color = Color("#a8c9f4")
	ui_theme.set_stylebox("normal", "Button", button_normal)
	ui_theme.set_stylebox("hover", "Button", button_hover)
	ui_theme.set_stylebox("pressed", "Button", button_hover)
	ui_theme.set_color("font_color", "Button", Color("#edf4ff"))
	theme = ui_theme

func _process(delta: float) -> void:
	galaxy_time += delta
	redraw_accumulator += delta
	if redraw_accumulator >= 1.0 / 30.0:
		redraw_accumulator = fposmod(redraw_accumulator, 1.0 / 30.0)
		queue_redraw()
	if page == "search":
		discovery_timer += delta
		if discovery_timer > 0.8:
			discovery_timer = 0.0
			_broadcast_discovery()
			_poll_discovery()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#050a19"))
	for i in range(6):
		var phase := fposmod(galaxy_time * (0.035 + float(i % 3) * 0.008) + float(i) / 6.0, 1.0)
		var x := lerpf(-90.0, size.x + 90.0, phase)
		var y := size.y * (0.16 + float((i * 37) % 68) / 100.0) + sin(galaxy_time * 0.22 + i) * 24.0
		var fade := sin(phase * PI) * 0.075
		var radius := 28.0 + float((i * 19) % 48)
		draw_circle(Vector2(x, y), radius, Color(0.34, 0.53, 0.82, fade * 0.28))
		draw_arc(Vector2(x, y), radius, 0.0, TAU, 64, Color(0.55, 0.72, 0.98, fade), 1.2)
	for i in range(190):
		var x := fposmod(float(i * 137) + sin(galaxy_time * 0.16 + i * 0.7) * 34.0, size.x)
		var y := fposmod(float(i * 83) + galaxy_time * (4.0 + float(i % 7) * 0.75), size.y)
		var pulse := 0.52 + 0.42 * sin(galaxy_time * (0.7 + float(i % 4) * 0.13) + i)
		var radius := 1.0 + float(i % 4) * 0.48
		draw_circle(Vector2(x, y), radius, Color(0.70, 0.83, 1.0, pulse))
	for i in range(3):
		var phase := fposmod(galaxy_time * (0.055 + i * 0.009) + i * 0.37, 1.0)
		if phase < 0.23:
			var t := phase / 0.23
			var start := Vector2(size.x * (0.08 + i * 0.24), size.y * (0.10 + i * 0.13))
			var finish := start + Vector2(size.x * 0.50, size.y * 0.25)
			var head := start.lerp(finish, t)
			draw_line(head - Vector2(105, 52), head, Color(0.52, 0.78, 1.0, 0.08), 9.0)
			draw_line(head - Vector2(82, 41), head, Color(0.67, 0.86, 1.0, 0.28), 3.0)
			draw_circle(head, 3.2, Color(0.92, 0.97, 1.0, 0.95))

func _clear() -> void:
	for child in get_children():
		if child != null:
			remove_child(child)
			child.queue_free()

func _base(title: String) -> VBoxContainer:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("margin_left", 28)
	root.add_theme_constant_override("margin_right", 28)
	add_child(root)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", Color("#f0f5ff"))
	root.add_child(heading)
	return root

func _make_panel(parent: Control, minimum: Vector2 = Vector2.ZERO) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.09, 0.16, 0.91)
	style.border_color = Color("#526e99")
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0, 0, 0, 0.30)
	style.shadow_size = 9
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _button(parent: Control, text: String, action: Callable, minimum: Vector2 = Vector2(430, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = minimum
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 23)
	b.add_theme_color_override("font_color", Color("#edf4ff"))
	b.add_theme_color_override("font_hover_color", Color("#ffffff"))
	b.add_theme_color_override("font_pressed_color", Color("#d9e8ff"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#203957")
	normal.border_color = Color("#7195c4")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(13)
	normal.shadow_color = Color(0, 0, 0, 0.36)
	normal.shadow_size = 6
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#2e527c")
	hover.border_color = Color("#a8c9f4")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#142941")
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(func():
		print("[操作] 點擊按鈕：%s" % text)
		action.call()
	)
	parent.add_child(b)
	return b

func _label(parent: Control, value: String, font_size: int = 18, color: Color = Color("#dbe8ff"), centered: bool = true) -> Label:
	var l := Label.new()
	l.text = value
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func _show_home() -> void:
	if page == "search":
		Session.udp_listener.close()
		Session.udp.close()
		multiplayer.multiplayer_peer = null
		discovery_joining = false
		Session.mode = "single"
	page = "home"
	_clear()
	var root := _base("星漢戰棋")
	var icon_panel := _make_panel(root, Vector2(256, 256))
	icon_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var icon := TextureRect.new()
	icon.texture = load("res://icon.png")
	icon.custom_minimum_size = Vector2(128, 128)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_panel.add_child(icon)
	_label(root, "星河之上 · 棋定乾坤", 19, Color("#9fc8f5"))
	_label(root, "製作人：光可伽藍", 18, Color("#b9c9df"))
	var name_panel := _make_panel(root, Vector2(390, 58))
	name_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "玩家名稱"
	name_edit.text = Session.player_name
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.custom_minimum_size = Vector2(350, 40)
	name_edit.add_theme_font_size_override("font_size", 21)
	name_edit.text_changed.connect(func(value: String): Session.player_name = value)
	name_edit.focus_exited.connect(func():
		Session.save_profile()
		print("[操作] 修改玩家名稱：%s" % Session.player_name)
	)
	name_panel.add_child(name_edit)
	_button(root, "牌組圖鑒", _show_codex)
	_button(root, "單機對戰", _start_single)
	_button(root, "聯機對戰", _show_search)
	_button(root, "對局回放", _show_replays)
	var profile_buttons := HBoxContainer.new()
	profile_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	profile_buttons.add_theme_constant_override("separation", 12)
	root.add_child(profile_buttons)
	_button(profile_buttons, "導出玩家資料", _show_export_dialog, Vector2(210, 64))
	_button(profile_buttons, "導入玩家資料", _show_import_dialog, Vector2(210, 64))
	_button(root, "退出遊戲", func(): get_tree().quit())

func _deck_capacity(deck_index: int) -> int:
	var total := 0
	for slot_index in range(Session.decks[deck_index].units.size()):
		var key := str(Session.decks[deck_index].units[slot_index])
		if key == "" or not unit_data.has(key):
			continue
		var quantity := int(Session.decks[deck_index].quantities[slot_index])
		total += int(unit_data[key].get("space", 0)) * quantity
	return total

func _deck_is_valid(deck_index: int) -> bool:
	return _deck_capacity(deck_index) <= OCCUPANCY_MAX

func _show_codex() -> void:
	page = "codex"
	_clear()
	var root := _base("圖 鑒 · 牌 組 編 輯")
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 16)
	root.add_child(tabs)
	for i in range(2):
		var tab := Button.new()
		tab.text = "牌組 %d%s" % [i + 1, " · 默認出戰" if i == 0 else " · 單機紅方"]
		tab.custom_minimum_size = Vector2(300, 48)
		tab.add_theme_font_size_override("font_size", 19)
		tab.pressed.connect(func():
			print("[操作] 切換至牌組%d" % (i + 1))
			deck_select = i
			selected_slot = -1
			_show_codex()
		)
		tabs.add_child(tab)
	_label(root, "王棋 · 每套牌組獨立選擇（可左右滑動）", 18, Color("#e5c98d"))
	var king_scroll := ScrollContainer.new()
	king_scroll.custom_minimum_size = Vector2(770, 102)
	king_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	king_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	king_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(king_scroll)
	var king_row := HBoxContainer.new()
	king_row.add_theme_constant_override("separation", 8)
	king_scroll.add_child(king_row)
	selected_king = str(Session.decks[deck_select].king)
	var king_names := DATA.get_king_keys()
	for key in king_names:
		var king_data: Dictionary = unit_data[key]
		var kb := Button.new()
		kb.text = "%s\n♥%d  ⚔%d  ↗%d\n占地 0" % [king_data.get("king_name", king_data.name), king_data.hp, king_data.atk, king_data.move]
		kb.custom_minimum_size = Vector2(135, 76)
		kb.add_theme_font_size_override("font_size", 14)
		if str(Session.decks[deck_select].king) == str(key): kb.modulate = Color("#ffd98a")
		kb.pressed.connect(func():
			selected_king = str(key)
			Session.decks[deck_select].king = str(key)
			Session.save_decks()
			print("[操作] 牌組%d王棋選擇：%s" % [deck_select + 1, king_data.get("king_name", king_data.name)])
			_show_codex()
		)
		king_row.add_child(kb)
	king_row.custom_minimum_size.x = 850
	king_detail_label = _label(root, _king_detail_text(), 14, Color("#d7e4f8"))
	king_detail_label.custom_minimum_size.y = 60
	var deck_tools := HBoxContainer.new()
	deck_tools.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(deck_tools)
	var swap_button := Button.new()
	swap_button.text = "交換紅藍方牌組"
	swap_button.custom_minimum_size = Vector2(250, 42)
	swap_button.pressed.connect(_swap_decks)
	deck_tools.add_child(swap_button)
	_label(root, "出戰卡槽 · 每行四格", 18, Color("#9fc8f5"))
	var slot_panel := _make_panel(root, Vector2(760, 160))
	slot_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var slots := GridContainer.new()
	slots.columns = 4
	slots.add_theme_constant_override("h_separation", 6)
	slots.add_theme_constant_override("v_separation", 8)
	slot_panel.add_child(slots)
	for i in range(8):
		var key := str(Session.decks[deck_select].units[i])
		var quantity := int(Session.decks[deck_select].quantities[i])
		var slot_item := HBoxContainer.new()
		slot_item.custom_minimum_size = Vector2(180, 66)
		slot_item.add_theme_constant_override("separation", 3)
		var slot_button := Button.new()
		slot_button.custom_minimum_size = Vector2(140, 64)
		slot_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == "" or not unit_data.has(key):
			slot_button.text = "%d  空卡槽" % (i + 1)
		else:
			slot_button.text = "%d  %s\n佔地 %d" % [i + 1, unit_data[key].name, int(unit_data[key].space)]
		slot_button.add_theme_font_size_override("font_size", 14)
		if selected_slot == i:
			slot_button.modulate = Color("#8fd4ff")
		slot_button.pressed.connect(func():
			selected_slot = i
			selected_unit = key
			detail_expanded = false
			print("[操作] 選中牌組%d卡槽%d：%s" % [deck_select + 1, i + 1, key if key != "" else "空槽"])
			_show_codex()
		)
		if key != "" and quantity > 0:
			var quantity_label := Label.new()
			quantity_label.text = "×%d" % quantity
			quantity_label.position = Vector2(91, 43)
			quantity_label.size = Vector2(43, 17)
			quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			quantity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			quantity_label.add_theme_font_size_override("font_size", 13)
			quantity_label.add_theme_color_override("font_color", Color("#ffe0a0"))
			slot_button.add_child(quantity_label)
		slot_item.add_child(slot_button)
		var quantity_tools := VBoxContainer.new()
		quantity_tools.custom_minimum_size = Vector2(32, 64)
		quantity_tools.add_theme_constant_override("separation", 3)
		var plus := Button.new()
		plus.text = "+"
		plus.custom_minimum_size = Vector2(30, 30)
		plus.add_theme_font_size_override("font_size", 20)
		plus.disabled = key == "" or quantity >= 99
		plus.tooltip_text = "增加此卡槽兵種數量"
		plus.pressed.connect(_change_slot_quantity.bind(i, 1))
		quantity_tools.add_child(plus)
		var minus := Button.new()
		minus.text = "−"
		minus.custom_minimum_size = Vector2(30, 30)
		minus.add_theme_font_size_override("font_size", 20)
		minus.disabled = key == "" or quantity <= 0
		minus.tooltip_text = "減少此卡槽兵種數量；減至零會清空卡槽"
		minus.pressed.connect(_change_slot_quantity.bind(i, -1))
		quantity_tools.add_child(minus)
		slot_item.add_child(quantity_tools)
		slots.add_child(slot_item)
	var capacity := _deck_capacity(deck_select)
	var capacity_panel := _make_panel(root, Vector2(760, 70))
	capacity_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var cap_box := VBoxContainer.new()
	cap_box.add_theme_constant_override("separation", 4)
	capacity_panel.add_child(cap_box)
	_label(cap_box, "出場總占地  %d / %d" % [capacity, OCCUPANCY_MAX], 17, Color("#f1d28f"))
	capacity_bar = ProgressBar.new()
	capacity_bar.min_value = 0
	capacity_bar.max_value = OCCUPANCY_MAX
	capacity_bar.value = capacity
	capacity_bar.show_percentage = false
	capacity_bar.custom_minimum_size = Vector2(700, 16)
	var cap_bg := StyleBoxFlat.new()
	cap_bg.bg_color = Color("#0d192b")
	cap_bg.set_corner_radius_all(8)
	var cap_fill := StyleBoxFlat.new()
	cap_fill.bg_color = Color("#65b9ee")
	cap_fill.set_corner_radius_all(8)
	capacity_bar.add_theme_stylebox_override("background", cap_bg)
	capacity_bar.add_theme_stylebox_override("fill", cap_fill)
	cap_box.add_child(capacity_bar)
	if capacity > OCCUPANCY_MAX:
		_label(root, "占地超出上限，請移除部分兵種。", 16, Color("#ff8585"))
	_label(root, "全部兵種 · 點擊查看數據；選中上方卡槽後點擊兵種即可放入或移除", 16, Color("#b6c8df"))
	unit_scroll = ScrollContainer.new()
	unit_scroll.custom_minimum_size = Vector2(770, 390)
	unit_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(unit_scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	unit_scroll.add_child(grid)
	for key in unit_data.keys():
		var d: Dictionary = unit_data[key]
		if bool(d.get("is_king", false)):
			continue
		var b := Button.new()
		b.text = ""
		b.custom_minimum_size = Vector2(180, 118)
		if selected_unit == key:
			b.modulate = Color("#b6dfff")
		b.pressed.connect(func(): _on_unit_pick(str(key)))
		var overlay := Control.new()
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(overlay)
		var fee_badge := PanelContainer.new()
		fee_badge.position = Vector2(5, 4)
		fee_badge.size = Vector2(34, 34)
		fee_badge.custom_minimum_size = Vector2(34, 34)
		fee_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fee_style := StyleBoxFlat.new()
		fee_style.bg_color = Color("#4b3b25")
		fee_style.border_color = Color("#d8b36b")
		fee_style.set_border_width_all(1)
		fee_style.set_corner_radius_all(18)
		fee_badge.add_theme_stylebox_override("panel", fee_style)
		var fee := Label.new()
		fee.text = str(d.cost)
		fee.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fee.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fee.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fee.add_theme_font_size_override("font_size", 17)
		fee.add_theme_color_override("font_color", Color("#ffe5a4"))
		fee_badge.add_child(fee)
		overlay.add_child(fee_badge)
		var glyph_label := Label.new()
		glyph_label.text = _glyph(str(key))
		glyph_label.position = Vector2(65, 1)
		glyph_label.size = Vector2(50, 43)
		glyph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph_label.add_theme_font_size_override("font_size", 32)
		glyph_label.add_theme_color_override("font_color", Color("#f3f6ff"))
		overlay.add_child(glyph_label)
		var name_label := Label.new()
		name_label.text = str(d.name)
		name_label.position = Vector2(3, 46)
		name_label.size = Vector2(174, 22)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.add_theme_font_size_override("font_size", 16)
		name_label.add_theme_color_override("font_color", Color("#edf4ff"))
		overlay.add_child(name_label)
		var stats_label := Label.new()
		stats_label.text = "♥%d   ⚔%d   ↗%d" % [d.hp, d.atk, d.move]
		stats_label.position = Vector2(3, 70)
		stats_label.size = Vector2(174, 20)
		stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stats_label.add_theme_font_size_override("font_size", 14)
		stats_label.add_theme_color_override("font_color", Color("#c9d9ef"))
		overlay.add_child(stats_label)
		var space_label := Label.new()
		space_label.text = "占地 %d" % d.space
		space_label.position = Vector2(3, 91)
		space_label.size = Vector2(174, 20)
		space_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		space_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		space_label.add_theme_font_size_override("font_size", 13)
		space_label.add_theme_color_override("font_color", Color("#e5c98d"))
		overlay.add_child(space_label)
		grid.add_child(b)
	detail_label = _label(root, _unit_detail_text(), 15, Color("#d7e4f8"))
	detail_label.custom_minimum_size.y = 96 if detail_expanded else 56
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(bottom)
	var save := Button.new()
	save.text = "保存牌組"
	save.custom_minimum_size = Vector2(220, 48)
	save.pressed.connect(func():
		Session.save_decks()
		print("[操作] 保存牌組%d配置" % (deck_select + 1))
		_show_codex()
	)
	bottom.add_child(save)
	var back := Button.new()
	back.text = "返回主界面"
	back.custom_minimum_size = Vector2(220, 48)
	back.pressed.connect(func():
		print("[操作] 返回主界面")
		_show_home()
	)
	bottom.add_child(back)


func _change_slot_quantity(slot_index: int, change: int) -> void:
	if slot_index < 0 or slot_index >= 8:
		return
	var key := str(Session.decks[deck_select].units[slot_index])
	if key == "" or not unit_data.has(key):
		return
	var next_quantity := int(Session.decks[deck_select].quantities[slot_index]) + change
	if next_quantity <= 0:
		Session.decks[deck_select].units[slot_index] = ""
		Session.decks[deck_select].quantities[slot_index] = 0
		if selected_slot == slot_index:
			selected_slot = -1
	else:
		Session.decks[deck_select].quantities[slot_index] = mini(next_quantity, 99)
		selected_slot = slot_index
		selected_unit = key
	Session.save_decks()
	print("[操作] 牌組%d卡槽%d數量調整：%+d，現為%d" % [deck_select + 1, slot_index + 1, change, int(Session.decks[deck_select].quantities[slot_index])])
	_show_codex()

func _on_unit_pick(key: String) -> void:
	print("[操作] 點擊兵種圖標：%s" % str(unit_data.get(key, {}).get("name", key)))
	if selected_slot >= 0:
		if bool(unit_data.get(key, {}).get("is_king", false)): return
		if str(Session.decks[deck_select].units[selected_slot]) != key:
			print("[操作] 修改牌組%d卡槽%d：%s → %s（數量重設為1）" % [deck_select + 1, selected_slot + 1, str(Session.decks[deck_select].units[selected_slot]), key])
			Session.decks[deck_select].units[selected_slot] = key
			Session.decks[deck_select].quantities[selected_slot] = 1
		selected_unit = key
		selected_slot = -1
		detail_expanded = true
		Session.save_decks()
		_show_codex()
		return
	selected_unit = key
	detail_expanded = true
	_show_codex()

func _king_detail_text() -> String:
	var key := str(Session.decks[deck_select].king)
	var d: Dictionary = unit_data.get(key, unit_data["King"])
	var effects: Array[String] = []
	for effect_key in d.get("effects", []):
		var effect:Dictionary=DATA.get_effect(d,str(effect_key))
		effects.append(str(effect.get("description",effect_key)))
	return (
		"王棋：%s  生命 %d  傷害 %d  移動 %d  移動費 %s  攻擊費 %s  占地 0\n效果：%s\n移動路徑：%s"
		% [
			d.get("king_name", d.name),
			d.hp,
			d.atk,
			d.move,
			DATA.format_cost(d.move_cost),
			DATA.format_cost(d.attack_cost),
			"；".join(PackedStringArray(effects)) if not effects.is_empty() else "無",
			"Vector 落點：" + str(d.get("moves", []))
		]
	)

func _swap_decks() -> void:
	var temp: Dictionary = Session.decks[0].duplicate(true)
	Session.decks[0] = Session.decks[1].duplicate(true)
	Session.decks[1] = temp
	Session.save_decks()
	print("[操作] 交換藍方與紅方牌組")
	_show_codex()

func _unit_detail_text() -> String:
	if not unit_data.has(selected_unit):
		return "選擇下方兵種查看詳細資料。"
	var d: Dictionary = unit_data[selected_unit]
	var basic := (
		"%s   生命 %d   傷害 %d   移動 %d   部署費 %s   移動費 %s   攻擊費 %s   占地 %d"
		% [
			d.name,
			d.hp,
			d.atk,
			d.move,
			DATA.format_cost(d.cost),
			DATA.format_cost(d.move_cost),
			DATA.format_cost(d.attack_cost),
			d.space
		]
	)
	if not detail_expanded:
		return basic + "\n點擊兵種圖標即可查看完整效果與移動規則。"
	var effect_descriptions: Array[String] = []
	for effect_key in d.get("effects", []):
		var effect:Dictionary=DATA.get_effect(d,str(effect_key))
		effect_descriptions.append(str(effect.get("description",effect_key)))
	var effects := "；".join(PackedStringArray(effect_descriptions)) if not effect_descriptions.is_empty() else "無"
	var movement := "Vector 落點：" + str(d.get("moves", []))
	var damage := str(d.get("damage_name", d.get("damage_type", "物理")))
	return basic + "\n效果：%s\n移動路徑：%s    傷害類型：%s    冷卻：%.1f 秒" % [effects, movement, damage, float(d.cool)]

func _glyph(key: String) -> String:
	match key:
		"Pawn": return "兵"
		"Knight": return "騎"
		"Rook": return "車"
		"Bishop": return "主"
		"Queen": return "后"
		"Guard": return "衛"
		"ShieldBearer": return "盾"
		"Medic": return "療"
		"Leech": return "噬"
		"VenomArcher": return "毒"
		"Piercer": return "穿"
		"FrostMage": return "霜"
		"Summoner": return "召"
		"Infernal": return "獄"
		"Bomber": return "爆"
		"Phantom": return "影"
		"Reflector": return "鏡"
		"SkyLancer": return "翔"
		"RiverWalker": return "水"
		"Blinker": return "閃"
		"Assassin": return "刺"
		_: return "棋"

func _start_single() -> void:
	if (not _deck_is_valid(0) or not _deck_is_valid(1)) and not Session.cheat_enabled:
		_show_capacity_error("單機對戰需要兩套牌組都不超過 1000 占地。")
		return
	Session.mode = "single"
	Session.player_name = name_edit.text.strip_edges() if name_edit else Session.player_name
	if Session.player_name.is_empty(): Session.player_name = "玩家"
	Session.save_decks()
	get_tree().change_scene_to_file("res://scenes/battle.tscn")

func _show_capacity_error(message: String) -> void:
	_clear()
	var root := _base("牌組占地超出上限")
	_label(root, message, 20, Color("#ff9696"))
	_label(root, "牌組一：%d / 1000    牌組二：%d / 1000" % [_deck_capacity(0), _deck_capacity(1)], 18)
	_button(root, "返回牌組編輯", _show_codex)
	_button(root, "返回主界面", _show_home)

func _get_local_ips() -> PackedStringArray:
	var result := PackedStringArray()
	for addr in IP.get_local_addresses():
		if addr.contains(":"):
			continue
		if addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		if not result.has(addr):
			result.append(addr)
	if result.is_empty():
		result.append("127.0.0.1")
	return result

func _get_broadcast_targets() -> PackedStringArray:
	var targets := PackedStringArray()
	targets.append("255.255.255.255")
	for ip in _get_local_ips():
		var parts := ip.split(".")
		if parts.size() == 4:
			var subnet_bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not targets.has(subnet_bcast):
				targets.append(subnet_bcast)
	return targets

func _log_and_update_local_ip() -> String:
	var ips := _get_local_ips()
	var ip_str := ", ".join(ips)
	print("[LAN] 本機 IP 地址: ", ip_str)
	if ip_label and is_instance_valid(ip_label):
		ip_label.text = "本機 IP：%s" % ip_str
	return ip_str

func _show_search() -> void:
	if not _deck_is_valid(0):
		_show_capacity_error("聯機對戰使用第一套牌組，請先將占地調整至 1000 以內。")
		return
	page = "search"
	discovery_timer = 0.8
	Session.player_name = name_edit.text.strip_edges() if name_edit else Session.player_name
	if Session.player_name.is_empty(): Session.player_name = "玩家"
	Session.save_decks()
	Session.mode = "search"
	_clear()
	var root := _base("局 域 網 匹 配")
	var ip_str := _log_and_update_local_ip()
	ip_label = _label(root, "本機 IP：%s" % ip_str, 18, Color("#ffd98a"))
	status_label = _label(root, "正在搜索同一局域網內的玩家…", 20, Color("#a9d3ff"))
	_button(root, "作為房主等待玩家", _host_game)
	_button(root, "重新搜索", func(): Session.discovered_hosts.clear(); status_label.text = "正在重新搜索…")
	var ip := LineEdit.new()
	ip.placeholder_text = "也可輸入對方 IP 直連"
	ip.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ip.custom_minimum_size = Vector2(360, 48)
	ip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(ip)
	_button(root, "連接此 IP", func(): _join_host(ip.text))
	_button(root, "返回", _show_home)
	Session.udp_listener.close()
	Session.udp_listener.set_broadcast_enabled(true)
	var bind_err := Session.udp_listener.bind(Session.DISCOVERY_PORT, "0.0.0.0")
	if bind_err != OK:
		push_warning("[LAN] UDP 監聽端口綁定失敗: %s" % bind_err)

func _ensure_discovery_socket() -> bool:
	if not Session.udp.is_bound():
		var bind_error := Session.udp.bind(0)
		if bind_error != OK:
			push_warning("[LAN] UDP 廣播 socket 綁定失敗：%s" % bind_error)
			return false
	Session.udp.set_broadcast_enabled(true)
	return true

func _broadcast_discovery() -> void:
	if not _ensure_discovery_socket():
		return
	var payload := ("RCD2?" + Session.player_name).to_utf8_buffer()
	for target_ip in _get_broadcast_targets():
		var address_error := Session.udp.set_dest_address(target_ip, Session.DISCOVERY_PORT)
		if address_error != OK:
			continue
		Session.udp.put_packet(payload)

func _poll_discovery() -> void:
	if not Session.udp_listener.is_bound():
		return
	var local_ips := _get_local_ips()
	var primary_local_ip := local_ips[0] if not local_ips.is_empty() else "127.0.0.1"
	while Session.udp_listener.get_available_packet_count() > 0:
		var packet := Session.udp_listener.get_packet().get_string_from_utf8()
		var ip := Session.udp_listener.get_packet_ip()
		if ip.is_empty() or ip == "127.0.0.1" or local_ips.has(ip):
			continue
		if packet.begins_with("RCD2?"):
			Session.udp.set_dest_address(ip, Session.DISCOVERY_PORT)
			Session.udp.put_packet(("RCD2!" + Session.player_name).to_utf8_buffer())
		elif packet.begins_with("RCD2!"):
			var peer_name := packet.trim_prefix("RCD2!")
			if status_label and is_instance_valid(status_label):
				status_label.text = "找到玩家：%s（%s）" % [peer_name, ip]
			if Session.mode == "search":
				if primary_local_ip < ip:
					_host_game()
				else:
					_join_host(ip)

func _host_game() -> void:
	_log_and_update_local_ip()
	_ensure_discovery_socket()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(Session.GAME_PORT, 1)
	if err != OK:
		if status_label and is_instance_valid(status_label):
			status_label.text = "建立房間失敗：%s" % err
		return
	multiplayer.multiplayer_peer = peer
	Session.mode = "lan_host"
	if _ensure_discovery_socket():
		var announce := ("RCD2!" + Session.player_name).to_utf8_buffer()
		for target_ip in _get_broadcast_targets():
			if Session.udp.set_dest_address(target_ip, Session.DISCOVERY_PORT) == OK:
				Session.udp.put_packet(announce)
	if status_label and is_instance_valid(status_label):
		status_label.text = "房間已建立（%s），等待對手連接…" % _get_local_ips()[0]
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)

func _on_peer_connected(_id: int) -> void:
	get_tree().change_scene_to_file("res://scenes/battle.tscn")

func _join_host(ip: String) -> void:
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty(): return
	if Session.mode == "lan_client" and multiplayer.multiplayer_peer != null:
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, Session.GAME_PORT)
	if err != OK:
		if status_label and is_instance_valid(status_label):
			status_label.text = "連接失敗：%s" % err
		return
	multiplayer.multiplayer_peer = peer
	Session.mode = "lan_client"
	if status_label and is_instance_valid(status_label):
		status_label.text = "正在連接至 %s…" % clean_ip
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)

func _on_connected_to_server() -> void:
	get_tree().change_scene_to_file("res://scenes/battle.tscn")

func _show_export_dialog() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.add_filter("*.json", "玩家資料 JSON")
	dialog.current_file = "xinghan_player_data.json"
	dialog.file_selected.connect(func(path: String):
		call_deferred("_finish_export", path, dialog)
	)
	add_child(dialog)
	dialog.popup_centered(Vector2i(760, 520))

func _show_import_dialog() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.add_filter("*.json", "玩家資料 JSON")
	dialog.file_selected.connect(func(path: String):
		call_deferred("_finish_import", path, dialog)
	)
	add_child(dialog)
	dialog.popup_centered(Vector2i(760, 520))


func _finish_export(path: String, dialog: FileDialog) -> void:
	var ok := Session.export_profile(path)
	print("[操作] 導出玩家資料：%s（%s）" % [path, "成功" if ok else "失敗"])
	if is_instance_valid(dialog):
		dialog.queue_free()

func _finish_import(path: String, dialog: FileDialog) -> void:
	var ok := Session.import_profile(path)
	print("[操作] 導入玩家資料：%s（%s）" % [path, "成功" if ok else "失敗"])
	if is_instance_valid(dialog):
		dialog.queue_free()
	if ok:
		_show_home()

func _show_replays() -> void:
	page = "replays"
	_clear()
	var root := _base("對 局 回 放")
	replay_files = Session.list_replays()
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680, 700)
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(660, 0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	if replay_files.is_empty():
		var empty_panel := _make_panel(list, Vector2(680, 150))
		empty_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var empty_label := _label(empty_panel, "尚無對局記錄。\n完成一場對局後，記錄會自動保存至 player_data.json。", 20)
		empty_label.custom_minimum_size = Vector2(640, 110)
		empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for replay_id in replay_files:
		var data:=Session.get_replay(replay_id)
		var row:=HBoxContainer.new()
		list.add_child(row)
		var b:=Button.new()
		b.text=str(data.get("date","對局"))+" · "+str(data.get("winner_name","未完成"))
		b.custom_minimum_size=Vector2(500,54)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): _view_replay(replay_id))
		row.add_child(b)
		var delete_button:=Button.new()
		delete_button.text="刪除"
		delete_button.custom_minimum_size=Vector2(100,54)
		delete_button.pressed.connect(func():
			Session.delete_replay(replay_id)
			_show_replays()
		)
		row.add_child(delete_button)
	_button(root,"返回主界面",_show_home)

func _view_replay(replay_id:String) -> void:
	var data:=Session.get_replay(replay_id)
	if data.is_empty():
		push_warning("[回放] 找不到對局記錄")
		return
	var frames:Variant=data.get("timeline",[])
	if not frames is Array or frames.is_empty():
		push_warning("[回放] 這是舊版文字日誌，沒有完整棋盤狀態，無法作為真實對局回放。")
		return
	Session.active_replay=data
	Session.mode="replay"
	get_tree().change_scene_to_file("res://scenes/battle.tscn")
