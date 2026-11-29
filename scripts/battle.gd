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
const UnitData = preload("res://scripts/unit_data.gd")
var UNIT_DATA: Dictionary = UnitData.get_all_units()
var SIDE_LOADOUTS := {0: [], 1: []}
var SIDE_LOADOUT_COUNTS := {0: [], 1: []}
var SIDE_KING_CHOICES: Array = []
var damage_flashes: Array[Dictionary] = []
var attacker_shakes: Array[Dictionary] = []
var replay_events: Array[Dictionary] = []
var replay_clock := 0.0
var replay_saved := false
var replay_timeline: Array[Dictionary] = []
var replay_record_accum := 0.0
var replay_playback_time := 0.0
var replay_playback_index := 0
var replay_speed := 1.0
var replay_is_viewer := false
var snapshot_clock := 0.0
var remote_input_lock := false
var processing_remote_input := false

var units: Array[Dictionary] = []
var players: Array[Dictionary] = []
var active_stat_effects: Array[Dictionary] = []
var current_attack_source_id := -1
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
	# Battle data always uses one canonical shape: two indexed arrays, one per side.
	SIDE_LOADOUTS[0] = Session.decks[0]["units"].duplicate()
	SIDE_LOADOUTS[1] = (Session.decks[1]["units"] if Session.mode in ["single", "replay"] else Session.decks[0]["units"]).duplicate()
	SIDE_LOADOUT_COUNTS[0] = Session.decks[0]["quantities"].duplicate()
	SIDE_LOADOUT_COUNTS[1] = (Session.decks[1]["quantities"] if Session.mode in ["single", "replay"] else Session.decks[0]["quantities"]).duplicate()
	SIDE_KING_CHOICES = [str(Session.decks[0]["king"]), str(Session.decks[1]["king"] if Session.mode in ["single", "replay"] else Session.decks[0]["king"])]
	if Session.mode == "replay" and not _load_replay_deck_setup():
		push_error("[回放] 回放牌組資料格式錯誤，無法開始播放。")
		Session.mode = "single"
		Session.active_replay.clear()
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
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
	if Session.cheat_enabled and Session.mode == "single":
		for player in players: player["energy"] = ENERGY_MAX
	_spawn_unit(0, SIDE_KING_CHOICES[0], Vector2i(3, 8))
	_spawn_unit(1, SIDE_KING_CHOICES[1], Vector2i(3, 0))
	if Session.mode == "lan_host":
		print("[藍方] 牌組占地 %d/%d；等待紅方牌組同步。" % [_deck_occupancy(SIDE_LOADOUTS[0], SIDE_LOADOUT_COUNTS[0]), OCCUPANCY_MAX])
	elif Session.mode == "lan_client":
		print("[己方] 牌組占地 %d/%d；正在同步對局。" % [_deck_occupancy(SIDE_LOADOUTS[1], SIDE_LOADOUT_COUNTS[1]), OCCUPANCY_MAX])
	else:
		print("[系統] 遊戲開始；藍方占地 %d/%d，紅方占地 %d/%d" % [_deck_occupancy(SIDE_LOADOUTS[0], SIDE_LOADOUT_COUNTS[0]), OCCUPANCY_MAX, _deck_occupancy(SIDE_LOADOUTS[1], SIDE_LOADOUT_COUNTS[1]), OCCUPANCY_MAX])
	if Session.mode == "lan_client":
		call_deferred("_send_player_name")
	if Session.mode == "replay":
		replay_is_viewer = true
		var saved: Dictionary = Session.active_replay
		var frames = saved.get("timeline", [])
		for frame in frames:
			if frame is Dictionary: replay_timeline.append(frame)
		if not replay_timeline.is_empty():
			_apply_replay_state(replay_timeline[0])
	else:
		_record_replay_frame()
	queue_redraw()
func _load_replay_deck_setup() -> bool:
	var saved_decks: Variant = Session.active_replay.get("decks")
	var saved_counts: Variant = Session.active_replay.get("deck_quantities")
	var saved_kings: Variant = Session.active_replay.get("king_choices")
	if not saved_decks is Array or saved_decks.size() != 2:
		return false
	if not saved_counts is Array or saved_counts.size() != 2:
		return false
	if not saved_kings is Array or saved_kings.size() != 2:
		return false
	for side in range(2):
		if not saved_decks[side] is Array or saved_decks[side].size() != 8:
			return false
		if not saved_counts[side] is Array or saved_counts[side].size() != 8:
			return false
		SIDE_LOADOUTS[side] = saved_decks[side].duplicate()
		SIDE_LOADOUT_COUNTS[side] = saved_counts[side].duplicate()
		SIDE_KING_CHOICES[side] = str(saved_kings[side])
	return true

