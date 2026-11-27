extends Node2D


const VIEW_SIZE := Vector2(900, 1400)
const COLS := 7
const ROWS := 9
const RIVER_ROW := 4
const CELL := 97.4
const BOARD_X := 109.1
const BOARD_Y := 265.0
const BOARD_W := CELL * COLS
const BOARD_H := CELL * ROWS
const CARD_W := 167.5
const CARD_H := 72.0
const ENERGY_MAX := 10.0
const ENERGY_REGEN := 0.35
const START_ENERGY := 5.0
const OCCUPANCY_MAX := 1000
var escape_confirm := false

# 個位數數值：cost 部署費、hp 生命、atk 傷害、move 移動距離、
# move_cost 移動費、attack_cost 攻擊費、space 攜帶/占地費。
const UnitData = preload("res://scripts/unit_data.gd")
var UNIT_DATA: Dictionary = UnitData.get_all_units()

# 紅藍雙方各自獨立的 8 個卡槽，可重複配置。
var SIDE_LOADOUTS := {0: [], 1: []}
var SIDE_LOADOUT_COUNTS := {0: [], 1: []}
var SIDE_KING_CHOICES: Array = []
var damage_flashes: Array[Dictionary] = []
var attacker_shakes: Array[Dictionary] = []
var replay_events: Array[Dictionary] = []
var replay_clock := 0.0
var replay_saved := false
var snapshot_clock := 0.0
var remote_input_lock := false
var processing_remote_input := false

var units: Array[Dictionary] = []
var players: Array[Dictionary] = []
# 鼠標與鍵盤共用每一方同一份選框、卡槽與棋子選擇狀態。
var cursor_active: Array[bool] = [false, false]
var cursor_cell: Array[Vector2i] = [Vector2i(3, 7), Vector2i(3, 1)]
var selected_card: Array[int] = [-1, -1]
var selected_unit: Array[int] = [-1, -1]
var last_input_side := 0
var _last_mouse_cell := Vector2i(-99, -99)
var _last_mouse_side := -1
var game_over := false
var winner := -1
var next_unit_id := 1
var board_rect := Rect2(BOARD_X, BOARD_Y, BOARD_W, BOARD_H)
var status_tick := 0.0

func _ready() -> void:
	SIDE_LOADOUTS[0] = Session.decks[0].units.duplicate()
	SIDE_LOADOUTS[1] = (Session.decks[1].units if Session.mode == "single" else Session.decks[0].units).duplicate()
	SIDE_LOADOUT_COUNTS[0] = Session.decks[0].quantities.duplicate()
	SIDE_LOADOUT_COUNTS[1] = (Session.decks[1].quantities if Session.mode == "single" else Session.decks[0].quantities).duplicate()
	SIDE_KING_CHOICES = [str(Session.decks[0].king), str(Session.decks[1].king if Session.mode == "single" else Session.decks[0].king)]
	for side in range(2):
		var counts := {}
		var cooldowns := {}
		for key in UNIT_DATA.keys():
			counts[key] = 0
			cooldowns[key] = 0.0
		var player_label := str(Session.player_name) if (Session.mode == "lan_client" and side == 1) or (Session.mode != "lan_client" and side == 0) else "對手"
		players.append({
			"name": "藍方" if side == 0 else "紅方",
			"player_name": player_label,
			"color": Color("#55b8ff") if side == 0 else Color("#ff7184"),
			"energy": START_ENERGY,
			"counts": counts,
			"cooldowns": cooldowns
		})
	_spawn_unit(0, str(Session.decks[0].king), Vector2i(3, 8))
	_spawn_unit(1, str(Session.decks[1].king if Session.mode == "single" else Session.decks[0].king), Vector2i(3, 0))
	if Session.mode == "lan_host":
		print("[藍方] 牌組占地 %d/%d；等待紅方牌組同步。" % [_deck_occupancy(SIDE_LOADOUTS[0], SIDE_LOADOUT_COUNTS[0]), OCCUPANCY_MAX])
	elif Session.mode == "lan_client":
		print("[己方] 牌組占地 %d/%d；正在同步對局。" % [_deck_occupancy(SIDE_LOADOUTS[1], SIDE_LOADOUT_COUNTS[1]), OCCUPANCY_MAX])
	else:
		print("[系統] 遊戲開始；藍方占地 %d/%d，紅方占地 %d/%d" % [_deck_occupancy(SIDE_LOADOUTS[0], SIDE_LOADOUT_COUNTS[0]), OCCUPANCY_MAX, _deck_occupancy(SIDE_LOADOUTS[1], SIDE_LOADOUT_COUNTS[1]), OCCUPANCY_MAX])
	if Session.mode == "lan_client":
		call_deferred("_send_player_name")
	queue_redraw()
func _process(delta: float) -> void:
	replay_clock += delta
	_update_hit_feedback(delta)
	if Session.mode == "lan_client":
		queue_redraw()
		return
	snapshot_clock += delta
	if Session.mode == "lan_host" and snapshot_clock >= 0.15:
		snapshot_clock = 0.0
		rpc("receive_snapshot", _make_snapshot())
	if not game_over:
		status_tick += delta
		if status_tick >= 1.0:
			status_tick = 0.0
			_tick_status_effects()
		for side in range(2):
			players[side]["energy"] = minf(ENERGY_MAX, players[side]["energy"] + ENERGY_REGEN * delta)
			for key in players[side]["cooldowns"].keys():
				players[side]["cooldowns"][key] = maxf(0.0, players[side]["cooldowns"][key] - delta)
	queue_redraw()

func _tick_status_effects() -> void:
	for unit in units.duplicate():
		var statuses: Dictionary = unit.get("statuses", {})
		if int(statuses.get("poison", 0)) > 0:
			unit["hp"] -= int(statuses.get("poison_damage", 1))
			_flash_damage_cell(unit["cell"])
			statuses["poison"] = int(statuses["poison"]) - 1
			if unit["hp"] <= 0:
				_unit_died(unit, 1 - int(unit["side"]))
		if int(statuses.get("freeze", 0)) > 0:
			statuses["freeze"] = int(statuses["freeze"]) - 1
		unit["statuses"] = statuses

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color("#101827"))
	if _is_lan():
		var local_side := _local_side()
		_draw_hand(local_side, _hand_y(local_side))
		_draw_energy_bar(local_side, Rect2(150, 1310, 650, 48))
	else:
		_draw_energy_bar(1, Rect2(150, 20, 650, 48))
		_draw_hand(1, 82.0)
		_draw_hand(0, 1165.0)
		_draw_energy_bar(0, Rect2(150, 1330, 650, 48))
	_draw_board()
	_draw_units()
	if game_over:
		_draw_game_over()
	if escape_confirm:
		_draw_escape_confirm()
