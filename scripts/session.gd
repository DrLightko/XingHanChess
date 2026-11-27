extends Node

var mode := "single" # single / lan_host / lan_client
const PROFILE_PATH := "user://player_data.json"
const UNIT_DATA = preload("res://scripts/unit_data.gd")
var player_name := "玩家"
var decks := [
	{"units":["Pawn","Pawn","Pawn","Knight","Rook","Bishop","Queen","Guard"],"quantities":[1,1,1,1,1,1,1,1],"king":"King"},
	{"units":["Pawn","Pawn","Knight","Knight","Rook","Bishop","Queen","Guard"],"quantities":[1,1,1,1,1,1,1,1],"king":"King"}
]
var discovered_hosts: Array[Dictionary] = []
var udp := PacketPeerUDP.new()
var udp_listener := PacketPeerUDP.new()
const DISCOVERY_PORT := 45454
const GAME_PORT := 45455

func save_decks() -> void:
	save_profile()

func save_profile() -> void:
	var replay_data: Array = []
	for path in _list_replay_paths():
		var replay = read_json_file(path)
		if replay is Dictionary:
			replay_data.append(replay)
	var file := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"version": 1, "player_name": player_name, "decks": decks, "replays": replay_data}, "\t"))
		file.flush()
		file.close()

func _parse_json_text(raw_text: String, source_path: String) -> Variant:
	if raw_text.strip_edges().is_empty():
		push_warning("[存檔] 跳過空 JSON 文件：%s" % source_path)
		return null
	var parser := JSON.new()
	var error := parser.parse(raw_text)
	if error != OK:
		push_warning("[存檔] JSON 文件無效，已跳過：%s（第 %d 行：%s）" % [source_path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data

func read_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("[存檔] 無法讀取文件：%s" % path)
		return null
	var raw_text := file.get_as_text()
	file.close()
	return _parse_json_text(raw_text, path)

func load_decks() -> void:
	if FileAccess.file_exists(PROFILE_PATH):
		var parsed = read_json_file(PROFILE_PATH)
		if parsed is Dictionary and _apply_profile(parsed): return
	# 舊版 decks.cfg 自動遷移。
	var cfg := ConfigFile.new()
	if cfg.load("user://decks.cfg") == OK:
		for i in range(2):
			var saved_units = cfg.get_value("deck_%d" % i, "units", decks[i].units)
			if not saved_units is Array: saved_units = decks[i].units.duplicate()
			while saved_units.size() < 8: saved_units.append("")
			saved_units.resize(8)
			var quantities = cfg.get_value("deck_%d" % i, "quantities", [])
			if not quantities is Array: quantities = []
			while quantities.size() < 8: quantities.append(1)
			quantities.resize(8)
			for slot in range(8):
				quantities[slot] = 0 if str(saved_units[slot]) == "" else clampi(int(quantities[slot]), 1, 99)
			decks[i] = {"units": saved_units, "quantities": quantities, "king": str(cfg.get_value("deck_%d" % i, "king", "King"))}
		player_name = str(cfg.get_value("player", "name", player_name))
	save_profile()

func _apply_profile(data: Dictionary) -> bool:
	var incoming = data.get("decks", [])
	if not incoming is Array or incoming.size() < 2: return false
	for i in range(2):
		if not incoming[i] is Dictionary: return false
		var units: Array = incoming[i].get("units", []).duplicate()
		var quantities: Array = incoming[i].get("quantities", []).duplicate()
		while units.size() < 8: units.append("")
		while quantities.size() < 8: quantities.append(1)
		units.resize(8); quantities.resize(8)
		var known_units := UNIT_DATA.get_all_units()
		for slot in range(8):
			var key := str(units[slot])
			if key == "" or not known_units.has(key) or bool(known_units[key].get("is_king", false)):
				units[slot] = ""
				quantities[slot] = 0
			else:
				quantities[slot] = clampi(int(quantities[slot]), 1, 99)
		var king_key := str(incoming[i].get("king", "King"))
		if not UNIT_DATA.get_king_keys().has(king_key): king_key = "King"
		decks[i] = {"units": units, "quantities": quantities, "king": king_key}
	player_name = str(data.get("player_name", "玩家"))
	return true

func export_profile(path: String) -> bool:
	save_profile()
	var source := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if source == null: return false
	var contents := source.get_as_text()
	source.close()
	var target := FileAccess.open(path, FileAccess.WRITE)
	if target == null: return false
	target.store_string(contents)
	target.flush()
	var write_error := target.get_error()
	target.close()
	return write_error == OK

func import_profile(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var raw_text := file.get_as_text()
	file.close()
	var parsed = _parse_json_text(raw_text, path)
	if not parsed is Dictionary or not _apply_profile(parsed): return false
	# 導入視為完整還原：舊回放清空，再按配置檔內容重建。
	for old_path in _list_replay_paths():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
	var imported_replays = parsed.get("replays", [])
	if imported_replays is Array and not imported_replays.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://replays"))
		for replay in imported_replays:
			if replay is Dictionary:
				var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
				var replay_file := FileAccess.open("user://replays/import_" + stamp + "_" + str(randi() % 100000) + ".json", FileAccess.WRITE)
				if replay_file: replay_file.store_string(JSON.stringify(replay, "\t"))
	save_profile()
	return true

func save_replay(data: Dictionary) -> String:
	var dir := "user://replays"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
	var path := dir + "/match_" + stamp + "_" + str(randi() % 10000) + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("[回放] 無法建立回放文件：%s" % path)
		return ""
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		push_warning("[回放] 寫入回放失敗：%s（錯誤 %s）" % [path, write_error])
		return ""
	save_profile()
	return path

func _list_replay_paths() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("user://replays")
	if dir:
		dir.list_dir_begin()
		var file_name := dir.get_next()
		while file_name != "":
			if file_name.ends_with(".json"): out.append("user://replays/" + file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
	out.sort(); out.reverse()
	return out

func list_replays() -> Array[String]:
	return _list_replay_paths()

func delete_replay(path: String) -> bool:
	if not path.begins_with("user://replays/"): return false
	var result := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	save_profile()
	return result == OK