func _process(delta: float) -> void:
	if replay_is_viewer:
		if replay_timeline.size() > 1:
			replay_playback_time += delta * replay_speed
			while replay_playback_index + 1 < replay_timeline.size() and float(replay_timeline[replay_playback_index + 1].get("time", 0.0)) <= replay_playback_time:
				replay_playback_index += 1
				_apply_replay_state(replay_timeline[replay_playback_index])
			if replay_playback_index >= replay_timeline.size() - 1:
				replay_playback_time = float(replay_timeline[-1].get("time", replay_playback_time))
		queue_redraw()
		return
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
			if not Session.cheat_enabled or Session.mode != "single":
				players[side]["energy"] = minf(ENERGY_MAX, players[side]["energy"] + ENERGY_REGEN * delta)
			else:
				players[side]["energy"] = ENERGY_MAX
			for key in players[side]["cooldowns"].keys():
				players[side]["cooldowns"][key] = maxf(0.0, players[side]["cooldowns"][key] - delta)
	if not game_over and Session.mode != "lan_client":
		replay_record_accum += delta
		if replay_record_accum >= 0.1:
			replay_record_accum = 0.0
			_record_replay_frame()
	queue_redraw()

func _record_replay_frame() -> void:
	if replay_is_viewer or Session.mode == "lan_client": return
	var frame := _capture_replay_state()
	frame["time"] = replay_clock
	if replay_timeline.is_empty():
		replay_timeline.append(frame)
	else:
		var last_time:=float(replay_timeline[-1].get("time",-1.0))
		if replay_clock<=last_time: frame["time"]=last_time+0.08
		replay_timeline.append(frame)

func _capture_replay_state() -> Dictionary:
	var packed_units:Array = []
	for unit in units:
		var item:=unit.duplicate(true)
		var cell:Vector2i=item.get("cell",Vector2i.ZERO)
		item["cell"]=[cell.x,cell.y]
		packed_units.append(item)
	var packed_players:Array = []
	for player in players:
		packed_players.append({
			"energy": float(player.get("energy", 0.0)),
			"counts": player.get("counts", {}).duplicate(true),
			"cooldowns": player.get("cooldowns", {}).duplicate(true),
			"name": str(player.get("name", "")),
			"player_name": str(player.get("player_name", ""))
		})
	var packed_flashes:Array=[]
	for flash in damage_flashes:
		var item:=flash.duplicate(true)
		var cell:Vector2i=item.get("cell",Vector2i.ZERO)
		item["cell"]=[cell.x,cell.y]
		packed_flashes.append(item)
	return {
		"units": packed_units,
		"players": packed_players,
		"active_stat_effects": active_stat_effects.duplicate(true),
		"game_over": game_over,
		"winner": winner,
		"next_unit_id": next_unit_id,
		"damage_flashes": packed_flashes,
		"attacker_shakes": attacker_shakes.duplicate(true)
	}

func _apply_replay_state(frame:Dictionary) -> void:
	units.clear()
	active_stat_effects.clear()
	for record in frame.get("active_stat_effects",[]):
		if record is Dictionary: active_stat_effects.append(record.duplicate(true))
	for raw in frame.get("units",[]):
		if raw is Dictionary:
			var item:Dictionary=raw.duplicate(true)
			var cell=item.get("cell",[0,0])
			if cell is Array and cell.size()>=2: item["cell"]=Vector2i(int(cell[0]),int(cell[1]))
			units.append(item)
	var incoming:Array=frame.get("players",[])
	for side in range(mini(2,incoming.size())):
		if incoming[side] is Dictionary:
			players[side]["energy"]=float(incoming[side].get("energy",0.0))
			players[side]["name"]=str(incoming[side].get("name",players[side]["name"]))
			players[side]["player_name"]=str(incoming[side].get("player_name",players[side]["player_name"]))
			players[side]["counts"]=incoming[side].get("counts",players[side]["counts"])
			players[side]["cooldowns"]=incoming[side].get("cooldowns",players[side]["cooldowns"])
	game_over=bool(frame.get("game_over",false))
	winner=int(frame.get("winner",-1))
	next_unit_id=int(frame.get("next_unit_id",next_unit_id))
	damage_flashes.clear()
	for flash in frame.get("damage_flashes",[]):
		var item:Dictionary=flash.duplicate(true)
		var cell=item.get("cell",[0,0])
		if cell is Array and cell.size()>=2:item["cell"]=Vector2i(int(cell[0]),int(cell[1]))
		damage_flashes.append(item)
	attacker_shakes.clear()
	for shake in frame.get("attacker_shakes",[]):attacker_shakes.append(shake)
	queue_redraw()