func _draw_energy_bar(side: int, rect: Rect2) -> void:
	var p: Dictionary = players[side]
	var col: Color = _side_color(side)
	_round_rect(rect, Color("#1b2940"), 9)
	var number_center := Vector2(112, rect.position.y + rect.size.y * 0.5)
	draw_circle(number_center, 25, Color("#0c1523"))
	draw_arc(number_center, 25, 0.0, TAU, 48, col.darkened(0.15), 2.5)
	var inner_x := rect.position.x + 9.0
	var inner_w := rect.size.x - 18.0
	var gap := 5.0
	var segment_w := (inner_w - gap * 9.0) / 10.0
	for i in range(10):
		var r := Rect2(inner_x + i * (segment_w + gap), rect.position.y + 11, segment_w, 26)
		_round_rect(r, Color("#0c1523"), 5)
		var amount := clampf(float(p["energy"]) - i, 0.0, 1.0)
		if amount > 0.0:
			_round_rect(Rect2(r.position, Vector2(r.size.x * amount, r.size.y)), col, 5)
	var energy_text := "%d" % int(floor(p["energy"]))
	var number_pos := number_center + Vector2(-8, 9)
	if energy_text == "10":
		var text_width := ThemeDB.fallback_font.get_string_size(energy_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		number_pos.x = number_center.x - text_width * 0.5
	_text(energy_text, number_pos, 27, Color("#e9f1ff"), true)
func _draw_hand(side: int, y: float) -> void:
	var side_col: Color = _side_color(side)
	for i in range(8):
		var x := 100.0 + float(i % 4) * 177.5
		@warning_ignore("integer_division")
		var yy := y + float(i / 4) * 82.0
		var rect := Rect2(x, yy, CARD_W, CARD_H)
		var key: String = str(SIDE_LOADOUTS[side][i])
		if key == "" or not UNIT_DATA.has(key):
			_round_rect(rect, Color("#101b2c"), 10)
			draw_rect(rect, side_col, false, 1.5)
			_text("空卡槽", Vector2(x + 48, yy + 42), 16, Color("#778ba5"))
			continue
		var d: Dictionary = UNIT_DATA[key]
		var chosen := selected_card[side] == i
		_round_rect(rect, Color("#405b76") if chosen else Color("#1c2a3e"), 10)
		draw_rect(Rect2(x, yy, 6, CARD_H), side_col)
		_text("%d" % d["cost"], Vector2(x + 12, yy + 24), 23, Color("#ffd77c"), true)
		_text("♥%d  ⚔%d  ↗%d" % [d["hp"], d["atk"], d["move"]], Vector2(x + 58, yy + 20), 12, Color("#eef4ff"), true)
		_text(str(d["name"]), Vector2(x + 12, yy + 45), 15, Color("#f1f5ff"), true)
		_text("移%d  攻%d  佔%d" % [d["move_cost"], d["attack_cost"], d["space"]], Vector2(x + 12, yy + 64), 10, Color("#aebfd4"))
		var remaining := _loadout_count(side, key) - int(players[side]["counts"][key])
		_text("×%d" % maxi(0, remaining), Vector2(x + 137, yy + 64), 12, Color("#ffffff"), true)
		var cd: float = players[side]["cooldowns"][key]
		if cd > 0.0:
			draw_rect(rect, Color(0.04, 0.07, 0.12, 0.38))
			var center := Vector2(x + CARD_W - 22, yy + 37)
			var ratio := clampf(cd / maxf(float(d["cool"]), 0.01), 0.0, 1.0)
			draw_arc(center, 14.0, 0.0, TAU, 48, Color("#0c1523"), 4.0)
			draw_arc(center, 14.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - ratio), 48, side_col, 4.0)
			_text("%d" % ceili(cd), center + Vector2(-4, 4), 11, Color("#ffffff"), true)
func _draw_board() -> void:
	var by := _board_y()
	_round_rect(Rect2(100, by - 9, 700, BOARD_H + 18), Color("#25344a"), 12)
	for y in range(ROWS):
		for x in range(COLS):
			var screen_cell := Vector2i(x, y)
			var logical_cell := _logical_cell(screen_cell)
			var r := Rect2(BOARD_X + x * CELL, by + y * CELL, CELL, CELL)
			var c := Color("#263b4c") if (x + logical_cell.y) % 2 == 0 else Color("#2c4355")
			if logical_cell.y == RIVER_ROW:
				c = Color("#9b805c") if _is_bridge(x) else (Color("#245d78") if x % 2 == 0 else Color("#286783"))
			_round_rect(r.grow(-1.5), c, 5)
	for flash in damage_flashes:
		var flash_cell: Vector2i = flash.get("cell", Vector2i(-1, -1))
		var ratio := clampf(float(flash.get("time", 0.0)) / 0.26, 0.0, 1.0)
		if flash_cell.x >= 0 and flash_cell.x < COLS and flash_cell.y >= 0 and flash_cell.y < ROWS:
			draw_rect(_cell_rect(_screen_cell(flash_cell)).grow(-2), Color(1.0, 0.12, 0.16, 0.48 * ratio), true)
			draw_rect(_cell_rect(_screen_cell(flash_cell)).grow(-3), Color(1.0, 0.48, 0.48, 0.9 * ratio), false, 2.0)
	var sides_to_draw = [0, 1] if not _is_lan() else [_local_side()]
	for side in sides_to_draw:
		if not cursor_active[side]:
			continue
		if selected_unit[side] != -1:
			var selected := _get_unit(selected_unit[side])
			if not selected.is_empty():
				_draw_reachable(selected, _side_color(side))
		var shown_cell := _screen_cell(cursor_cell[side])
		draw_rect(_cell_rect(shown_cell).grow(-3), _side_color(side), false, 3.0)