func _tick_status_effects() -> void:
	for unit in units.duplicate():
		UnitData.tick_status_effects(unit,Callable(self,"_flash_damage_cell"),Callable(self,"_unit_died"))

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
	if replay_is_viewer:
		var labels := ["0.5×","1×","2×","4×"]
		var speeds := [0.5,1.0,2.0,4.0]
		for i in range(4):
			var r := Rect2(Vector2(808, 450 + i * 48.0), Vector2(84,42))
			_round_rect(r, Color("#477cae") if is_equal_approx(replay_speed,speeds[i]) else Color("#26364b"), 8)
			_text(labels[i], r.position + Vector2(17,27), 19, Color.WHITE)
		_text("回放", Vector2(810, 435), 18, Color("#b8d8ff"))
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
		var yy := y + float(i >> 2) * 82.0
		var rect := Rect2(x, yy, CARD_W, CARD_H)
		var key: String = str(SIDE_LOADOUTS[side][i])
		if key == "" or not UNIT_DATA.has(key):
			_round_rect(rect, Color("#101b2c"), 10)
			draw_rect(rect, side_col, false, 1.5)
			_text("空卡槽", Vector2(x + 48, yy + 42), 16, Color("#778ba5"))
			continue
		var d: Dictionary = _slot_display_data(side,key)
		var deploy_cost:=_effective_deploy_cost(side,key)
		var chosen := selected_card[side] == i
		_round_rect(rect, Color("#405b76") if chosen else Color("#1c2a3e"), 10)
		draw_rect(Rect2(x, yy, 6, CARD_H), side_col)
		_text(UnitData.format_cost(deploy_cost), Vector2(x + 12, yy + 24), 23, Color("#ffd77c"), true)
		_text("❤%d  ⚔%d  🚩%d" % [d["hp"], d["atk"], d["move"]], Vector2(x + 63, yy + 20), 15, Color("#eef4ff"), true)
		_text(str(d["name"]), Vector2(x + 12, yy + 55), 22, Color("#f1f5ff"), true)
		if _slot_has_modifier(side,key):
			_text("◆",Vector2(x+145,yy+23),12,Color("#75e5a0"),true)
		var remaining := _loadout_count(side, key) - int(players[side]["counts"][key])
		_text("×%d" % maxi(0, remaining), Vector2(x + 145, yy + 64), 15, Color("#ffffff"), true)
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
			var is_heal:=bool(flash.get("heal",false))
			var fill:=Color(0.12,0.95,0.35,0.48*ratio) if is_heal else Color(1.0,0.12,0.16,0.48*ratio)
			var edge:=Color(0.45,1.0,0.58,0.9*ratio) if is_heal else Color(1.0,0.48,0.48,0.9*ratio)
			draw_rect(_cell_rect(_screen_cell(flash_cell)).grow(-2),fill,true)
			draw_rect(_cell_rect(_screen_cell(flash_cell)).grow(-3),edge,false,2.0)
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
			# 移動與攻擊共用同一套 Vector2i 落點；敵方佔格也會顯示。
			var can_heal_ally:=_has_effect(unit,"heal")
			var reachable := _in_range(unit, logical_cell, can_heal_ally, true)
			if reachable:
				var occupant:=_unit_at(logical_cell)
				var preview_color:=Color("#70e29b") if can_heal_ally and not occupant.is_empty() and int(occupant["side"])==int(unit["side"]) else side_color
				draw_rect(_cell_rect(screen_cell).grow(-7), preview_color, false, 1.5)
func _draw_units() -> void:
	for u in units:
		var shown_cell := _screen_cell(u["cell"])
		var center := _cell_rect(shown_cell).get_center() + _unit_shake_offset(int(u["id"]))
		var d: Dictionary = _effective_unit_data(u,false)
		var col: Color = UNIT_DATA[u["type"]]["color"]
		var side_col: Color = _side_color(int(u["side"]))
		draw_circle(center + Vector2(0, 4), 29, Color(0, 0, 0, 0.28))
		draw_circle(center, 26, side_col.darkened(0.22))
		draw_circle(center, 21, side_col)
		draw_arc(center, 25, 0, TAU, 36, col, 4.0)
		_text(_glyph(u["type"]), center + Vector2(-11, 8), 24, Color("#172235"), true)
		var ratio: float = clampf(float(u["hp"]) / float(d["hp"]), 0.0, 1.0)
		var hp_rect := Rect2(center + Vector2(-24, 31), Vector2(48, 6))
		_round_rect(hp_rect, Color("#101827"), 3)
		_round_rect(Rect2(hp_rect.position, Vector2(hp_rect.size.x * ratio, 6)), Color("#70e29b"), 3)
		var marker_records:=_modifier_records_for_unit(int(u["id"]))
		if not marker_records.is_empty():
			draw_arc(center,31.5,0.0,TAU,40,Color("#f2d36b"),2.5)
			var marker_label:=str(marker_records[-1].get("label","數值修改"))
			var marker_rect:=Rect2(center+Vector2(8,-34),Vector2(48,16))
			_round_rect(marker_rect,Color("#5a4b25"),5)
			_text(marker_label,marker_rect.position+Vector2(4,12),9,Color("#fff0b5"),true)
func _draw_game_over() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.02, 0.04, 0.08, 0.78))
	_round_rect(Rect2(145, 700, 610, 300), Color("#263a52"), 22)
	var panel_text_rect := Rect2(145, 0, 610, 300)
	draw_string(ThemeDB.fallback_font, Vector2(panel_text_rect.position.x, 790), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, panel_text_rect.size.x, 34, Color("#ffffff"))
	var result_text := ""
	var result_color := Color("#ffd36a")
	if _is_lan():
		result_text = "己方獲勝！" if winner == _local_side() else "敵方獲勝！"
		result_color = _side_color(_local_side()) if winner == _local_side() else _side_color(1 - _local_side())
	else:
		result_text = "%s 獲勝" % players[winner]["name"]
		result_color = players[winner]["color"]
	draw_string(ThemeDB.fallback_font, Vector2(panel_text_rect.position.x, 865), result_text, HORIZONTAL_ALIGNMENT_CENTER, panel_text_rect.size.x, 30, result_color)
	draw_string(ThemeDB.fallback_font, Vector2(panel_text_rect.position.x, 940), "按 ESC 返回主界面", HORIZONTAL_ALIGNMENT_CENTER, panel_text_rect.size.x, 18, Color("#c4d4e8"))

func _draw_escape_confirm() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.01, 0.02, 0.05, 0.76))
	_round_rect(Rect2(145, 560, 610, 300), Color("#263a52"), 22)
	_text("確認返回？", Vector2(345, 645), 32, Color("#ffffff"), true)
	_text("返回將視為投降，對方直接獲勝。", Vector2(245, 715), 21, Color("#ffd98a"))
	_text("再次按 ESC 或 Enter 確認 · 按 N 取消", Vector2(250, 785), 18, Color("#c4d4e8"))
func _input(event: InputEvent) -> void:
	if replay_is_viewer:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			Session.mode = "single"
			Session.active_replay = {}
			# Consume ESC before changing scenes; this node may be freed by the
			# scene transition, so never access its viewport afterwards.
			var viewport := get_viewport()
			if is_instance_valid(viewport):
				viewport.set_input_as_handled()
			get_tree().change_scene_to_file("res://scenes/main.tscn")
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var speeds := [0.5, 1.0, 2.0, 4.0]
			for i in range(4):
				var r := Rect2(Vector2(808, 450 + i * 48.0), Vector2(84, 42))
				if r.has_point(event.position):
					replay_speed = speeds[i]
					get_viewport().set_input_as_handled()
					queue_redraw()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		print("[輸入] 按鍵：%s" % OS.get_keycode_string(event.keycode))
	elif event is InputEventMouseButton and event.pressed:
		print("[輸入] 鼠標按鍵%d，位置(%d, %d)" % [event.button_index, roundi(event.position.x), roundi(event.position.y)])
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if game_over:
			if _is_lan(): multiplayer.multiplayer_peer = null
			if Session.mode == "single": Session.cheat_enabled = false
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
			var card_rect := Rect2(100.0 + float(i % 4) * 177.5, _hand_y(side) + float(i >> 2) * 82.0, CARD_W, CARD_H)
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
			if same_empty_click:
				cursor_active[side] = false
			_log("點擊空白格", side)
		else:
			_activate_cell(side, cell)
		_last_mouse_cell = cell
		_last_mouse_side = side
	else:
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
			if _has_effect(selected,"heal") and occupant["id"] != selected_unit[side] and _in_range(selected,cell,true,true):
				_attack(selected,occupant)
				selected_unit[side] = -1
			elif occupant["id"] == selected_unit[side]:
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
		pass
	queue_redraw()