func _draw_reachable(unit: Dictionary, side_color: Color) -> void:
	for y in range(ROWS):
		for x in range(COLS):
			var screen_cell := Vector2i(x, y)
			var logical_cell := _logical_cell(screen_cell)
			# 可移動空格與可攻擊的敵方佔格都顯示同一種落點預覽。
			var reachable := _in_range(unit, logical_cell)
			if not reachable:
				var occupant := _unit_at(logical_cell)
				if not occupant.is_empty() and int(occupant["side"]) != int(unit["side"]):
					reachable = _in_range(unit, logical_cell, true)
			if reachable:
				draw_rect(_cell_rect(screen_cell).grow(-7), side_color, false, 1.5)
func _draw_units() -> void:
	for u in units:
		var shown_cell := _screen_cell(u["cell"])
		var center := _cell_rect(shown_cell).get_center() + _unit_shake_offset(int(u["id"]))
		var d: Dictionary = UNIT_DATA[u["type"]]
		var col: Color = d["color"]
		var side_col: Color = _side_color(int(u["side"]))
		draw_circle(center + Vector2(0, 4), 29, Color(0, 0, 0, 0.28))
		# 內部顏色表示陣營，外框顏色表示兵種。
		draw_circle(center, 26, side_col.darkened(0.22))
		draw_circle(center, 21, side_col)
		draw_arc(center, 25, 0, TAU, 36, col, 4.0)
		_text(_glyph(u["type"]), center + Vector2(-11, 8), 24, Color("#172235"), true)
		var ratio: float = clampf(float(u["hp"]) / float(d["hp"]), 0.0, 1.0)
		var hp_rect := Rect2(center + Vector2(-24, 31), Vector2(48, 6))
		_round_rect(hp_rect, Color("#101827"), 3)
		_round_rect(Rect2(hp_rect.position, Vector2(hp_rect.size.x * ratio, 6)), Color("#70e29b"), 3)
func _draw_game_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.02, 0.04, 0.08, 0.78))
	_round_rect(Rect2(145, 700, 610, 300), Color("#263a52"), 22)
	_text("GAME OVER", Vector2(330, 790), 34, Color("#ffffff"), true)
	var result_text := ""
	var result_color := Color("#ffd36a")
	if _is_lan():
		result_text = "己方獲勝！" if winner == _local_side() else "敵方獲勝！"
		result_color = _side_color(_local_side()) if winner == _local_side() else _side_color(1 - _local_side())
	else:
		result_text = "%s 獲勝！" % players[winner]["name"]
		result_color = players[winner]["color"]
	_text(result_text, Vector2(335, 865), 30, result_color, true)
	_text("按 ESC 返回主界面", Vector2(350, 940), 18, Color("#c4d4e8"))

func _draw_escape_confirm() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.01, 0.02, 0.05, 0.76))
	_round_rect(Rect2(145, 560, 610, 300), Color("#263a52"), 22)
	_text("確認返回？", Vector2(345, 645), 32, Color("#ffffff"), true)
	_text("返回將視為投降，對方直接獲勝。", Vector2(245, 715), 21, Color("#ffd98a"))
	_text("再次按 ESC 或 Enter 確認 · 按 N 取消", Vector2(250, 785), 18, Color("#c4d4e8"))
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		print("[輸入] 按鍵：%s" % OS.get_keycode_string(event.keycode))
	elif event is InputEventMouseButton and event.pressed:
		print("[輸入] 鼠標按鍵%d，位置(%d, %d)" % [event.button_index, roundi(event.position.x), roundi(event.position.y)])
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if game_over:
			if _is_lan(): multiplayer.multiplayer_peer = null
			get_tree().change_scene_to_file("res://scenes/main.tscn")
		elif escape_confirm:
			_confirm_surrender()
		else:
			escape_confirm = true
			queue_redraw()
		return
	if escape_confirm:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_Y]:
				_confirm_surrender()
			elif event.keycode in [KEY_N, KEY_BACKSPACE]:
				escape_confirm = false
				queue_redraw()
		return
	if Session.mode == "lan_client" and not remote_input_lock:
		if event is InputEventKey and event.pressed and not event.echo:
			var remote_key = event.keycode
			if remote_key == KEY_W: remote_key = KEY_DOWN
			elif remote_key == KEY_A: remote_key = KEY_LEFT
			elif remote_key == KEY_S: remote_key = KEY_UP
			elif remote_key == KEY_D: remote_key = KEY_RIGHT
			elif remote_key == KEY_SPACE: remote_key = KEY_KP_ENTER
			elif remote_key >= KEY_1 and remote_key <= KEY_8: remote_key = KEY_KP_1 + (remote_key - KEY_1)
			rpc_id(1, "receive_remote_key", remote_key, event.shift_pressed)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var remote_slot := _client_card_slot(event.position)
			if remote_slot >= 0:
				rpc_id(1, "receive_remote_card", remote_slot)
			else:
				var remote_pos := _client_mouse_to_host(event.position)
				rpc_id(1, "receive_remote_click", remote_pos)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_click(event.position)