func _place_unit(side: int, slot: int, cell: Vector2i) -> void:
	last_input_side = side
	var key: String = str(SIDE_LOADOUTS[side][slot])
	if key == "" or not UNIT_DATA.has(key): return
	var d: Dictionary = UNIT_DATA[key]
	if ((side == 0 and cell.y <= RIVER_ROW) or (side == 1 and cell.y >= RIVER_ROW)) and not (Session.cheat_enabled and Session.mode == "single"):
		_log("部署失敗：只能在己方半場部署")
		return
	if not _unit_at(cell).is_empty() and not (Session.cheat_enabled and Session.mode == "single"):
		_log("部署失敗：目標格已有棋子")
		return
	if players[side]["counts"][key] >= _loadout_count(side, key):
		_log("部署失敗：該兵種已達攜帶數量上限")
		return
	if players[side]["cooldowns"][key] > 0.0:
		_log("部署失敗：該兵種仍在冷卻")
		return
	var deploy_cost:=_effective_deploy_cost(side,key)
	if players[side]["energy"] < deploy_cost and not (Session.cheat_enabled and Session.mode == "single"):
		_log("部署失敗：兵力不足")
		return
	if not (Session.cheat_enabled and Session.mode == "single"):
		players[side]["energy"] -= deploy_cost
	players[side]["counts"][key] += 1
	players[side]["cooldowns"][key] = d["cool"]
	_spawn_unit(side, key, cell)
	selected_card[side] = -1
	_log("部署%s，消耗兵力%s" % [d["name"], UnitData.format_cost(deploy_cost)], side)

func _spawn_unit(side: int, key: String, cell: Vector2i) -> void:
	var d: Dictionary = UNIT_DATA[key]
	units.append({"id": next_unit_id, "side": side, "type": key, "cell": cell, "hp": d["hp"], "streak":0, "statuses":{}})
	next_unit_id += 1

func _move_unit(unit: Dictionary, target: Vector2i) -> void:
	last_input_side = int(unit["side"])
	if not _in_range(unit, target, false, false):
		_log("移動失敗：超出移動距離或不符合棋子走法")
		return
	var move_data:Dictionary=_effective_unit_data(unit,false)
	var cost: float = float(move_data["move_cost"])
	var side: int = unit["side"]
	if players[side]["energy"] < cost and not (Session.cheat_enabled and Session.mode == "single"):
		_log("移動失敗：兵力不足，需要%s" % cost)
		return
	if not (Session.cheat_enabled and Session.mode == "single"): players[side]["energy"] -= cost
	unit["cell"] = target
	unit["streak"] = 0
	_log("%s移動，消耗兵力%s" % [UNIT_DATA[unit["type"]]["name"], UnitData.format_cost(cost)])

func _attack(attacker: Dictionary, target: Dictionary) -> void:
	last_input_side=int(attacker["side"])
	var attacker_data:Dictionary=_effective_unit_data(attacker,true)
	var target_data:Dictionary=_effective_unit_data(target,false)
	var is_ally:=int(attacker["side"])==int(target["side"])
	var healing:=is_ally and UnitData.has_effect(attacker_data,"heal")
	if is_ally and not healing:return
	if not _in_range(attacker,target["cell"],healing,true):
		_log("目標不在攻擊距離、走法或橋位範圍",last_input_side);return
	var cost:=float(attacker_data["attack_cost"])
	var side:=int(attacker["side"])
	if players[side]["energy"]<cost and not (Session.cheat_enabled and Session.mode=="single"):
		_log("攻擊失敗：兵力不足，需要%s"%cost,side);return
	if not (Session.cheat_enabled and Session.mode=="single"):players[side]["energy"]-=cost
	attacker["streak"]=int(attacker.get("streak",0))+1
	if healing:
		var recovered:=UnitData.apply_heal(attacker,target,int(target_data["hp"]))
		_flash_heal_cell(target["cell"])
		_shake_attacker(int(attacker["id"]))
		_log("%s治療%s，恢復%d生命，消耗兵力%s"%[attacker_data["name"],target_data["name"],recovered,cost],side)
		queue_redraw();return
	current_attack_source_id=int(attacker["id"])
	var damage_result:Dictionary=UnitData.calculate_damage(attacker_data,target_data,int(attacker["streak"]),int(target.get("shield",0)),int(target.get("hp",0)))
	var damage:=int(damage_result["damage"])
	var actual_damage:=int(damage_result["actual_damage"])
	target["hp"]-=actual_damage
	if actual_damage>0:
		_flash_damage_cell(target["cell"]);_shake_attacker(int(attacker["id"]))
	_log("%s攻擊%s，造成%d傷害，消耗兵力%s"%[attacker_data["name"],target_data["name"],actual_damage,cost],side)
	var followed: bool = UnitData.execute_attack_effects(
		attacker,
		target,
		attacker_data,
		target_data,
		units,
		actual_damage,
		damage,
		Callable(self, "_flash_damage_cell"),
		Callable(self, "_unit_died"),
		COLS,
		ROWS,
		RIVER_ROW
	)
	# 受擊方的效果以受擊方作為施法者；之後恢復攻擊者身份，再執行攻擊方效果。
	var attack_source_id:=current_attack_source_id
	current_attack_source_id=int(target["id"])
	_apply_stat_modifier_effects("on_attacked",target,attacker)
	current_attack_source_id=attack_source_id
	if units.has(attacker) and units.has(target):
		_apply_stat_modifier_effects("on_attack",attacker,target)
	if followed:
		_log("%s發動背刺，移動至目標後方"%attacker_data["name"],side)
	if units.has(target) and int(target["hp"])<=0:_unit_died(target,side)
	if units.has(attacker) and int(attacker["hp"])<=0:_unit_died(attacker,1-side)
	current_attack_source_id=-1
	_record_replay_frame()
	queue_redraw()

func _flash_damage_cell(cell: Vector2i) -> void:
	damage_flashes.append({"cell": cell, "time": 0.26, "heal": false})

func _flash_heal_cell(cell:Vector2i)->void:
	damage_flashes.append({"cell":cell,"time":0.26,"heal":true})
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

func _effective_unit_data(unit:Dictionary,for_attack:bool=false)->Dictionary:
	var base:Dictionary=UNIT_DATA.get(str(unit.get("type","")),{})
	return UnitData.get_effective_unit_data(base,unit,active_stat_effects,for_attack)

func _effective_deploy_cost(side:int,unit_type:String)->float:
	return UnitData.get_effective_deploy_cost(float(UNIT_DATA[unit_type].get("cost",0.0)),side,unit_type,active_stat_effects)

func _modifier_records_for_unit(unit_id:int)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for record in active_stat_effects:
		if int(record.get("caster_id",-2))==unit_id or int(record.get("recipient_id",-2))==unit_id:
			result.append(record)
	return result

func _slot_has_modifier(side:int,unit_type:String)->bool:
	for record in active_stat_effects:
		if (int(record.get("deploy_side",-1))==side and str(record.get("deploy_type",""))==unit_type) or (int(record.get("recipient_side",-1))==side and str(record.get("recipient_type",""))==unit_type):
			return true
	return false

func _slot_display_data(side:int,unit_type:String)->Dictionary:
	# 卡槽顯示該兵種最近一次實際被修改的存活棋子屬性。
	for index in range(active_stat_effects.size()-1,-1,-1):
		var record:Dictionary=active_stat_effects[index]
		if int(record.get("recipient_side",-1))!=side or str(record.get("recipient_type",""))!=unit_type:
			continue
		var record_mods:Dictionary=record.get("unit_mods",{})
		if record_mods.is_empty():
			continue
		var modified_unit:=_get_unit(int(record.get("recipient_id",-1)))
		if not modified_unit.is_empty():
			return _effective_unit_data(modified_unit,true)
	return UNIT_DATA[unit_type]

func _apply_stat_modifier_effects(trigger:String,caster:Dictionary,other:Dictionary)->void:
	UnitData.execute_stat_modifier_effects(
		trigger,
		caster,
		other,
		units,
		active_stat_effects,
		Callable(self, "_unit_died"),
		Callable(self, "_flash_damage_cell"),
		Callable(self, "_shake_attacker")
	)
	queue_redraw()