func _handle_key(event: InputEventKey) -> void:
	if game_over:
		if event.keycode == KEY_R:
			get_tree().reload_current_scene()
		return
	var key := event.keycode
	var side := -1
	if key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE] or (key >= KEY_1 and key <= KEY_8 and not event.shift_pressed):
		side = 0
	elif key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_ENTER, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8]:
		side = 1
	elif event.shift_pressed and key >= KEY_1 and key <= KEY_8:
		side = 1
	if side == -1:
		return
	if Session.mode == "lan_host" and side == 1 and not processing_remote_input:
		return
	last_input_side = side
	if key >= KEY_1 and key <= KEY_8 and side == 0:
		_toggle_card(side, key - KEY_1)
	elif key >= KEY_1 and key <= KEY_8 and side == 1 and event.shift_pressed:
		_toggle_card(side, key - KEY_1)
	elif key >= KEY_KP_1 and key <= KEY_KP_8:
		_toggle_card(side, key - KEY_KP_1)
	elif key in [KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT, KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
		var next_cell: Vector2i = cursor_cell[side]
		if key in [KEY_A, KEY_LEFT]: next_cell.x = maxi(0, next_cell.x - 1)
		elif key in [KEY_D, KEY_RIGHT]: next_cell.x = mini(COLS - 1, next_cell.x + 1)
		elif key in [KEY_W, KEY_UP]: next_cell.y = maxi(0, next_cell.y - 1)
		elif key in [KEY_S, KEY_DOWN]: next_cell.y = mini(ROWS - 1, next_cell.y + 1)
		cursor_cell[side] = next_cell
		cursor_active[side] = true
	elif key in [KEY_SPACE, KEY_KP_ENTER]:
		cursor_active[side] = true
		_activate_cell(side, cursor_cell[side])
	queue_redraw()
func _toggle_card(side: int, slot: int) -> void:
	last_input_side = side
	if slot < 0 or slot >= 8 or str(SIDE_LOADOUTS[side][slot]) == "":
		return
	if selected_card[side] == slot:
		selected_card[side] = -1
		_log("取消卡槽 %d" % (slot + 1), side)
	else:
		selected_card[side] = slot
		selected_unit[side] = -1
		_log("選擇卡槽 %d：%s" % [slot + 1, UNIT_DATA[SIDE_LOADOUTS[side][slot]]["name"]], side)

func _handle_click(pos: Vector2) -> void:
	if game_over:
		return
	for side in range(2):
		for i in range(8):
			if _is_lan() and (side == 1 or processing_remote_input):
				continue
			@warning_ignore("integer_division")
			var card_rect := Rect2(100.0 + float(i % 4) * 177.5, _hand_y(side) + float(i / 4) * 82.0, CARD_W, CARD_H)
			if card_rect.has_point(pos):
				if str(SIDE_LOADOUTS[side][i]) == "":
					return
				_clear_other_mouse_side(side)
				last_input_side = side
				if selected_card[side] == i:
					selected_card[side] = -1
					_log("取消卡槽 %d" % (i + 1), side)
				else:
					selected_card[side] = i
					selected_unit[side] = -1
					_log("選擇卡槽 %d：%s" % [i + 1, UNIT_DATA[SIDE_LOADOUTS[side][i]]["name"]], side)
				queue_redraw()
				return
	if _board_rect().has_point(pos):
		var cell := Vector2i(int((pos.x - BOARD_X) / CELL), int((pos.y - _board_y()) / CELL))
		cell = _logical_cell(cell)
		var occupant := _unit_at(cell)
		var side := -1
		if _is_lan():
			side = 1 if processing_remote_input else 0
		elif not occupant.is_empty():
			# 點到敵棋時，若另一方正選中攻擊者，沿用攻擊者；否則由棋子所屬方接管。
			for i in range(2):
				if selected_unit[i] != -1:
					var active_unit := _get_unit(selected_unit[i])
					if not active_unit.is_empty() and int(active_unit["side"]) != int(occupant["side"]):
						side = i
						break
			if side == -1:
				side = int(occupant["side"])
		elif not _is_lan():
			# 單機模式依照半場判斷鼠標控制方。
			side = 1 if cell.y <= RIVER_ROW else 0
			var other_side := 1 - side
			if selected_unit[other_side] != -1:
				var active_unit := _get_unit(selected_unit[other_side])
				if not active_unit.is_empty() and _in_range(active_unit, cell):
					side = other_side
		_clear_other_mouse_side(side)
		last_input_side = side
		var same_empty_click := occupant.is_empty() and selected_unit[side] == -1 and selected_card[side] == -1 and cursor_active[side] and _last_mouse_cell == cell and _last_mouse_side == side
		cursor_cell[side] = cell
		cursor_active[side] = true
		if not occupant.is_empty() and selected_unit[side] == int(occupant["id"]) and selected_card[side] == -1:
			selected_unit[side] = -1
			_log("取消選中棋子", side)
		elif selected_unit[side] == -1 and selected_card[side] == -1 and occupant.is_empty():
			# 同一空格再次點擊即隱藏選框；換格點擊則移動同一個選框。
			if same_empty_click:
				cursor_active[side] = false
			_log("點擊空白格", side)
		else:
			_activate_cell(side, cell)
		_last_mouse_cell = cell
		_last_mouse_side = side
	else:
		# 棋盤外點擊只清除本次操作方的選擇。
		var clear_side := (1 if processing_remote_input else 0) if _is_lan() else last_input_side
		cursor_active[clear_side] = false
		selected_card[clear_side] = -1
		selected_unit[clear_side] = -1
		_last_mouse_side = -1
	queue_redraw()

func _clear_other_mouse_side(active_side: int) -> void:
	if _is_lan():
		return
	for side in range(2):
		if side != active_side:
			cursor_active[side] = false
			selected_card[side] = -1
			selected_unit[side] = -1

func _activate_cell(side: int, cell: Vector2i) -> void:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return
	last_input_side = side
	cursor_cell[side] = cell
	cursor_active[side] = true
	var occupant := _unit_at(cell)
	if selected_card[side] != -1:
		_place_unit(side, selected_card[side], cell)
		return
	if selected_unit[side] != -1:
		var selected := _get_unit(selected_unit[side])
		if selected.is_empty():
			selected_unit[side] = -1
			return
		if not occupant.is_empty() and occupant["side"] != side:
			_attack(selected, occupant)
			selected_unit[side] = -1
		elif occupant.is_empty():
			_move_unit(selected, cell)
			selected_unit[side] = -1
		elif occupant["side"] == side:
			if occupant["id"] == selected_unit[side]:
				selected_unit[side] = -1
				_log("取消選中棋子", side)
			else:
				selected_unit[side] = occupant["id"]
				_log("改為選中%s" % UNIT_DATA[occupant["type"]]["name"], side)
		return
	if not occupant.is_empty():
		if occupant["side"] == side:
			selected_unit[side] = occupant["id"]
			_log("選中%s" % UNIT_DATA[occupant["type"]]["name"], side)
		else:
			_log("不能選擇敵方棋子", side)
	elif selected_card[side] == -1:
		# 空格只顯示共用選框，不產生額外點擊框。
		pass
	queue_redraw()

func _place_unit(side: int, slot: int, cell: Vector2i) -> void:
	last_input_side = side
	var key: String = str(SIDE_LOADOUTS[side][slot])
	if key == "" or not UNIT_DATA.has(key): return
	var d: Dictionary = UNIT_DATA[key]
	if (side == 0 and cell.y <= RIVER_ROW) or (side == 1 and cell.y >= RIVER_ROW):
		_log("部署失敗：只能在己方半場部署")
		return
	if not _unit_at(cell).is_empty():
		_log("部署失敗：目標格已有棋子")
		return
	if players[side]["counts"][key] >= _loadout_count(side, key):
		_log("部署失敗：該兵種已達攜帶數量上限")
		return
	if players[side]["cooldowns"][key] > 0.0:
		_log("部署失敗：該兵種仍在冷卻")
		return
	if players[side]["energy"] < d["cost"]:
		_log("部署失敗：兵力不足")
		return
	players[side]["energy"] -= d["cost"]
	players[side]["counts"][key] += 1
	players[side]["cooldowns"][key] = d["cool"]
	_spawn_unit(side, key, cell)
	selected_card[side] = -1
	_log("部署%s，消耗兵力%d" % [d["name"], d["cost"]], side)

func _spawn_unit(side: int, key: String, cell: Vector2i) -> void:
	var d: Dictionary = UNIT_DATA[key]
	units.append({"id": next_unit_id, "side": side, "type": key, "cell": cell, "hp": d["hp"], "streak":0, "statuses":{}})
	next_unit_id += 1

func _move_unit(unit: Dictionary, target: Vector2i) -> void:
	last_input_side = int(unit["side"])
	if int(unit.get("statuses", {}).get("freeze", 0)) > 0:
		_log("棋子被凍結，暫時無法移動", last_input_side)
		return
	if not _in_range(unit, target):
		_log("移動失敗：超出移動距離或不符合棋子走法")
		return
	var cost: int = UNIT_DATA[unit["type"]]["move_cost"]
	var side: int = unit["side"]
	if players[side]["energy"] < cost:
		_log("移動失敗：兵力不足，需要%d" % cost)
		return
	players[side]["energy"] -= cost
	unit["cell"] = target
	unit["streak"] = 0
	_log("%s移動，消耗兵力%d" % [UNIT_DATA[unit["type"]]["name"], cost])

func _attack(attacker: Dictionary, target: Dictionary) -> void:
	last_input_side = int(attacker["side"])
	if int(attacker.get("statuses", {}).get("freeze", 0)) > 0:
		_log("棋子被凍結，暫時無法攻擊", last_input_side)
		return
	if not _in_range(attacker, target["cell"], true):
		_log("攻擊失敗：敵軍不在攻擊距離、走法或橋位範圍", last_input_side)
		return
	if _has_effect(target, "invisible") and not bool(target.get("revealed", false)):
		_log("攻擊失敗：目標處於隱形狀態", last_input_side)
		return
	var cost: int = UNIT_DATA[attacker["type"]]["attack_cost"]
	var side: int = attacker["side"]
	if players[side]["energy"] < cost:
		_log("攻擊失敗：兵力不足，需要%d" % cost, side)
		return
	players[side]["energy"] -= cost
	var streak := int(attacker.get("streak", 0)) + 1
	attacker["streak"] = streak
	var attacker_data: Dictionary = UNIT_DATA[attacker["type"]]
	var target_data: Dictionary = UNIT_DATA[target["type"]]
	var attack_type := UnitData.get_attack_type(attacker_data)
	var damage_result: Dictionary = UnitData.calculate_damage(
		attacker_data,
		target_data,
		streak,
		_has_effect(attacker, "hell"),
		int(target.get("shield", 0)),
		_has_effect(target, "shield")
	)
	var damage: int = int(damage_result["damage"])
	var actual_damage: int = int(damage_result["actual_damage"])
	target["hp"] -= actual_damage
	if actual_damage > 0:
		_flash_damage_cell(target["cell"])
		_shake_attacker(int(attacker["id"]))
	_log("%s攻擊%s，造成%d傷害，消耗兵力%d" % [UNIT_DATA[attacker["type"]]["name"], UNIT_DATA[target["type"]]["name"], actual_damage, cost], side)
	if attack_type == "effects" and _has_effect(attacker, "lifesteal") and actual_damage > 0:
		attacker["hp"] = mini(int(UNIT_DATA[attacker["type"]]["hp"]), int(attacker["hp"]) + int(ceil(actual_damage * float(UnitData.get_effect(attacker_data, "lifesteal").get("ratio", 0.5)))))
	if attack_type == "effects" and _has_effect(attacker, "poison"):
		target["statuses"]["poison"] = int(UnitData.get_effect(attacker_data, "poison").get("turns", 2))
		target["statuses"]["poison_damage"] = int(UnitData.get_effect(attacker_data, "poison").get("damage", 1))
	if attack_type == "effects" and _has_effect(attacker, "freeze"):
		target["statuses"]["freeze"] = int(UnitData.get_effect(attacker_data, "freeze").get("turns", 1))
	if _has_effect(target, "reflect") and actual_damage > 0:
		attacker["hp"] -= int(ceil(actual_damage * float(UnitData.get_effect(target_data, "reflect").get("ratio", 0.5))))
		_flash_damage_cell(attacker["cell"])
	if attack_type == "effects" and _has_effect(attacker, "heal"):
		_heal_nearby(attacker)
	if attack_type == "effects" and (_has_effect(attacker, "area") or _has_effect(attacker, "splash")):
		_apply_splash(attacker, target, damage)
	if attack_type == "effects" and _has_effect(attacker, "pierce"):
		_apply_pierce(attacker, target, damage)
	if attack_type == "effects" and _has_effect(attacker, "knockback"):
		_knockback(target, attacker)
	if attack_type == "effects" and _has_effect(attacker, "assassin_follow") and units.has(attacker) and int(attacker["hp"]) > 0:
		_assassin_follow(attacker, target)
	if target["hp"] <= 0:
		_unit_died(target, side)
	if attacker["hp"] <= 0 and units.has(attacker):
		_unit_died(attacker, 1 - side)
	queue_redraw()

func _flash_damage_cell(cell: Vector2i) -> void:
	damage_flashes.append({"cell": cell, "time": 0.26})
	if damage_flashes.size() > 24:
		damage_flashes.pop_front()

func _shake_attacker(unit_id: int) -> void:
	attacker_shakes.append({"id": unit_id, "time": 0.20, "elapsed": 0.0})
	if attacker_shakes.size() > 12:
		attacker_shakes.pop_front()

func _update_hit_feedback(delta: float) -> void:
	for i in range(damage_flashes.size() - 1, -1, -1):
		damage_flashes[i]["time"] = float(damage_flashes[i]["time"]) - delta
		if float(damage_flashes[i]["time"]) <= 0.0:
			damage_flashes.remove_at(i)
	for i in range(attacker_shakes.size() - 1, -1, -1):
		attacker_shakes[i]["time"] = float(attacker_shakes[i]["time"]) - delta
		attacker_shakes[i]["elapsed"] = float(attacker_shakes[i]["elapsed"]) + delta
		if float(attacker_shakes[i]["time"]) <= 0.0:
			attacker_shakes.remove_at(i)

func _unit_shake_offset(unit_id: int) -> Vector2:
	for shake in attacker_shakes:
		if int(shake["id"]) == unit_id:
			var elapsed := float(shake.get("elapsed", 0.0))
			var fade := clampf(float(shake["time"]) / 0.20, 0.0, 1.0)
			return Vector2(sin(elapsed * 95.0) * 3.0 * fade, cos(elapsed * 72.0) * 1.5 * fade)
	return Vector2.ZERO

func _has_effect(unit: Dictionary, effect_name: String) -> bool:
	var data: Dictionary = UNIT_DATA.get(unit.get("type", ""), {})
	return UnitData.get_effect(data, effect_name).size() > 0

func _heal_nearby(source: Dictionary) -> void:
	var effect := UnitData.get_effect(UNIT_DATA[source["type"]], "heal")
	var radius := int(effect.get("radius", 1))
	for ally in units:
		if ally["side"] == source["side"] and maxi(absi(ally["cell"].x - source["cell"].x), absi(ally["cell"].y - source["cell"].y)) <= radius:
			ally["hp"] = mini(int(UNIT_DATA[ally["type"]]["hp"]), int(ally["hp"]) + int(effect.get("value", 2)))

func _apply_splash(source: Dictionary, primary: Dictionary, damage: int) -> void:
	var source_data: Dictionary = UNIT_DATA[source["type"]]
	var effect := UnitData.get_effect(source_data, "splash")
	if effect.is_empty(): effect = UnitData.get_effect(source_data, "area")
	var radius := int(effect.get("radius", 1))
	var ratio := float(effect.get("ratio", 0.5))
	for other in units.duplicate():
		if other["side"] != source["side"] and other["id"] != primary["id"] and not _has_effect(other, "invisible") and maxi(absi(other["cell"].x - primary["cell"].x), absi(other["cell"].y - primary["cell"].y)) <= radius:
			other["hp"] -= int(ceil(damage * ratio))
			_flash_damage_cell(other["cell"])
			if other["hp"] <= 0:
				_unit_died(other, int(source["side"]))

func _apply_pierce(source: Dictionary, primary: Dictionary, damage: int) -> void:
	var origin: Vector2i = source["cell"]
	var target_cell: Vector2i = primary["cell"]
	var direction := Vector2i(signi(target_cell.x - origin.x), signi(target_cell.y - origin.y))
	var p := target_cell + direction
	var hits := 0
	var max_hits := int(UnitData.get_effect(UNIT_DATA[source["type"]], "pierce").get("targets", 2))
	while p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS and hits < max_hits:
		var other := _unit_at(p)
		if not other.is_empty():
			if other["side"] != source["side"]:
				other["hp"] -= damage
				_flash_damage_cell(other["cell"])
				hits += 1
				if other["hp"] <= 0:
					_unit_died(other, int(source["side"]))
			else:
				break
		p += direction

func _knockback(target: Dictionary, source: Dictionary) -> void:
	var direction := Vector2i(signi(target["cell"].x - source["cell"].x), signi(target["cell"].y - source["cell"].y))
	var distance := int(UnitData.get_effect(UNIT_DATA[source["type"]], "knockback").get("distance", 1))
	var destination: Vector2i = target["cell"] + direction * distance
	var same_bank = (target["cell"].y < RIVER_ROW) == (destination.y < RIVER_ROW)
	var king_cannot_cross = bool(UNIT_DATA[target["type"]].get("is_king", false)) and not same_bank
	if destination.x >= 0 and destination.x < COLS and destination.y >= 0 and destination.y < ROWS and destination.y != RIVER_ROW and not king_cannot_cross and _unit_at(destination).is_empty():
		target["cell"] = destination

func _unit_died(target: Dictionary, killer_side: int) -> void:
	for side in range(2):
		if selected_unit[side] == int(target["id"]):
			selected_unit[side] = -1
	var dead_type: String = target["type"]
	var dead_side: int = target["side"]
	var is_king := bool(UNIT_DATA[dead_type].get("is_king", false))
	if _has_effect(target, "death_rattle"):
		for nearby in units.duplicate():
			if nearby["side"] != dead_side and maxi(absi(nearby["cell"].x - target["cell"].x), absi(nearby["cell"].y - target["cell"].y)) <= int(UnitData.get_effect(UNIT_DATA[dead_type], "death_rattle").get("radius", 1)):
				nearby["hp"] -= int(UnitData.get_effect(UNIT_DATA[dead_type], "death_rattle").get("damage", 2))
				_flash_damage_cell(nearby["cell"])
				if nearby["hp"] <= 0:
					_unit_died(nearby, killer_side)
	var dead_cell: Vector2i = target["cell"]
	units.erase(target)
	if is_king:
		game_over = true
		winner = killer_side
		_log("王棋被擊敗，%s獲勝" % players[winner]["name"], killer_side)
	else:
		players[dead_side]["counts"][dead_type] = maxi(0, players[dead_side]["counts"][dead_type] - 1)
		_log("%s棋子被消滅" % UNIT_DATA[dead_type]["name"], killer_side)
		# 召喚僅在擊敗敵軍時觸發，且只使用預設兵種，不改動原卡槽。
		var summoned_type := ""
		for candidate in units:
			if candidate["side"] == killer_side and _has_effect(candidate, "summon"):
				summoned_type = str(UnitData.get_effect(UNIT_DATA[candidate["type"]], "summon").get("unit", "Pawn"))
				break
		if summoned_type != "" and UNIT_DATA.has(summoned_type) and not bool(UNIT_DATA[summoned_type].get("is_king", false)) and _unit_at(dead_cell).is_empty():
			if players[killer_side]["counts"].has(summoned_type):
				players[killer_side]["counts"][summoned_type] += 1
			_spawn_unit(killer_side, summoned_type, dead_cell)

func _assassin_follow(attacker: Dictionary, target: Dictionary) -> void:
	# 攻擊完成後，沿「刺客 -> 目標」方向再前進一格，落在目標身後。
	var direction := Vector2i(signi(target["cell"].x - attacker["cell"].x), signi(target["cell"].y - attacker["cell"].y))
	if direction == Vector2i.ZERO:
		return
	var destination: Vector2i = target["cell"] + direction * int(UnitData.get_effect(UNIT_DATA[attacker["type"]], "assassin_follow").get("distance", 1))
	if destination.x < 0 or destination.x >= COLS or destination.y < 0 or destination.y >= ROWS or destination.y == RIVER_ROW:
		return
	if not _unit_at(destination).is_empty():
		return
	if bool(UNIT_DATA[attacker["type"]].get("is_king", false)) and ((attacker["cell"].y < RIVER_ROW) != (destination.y < RIVER_ROW)):
		return
	attacker["cell"] = destination
	_log("%s發動背刺，移動至目標後方" % UNIT_DATA[attacker["type"]]["name"], int(attacker["side"]))
	queue_redraw()

func _in_range(unit: Dictionary, target: Vector2i, allow_occupied: bool = false) -> bool:
	var data: Dictionary = UNIT_DATA[unit["type"]]
	var occupant := _unit_at(target)
	var occupant_side := int(occupant["side"]) if not occupant.is_empty() else -1
	return UnitData.can_move(data, unit["cell"], target, int(unit["side"]), RIVER_ROW, COLS, ROWS, allow_occupied, occupant_side, Callable(self, "_path_clear"))

func _path_clear(from: Vector2i, to: Vector2i) -> bool:
	var dx := signi(to.x - from.x)
	var dy := signi(to.y - from.y)
	var p := from + Vector2i(dx, dy)
	while p != to:
		if not _unit_at(p).is_empty():
			return false
		p += Vector2i(dx, dy)
	return true

func _is_bridge(x: int) -> bool:
	return x in [1, 3, 5]

func _unit_at(cell: Vector2i) -> Dictionary:
	for u in units:
		if u["cell"] == cell:
			return u
	return {}

func _get_unit(id: int) -> Dictionary:
	for u in units:
		if u["id"] == id:
			return u
	return {}

func _loadout_count(side: int, key: String) -> int:
	var total := 0
	for slot in range(SIDE_LOADOUTS[side].size()):
		if str(SIDE_LOADOUTS[side][slot]) == key:
			total += int(SIDE_LOADOUT_COUNTS[side][slot])
	return total

func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(BOARD_X + cell.x * CELL, _board_y() + cell.y * CELL, CELL, CELL)

func _is_lan() -> bool:
	return Session.mode in ["lan_host", "lan_client"]

func _local_side() -> int:
	return 1 if Session.mode == "lan_client" else 0

func _side_color(side: int) -> Color:
	if _is_lan():
		return Color("#55b8ff") if side == _local_side() else Color("#ff7184")
	return Color("#55b8ff") if side == 0 else Color("#ff7184")

func _board_y() -> float:
	return 140.0 if _is_lan() else BOARD_Y

func _board_rect() -> Rect2:
	return Rect2(BOARD_X, _board_y(), BOARD_W, BOARD_H)

func _hand_y(side: int) -> float:
	if Session.mode == "lan_host":
		return 1050.0 if side == 0 else 82.0
	if Session.mode == "lan_client":
		return 1050.0
	return 82.0 if side == 1 else 1165.0

func _logical_cell(screen_cell: Vector2i) -> Vector2i:
	if Session.mode == "lan_client": return Vector2i(screen_cell.x, ROWS - 1 - screen_cell.y)
	return screen_cell

func _screen_cell(logical_cell: Vector2i) -> Vector2i:
	if Session.mode == "lan_client": return Vector2i(logical_cell.x, ROWS - 1 - logical_cell.y)
	return logical_cell

func _client_card_slot(pos: Vector2) -> int:
	for i in range(8):
		@warning_ignore("integer_division")
		var local_card := Rect2(100.0 + float(i % 4) * 177.5, _hand_y(1) + float(i / 4) * 82.0, CARD_W, CARD_H)
		if local_card.has_point(pos): return i
	return -1

func _client_mouse_to_host(pos: Vector2) -> Vector2:
	if _board_rect().has_point(pos):
		var screen_cell := Vector2i(int((pos.x - BOARD_X) / CELL), int((pos.y - _board_y()) / CELL))
		var logical_cell := Vector2i(screen_cell.x, ROWS - 1 - screen_cell.y)
		return Vector2(BOARD_X + (logical_cell.x + 0.5) * CELL, _board_y() + (logical_cell.y + 0.5) * CELL)
	return Vector2(-1, -1)

func _king_choices() -> Array:
	return SIDE_KING_CHOICES.duplicate()

func _deck_occupancy(loadout: Array, quantities: Array) -> int:
	var total := 0
	for slot in range(loadout.size()):
		var key := str(loadout[slot])
		if UNIT_DATA.has(key):
			total += int(UNIT_DATA[key].get("space", 0)) * int(quantities[slot])
	return total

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
		"FortressKing": return "壁"
		"WarKing": return "戰"
		"HealerKing": return "聖"
		"PhantomKing": return "幻"
		_: return "王"


@rpc("any_peer", "reliable")
func receive_remote_key(keycode: int, shift_pressed: bool) -> void:
	print("[輸入][遠端] 按鍵：%s" % OS.get_keycode_string(keycode))
	if Session.mode != "lan_host" or multiplayer.get_remote_sender_id() == 0: return
	@warning_ignore("int_as_enum_without_cast")
	var e := InputEventKey.new(); e.keycode = keycode; e.pressed = true; e.shift_pressed = shift_pressed
	processing_remote_input = true
	_handle_key(e)
	processing_remote_input = false

@rpc("any_peer", "reliable")
func receive_remote_card(slot: int) -> void:
	print("[輸入][遠端] 選擇卡槽：%d" % (slot + 1))
	if Session.mode != "lan_host" or multiplayer.get_remote_sender_id() == 0: return
	processing_remote_input = true
	_toggle_card(1, slot)
	processing_remote_input = false
	queue_redraw()

@rpc("any_peer", "reliable")
func receive_remote_click(pos: Vector2) -> void:
	print("[輸入][遠端] 鼠標點擊：(%d, %d)" % [roundi(pos.x), roundi(pos.y)])
	if Session.mode != "lan_host" or multiplayer.get_remote_sender_id() == 0:
		return
	# 客戶端已把點擊位置轉成主機棋盤座標；直接以紅方邏輯格處理，
	# 避免再經過主機鼠標的陣營推斷，確保能選中己方棋子並攻擊藍方棋子。
	processing_remote_input = true
	if _board_rect().has_point(pos):
		var cell := Vector2i(int((pos.x - BOARD_X) / CELL), int((pos.y - _board_y()) / CELL))
		cursor_cell[1] = cell
		cursor_active[1] = true
		last_input_side = 1
		_activate_cell(1, cell)
	else:
		selected_card[1] = -1
		selected_unit[1] = -1
		cursor_active[1] = false
	processing_remote_input = false
	queue_redraw()

func _make_snapshot() -> Dictionary:
	return {"units":units,"players":players,"game_over":game_over,"winner":winner,"next_unit_id":next_unit_id,"replay_events":replay_events,"cursor_active":cursor_active,"cursor_cell":cursor_cell,"selected_card":selected_card,"selected_unit":selected_unit,"loadouts":SIDE_LOADOUTS,"loadout_counts":SIDE_LOADOUT_COUNTS,"damage_flashes":damage_flashes,"attacker_shakes":attacker_shakes,"king_choices":_king_choices()}

@rpc("authority", "unreliable")
func receive_snapshot(state: Dictionary) -> void:
	if Session.mode != "lan_client": return
	units.clear()
	for item in state.get("units", []):
		units.append(item)
	players.clear()
	for item in state.get("players", []):
		players.append(item)
	game_over = state.get("game_over", false)
	winner = state.get("winner", -1)
	next_unit_id = state.get("next_unit_id", next_unit_id)
	replay_events.clear()
	for item in state.get("replay_events", []):
		replay_events.append(item)
	var incoming_active: Array = state.get("cursor_active", cursor_active)
	var incoming_cells: Array = state.get("cursor_cell", cursor_cell)
	var incoming_cards: Array = state.get("selected_card", selected_card)
	var incoming_units: Array = state.get("selected_unit", selected_unit)
	for i in range(2):
		cursor_active[i] = bool(incoming_active[i])
		cursor_cell[i] = incoming_cells[i]
		selected_card[i] = int(incoming_cards[i])
		selected_unit[i] = int(incoming_units[i])
	SIDE_LOADOUTS = state.get("loadouts", SIDE_LOADOUTS)
	SIDE_LOADOUT_COUNTS = state.get("loadout_counts", SIDE_LOADOUT_COUNTS)
	SIDE_KING_CHOICES = state.get("king_choices", SIDE_KING_CHOICES)
	damage_flashes.clear()
	for flash in state.get("damage_flashes", []):
		damage_flashes.append(flash)
	attacker_shakes.clear()
	for shake in state.get("attacker_shakes", []):
		attacker_shakes.append(shake)
	if game_over and not replay_saved:
		_save_match()
	queue_redraw()



func _send_player_name() -> void:
	if Session.mode == "lan_client" and multiplayer.multiplayer_peer != null:
		rpc_id(1, "receive_player_name", Session.player_name, Session.decks[0].units, Session.decks[0].quantities, str(Session.decks[0].king))

@rpc("any_peer", "reliable")
func receive_player_name(value: String, deck_units: Array, deck_quantities: Array, king_key: String) -> void:
	if Session.mode != "lan_host" or multiplayer.get_remote_sender_id() == 0:
		return
	players[1]["player_name"] = value
	if deck_units.size() != 8 or deck_quantities.size() != 8:
		return
	var validated_units: Array = deck_units.duplicate()
	var validated_quantities: Array = deck_quantities.duplicate()
	for slot in range(8):
		var unit_key := str(validated_units[slot])
		if unit_key == "" or not UNIT_DATA.has(unit_key) or bool(UNIT_DATA[unit_key].get("is_king", false)):
			validated_units[slot] = ""
			validated_quantities[slot] = 0
		else:
			validated_quantities[slot] = clampi(int(validated_quantities[slot]), 1, 99)
	if _deck_occupancy(validated_units, validated_quantities) > OCCUPANCY_MAX:
		_log("對手牌組占地超出上限，拒絕載入", 1)
		return
	SIDE_LOADOUTS[1] = validated_units
	SIDE_LOADOUT_COUNTS[1] = validated_quantities
	var validated_king := king_key if UNIT_DATA.has(king_key) and bool(UNIT_DATA[king_key].get("is_king", false)) else "King"
	SIDE_KING_CHOICES[1] = validated_king
	for existing in units.duplicate():
		if int(existing["side"]) == 1 and bool(UNIT_DATA[existing["type"]].get("is_king", false)):
			units.erase(existing)
	_spawn_unit(1, validated_king, Vector2i(3, 0))
	print("[紅方] 對手牌組占地 %d/%d" % [_deck_occupancy(SIDE_LOADOUTS[1], SIDE_LOADOUT_COUNTS[1]), OCCUPANCY_MAX])
	queue_redraw()

@rpc("any_peer", "reliable")
func receive_surrender() -> void:
	if Session.mode != "lan_host" or multiplayer.get_remote_sender_id() == 0:
		return
	_surrender(1)

func _confirm_surrender() -> void:
	escape_confirm = false
	if Session.mode == "lan_client":
		rpc_id(1, "receive_surrender")
	else:
		_surrender(0 if Session.mode == "lan_host" else last_input_side)
	queue_redraw()

func _surrender(side: int) -> void:
	if game_over: return
	game_over = true
	winner = 1 - side
	_log("%s投降，%s獲勝" % ["藍方" if side == 0 else "紅方", "藍方" if winner == 0 else "紅方"], side)
	queue_redraw()

func _save_match() -> void:
	if replay_saved: return
	replay_saved = true
	Session.save_replay({"version":"2.0","mode":Session.mode,"decks":SIDE_LOADOUTS,"deck_quantities":SIDE_LOADOUT_COUNTS,"king_choices":_king_choices(),"events":replay_events,"winner":winner,"winner_name":players[winner]["name"] if winner >= 0 else "","player_names":[players[0].get("player_name",""),players[1].get("player_name","")]})

func _log(message: String, side: int = -1) -> void:
	var who := side if side >= 0 else last_input_side
	var label := "藍方" if who == 0 else "紅方"
	print("[%s] %s" % [label, message])
	replay_events.append({"time": snappedf(replay_clock, 0.1), "side": who, "text": message, "energy": [float(players[0].get("energy",0)), float(players[1].get("energy",0))] if players.size()==2 else []})
	if game_over: _save_match()

func _round_rect(rect: Rect2, color: Color, radius: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(radius))
	draw_style_box(style, rect)

func _text(value: String, pos: Vector2, size: int, color: Color, _bold: bool = false) -> void:
	draw_string(ThemeDB.fallback_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