func _unit_died(target: Dictionary, killer_side: int) -> void:
	if not units.has(target):
		return

	var dead_id := int(target.get("id", -1))
	var dead_type := str(target.get("type", ""))
	var dead_side := int(target.get("side", -1))
	var dead_cell: Vector2i = target.get("cell", Vector2i.ZERO)
	var is_king := bool(UNIT_DATA.get(dead_type, {}).get("is_king", false))

	# The defeated king's own side is authoritative. Do not derive the winner
	# from the damage source: poison, reflection and chained death effects can
	# carry an indirect or stale killer_side value.
	if is_king and not game_over:
		game_over = true
		winner = 1 - dead_side

	UnitData.clear_stat_modifier_effects_for_death(dead_id, units, active_stat_effects)

	for side in range(2):
		if selected_unit[side] == dead_id:
			selected_unit[side] = -1

	# Remove the unit before running its death effect. This prevents nested
	# death callbacks from seeing or processing the same already-dead unit.
	units.erase(target)

	# A death-rattle belongs to the defeated unit's side, not to the unit that
	# originally caused its death.
	UnitData.apply_death_rattle(
		target,
		dead_side,
		units,
		Callable(self, "_unit_died"),
		dead_side,
		Callable(self, "_flash_damage_cell")
	)

	if current_attack_source_id >= 0 and killer_side in [0, 1]:
		var killer := _get_unit(current_attack_source_id)
		if not killer.is_empty() and int(killer["side"]) == killer_side:
			_apply_stat_modifier_effects("on_kill", killer, target)

	if is_king:
		_log("王棋被擊敗，%s獲勝" % players[winner]["name"], winner)
		return

	if dead_side in [0, 1] and players[dead_side]["counts"].has(dead_type):
		players[dead_side]["counts"][dead_type] = maxi(
			0,
			int(players[dead_side]["counts"][dead_type]) - 1
		)

	_log("%s棋子被消滅" % UNIT_DATA.get(dead_type, {}).get("name", dead_type), killer_side)

	# Do not create new units after the match has already ended.
	# Summoning only occurs for a valid enemy killer and uses the default unit.
	if game_over or killer_side not in [0, 1] or killer_side == dead_side:
		return

	var summoned_type := UnitData.find_summon_type(killer_side, units)
	if (
		summoned_type != ""
		and UNIT_DATA.has(summoned_type)
		and not bool(UNIT_DATA[summoned_type].get("is_king", false))
		and _unit_at(dead_cell).is_empty()
	):
		if players[killer_side]["counts"].has(summoned_type):
			players[killer_side]["counts"][summoned_type] += 1
		_spawn_unit(killer_side, summoned_type, dead_cell)

func _in_range(unit: Dictionary, target: Vector2i, allow_friendly:bool=false, for_attack:bool=false) -> bool:
	var data: Dictionary = _effective_unit_data(unit,for_attack)
	var occupant := _unit_at(target)
	var occupant_side := int(occupant["side"]) if not occupant.is_empty() else -1
	if allow_friendly and not occupant.is_empty() and occupant_side==int(unit["side"]): occupant_side=-1
	var checker:=Callable(self,"_path_clear")
	if _has_effect(unit,"pierce") or _has_effect(unit,"splash"):
		checker=Callable(self,"_path_clear_for_pierce").bind(int(unit["side"]))
	return UnitData.can_move(data, unit["cell"], target, int(unit["side"]), RIVER_ROW, COLS, ROWS, occupant_side, checker)

func _path_clear_for_pierce(from: Vector2i, to: Vector2i, moves: Array, side: int) -> bool:
	var offset := to - from
	var divisor := _gcd(absi(offset.x), absi(offset.y))
	if divisor <= 1:
		return true
	var step := Vector2i(int(float(offset.x) / float(divisor)), int(float(offset.y) / float(divisor)))
	for distance in range(1, divisor):
		var intermediate_offset := step * distance
		# Only inspect cells that belong to this unit's actual movement ray.
		if not moves.has(intermediate_offset):
			return false
		var blocker := _unit_at(from + intermediate_offset)
		# Pierce passes through enemy units, but allied units still block the shot.
		if not blocker.is_empty() and int(blocker["side"]) == side:
			return false
	return true

func _path_clear(from: Vector2i, to: Vector2i, moves: Array) -> bool:
	var offset := to - from
	var ax := absi(offset.x)
	var ay := absi(offset.y)
	var divisor := _gcd(ax, ay)
	if divisor > 1:
		var step := Vector2i(int(float(offset.x) / float(divisor)), int(float(offset.y) / float(divisor)))
		for i in range(1, divisor):
			var intermediate_offset := step * i
			if moves.has(intermediate_offset) and not _unit_at(from + intermediate_offset).is_empty():
				return false
	elif maxi(ax, ay) > 1:
		# 馬步等非直線落點：若落點表中包含其「長軸第一格」，該格就是蹬腿格。
		# 沒有這個相鄰落點時便是跳躍，不檢查中間棋子；一步落點也沒有中途格。
		var leg := Vector2i(signi(offset.x), 0) if ax > ay else Vector2i(0, signi(offset.y))
		if leg != Vector2i.ZERO and moves.has(leg) and not _unit_at(from + leg).is_empty():
			return false
	return true

func _gcd(a: int, b: int) -> int:
	var x := a
	var y := b
	while y != 0:
		var remainder := x % y
		x = y
		y = remainder
	return maxi(1, x)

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
		var local_card := Rect2(100.0 + float(i % 4) * 177.5, _hand_y(1) + float(i >> 2) * 82.0, CARD_W, CARD_H)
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
		"ShieldKing": return "衛"
		"WarKing": return "暴"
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
	return {
		"units": units,
		"players": players,
		"game_over": game_over,
		"winner": winner,
		"next_unit_id": next_unit_id,
		"replay_events": replay_events,
		"cursor_active": cursor_active,
		"cursor_cell": cursor_cell,
		"selected_card": selected_card,
		"selected_unit": selected_unit,
		"loadouts": SIDE_LOADOUTS,
		"loadout_counts": SIDE_LOADOUT_COUNTS,
		"damage_flashes": damage_flashes,
		"attacker_shakes": attacker_shakes,
		"active_stat_effects": active_stat_effects,
		"king_choices": _king_choices()
	}

@rpc("authority", "unreliable")
func receive_snapshot(state: Dictionary) -> void:
	if Session.mode != "lan_client": return
	units.clear()
	active_stat_effects.clear()
	for record in state.get("active_stat_effects", []):
		if record is Dictionary: active_stat_effects.append(record)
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
	if game_over and not replay_saved and Session.mode != "lan_client":
		_save_match()
	queue_redraw()



func _send_player_name() -> void:
	if Session.mode == "lan_client" and multiplayer.multiplayer_peer != null:
		rpc_id(1, "receive_player_name", Session.player_name, Session.decks[0]["units"], Session.decks[0]["quantities"], str(Session.decks[0]["king"]))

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

func _build_replay_data() -> Dictionary:
	return {
		"version": "1.0",
		"date": Time.get_datetime_string_from_system(),
		"mode": Session.mode,
		"decks": [SIDE_LOADOUTS[0].duplicate(), SIDE_LOADOUTS[1].duplicate()],
		"deck_quantities": [SIDE_LOADOUT_COUNTS[0].duplicate(), SIDE_LOADOUT_COUNTS[1].duplicate()],
		"king_choices": _king_choices(),
		"events": replay_events.duplicate(true),
		"timeline": replay_timeline.duplicate(true),
		"winner": winner,
		"winner_name": players[winner]["name"] if winner >= 0 else "",
		"player_names": [players[0].get("player_name", ""), players[1].get("player_name", "")]
	}

func _save_match() -> void:
	if replay_saved:return
	if Session.mode=="lan_client":return
	_record_replay_frame()
	replay_saved=true
	var data:=_build_replay_data()
	Session.save_replay(data)
	if Session.mode=="lan_host" and multiplayer.multiplayer_peer!=null and multiplayer.get_peers().size()>0:
		rpc("receive_final_replay",data)

@rpc("authority","call_remote","reliable")
func receive_final_replay(data:Dictionary)->void:
	if Session.mode!="lan_client":return
	Session.save_replay(data)
	replay_saved=true

func _log(message: String, side: int = -1) -> void:
	var who := side if side >= 0 else last_input_side
	var label := "藍方" if who == 0 else "紅方"
	print("[%s] %s" % [label, message])
	replay_events.append({
		"time": snappedf(replay_clock, 0.1),
		"side": who,
		"text": message,
		"energy": [
			float(players[0].get("energy", 0)),
			float(players[1].get("energy", 0))
		] if players.size() == 2 else []
	})
	if Session.mode!="lan_client" and not replay_is_viewer: _record_replay_frame()
	if game_over: call_deferred("_save_match")

func _round_rect(rect: Rect2, color: Color, radius: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(radius))
	draw_style_box(style, rect)

func _text(value: String, pos: Vector2, size: int, color: Color, _bold: bool = false) -> void:
	draw_string(ThemeDB.fallback_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
