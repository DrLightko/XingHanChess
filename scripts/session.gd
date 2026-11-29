extends Node

var mode := "single" # single / lan_host / lan_client / replay
const PROFILE_PATH := "user://player_data.json"
const UNIT_DATA = preload("res://scripts/unit_data.gd")
var player_name := "玩家"
var decks := [
	{"units":["Pawn","Pawn","Knight","Knight","Rook","Bishop","Queen","Guard"],"quantities":[1,1,1,1,1,1,1,1],"king":"King"},
	{"units":["Pawn","Pawn","Knight","Knight","Rook","Bishop","Queen","Guard"],"quantities":[1,1,1,1,1,1,1,1],"king":"King"}
]
var replays: Array[Dictionary] = []
var active_replay: Dictionary = {}
var cheat_enabled := false
var discovered_hosts: Array[Dictionary] = []
var udp := PacketPeerUDP.new()
var udp_listener := PacketPeerUDP.new()
const DISCOVERY_PORT := 45454
const GAME_PORT := 45455

func save_decks() -> void:
	save_profile()

func save_profile() -> bool:
	var payload := {
		"version": 2,
		"player_name": player_name,
		"decks": decks,
		"replays": replays
	}
	# Use a real tab character for readable, standards-compliant JSON.
	var serialized := JSON.stringify(payload, "\t")
	var final_path := ProjectSettings.globalize_path(PROFILE_PATH)
	var temp_path := final_path + ".tmp"
	var backup_path := final_path + ".bak"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("[存檔] 無法建立暫存檔：%s" % FileAccess.get_open_error())
		return false
	file.store_string(serialized)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		push_error("[存檔] 寫入 player_data.json 失敗：%s" % error_string(write_error))
		return false

	# Replace atomically where possible. Keep the old file until the new one
	# has been moved into place, so an interrupted write cannot erase player data.
	var had_original := FileAccess.file_exists(final_path)
	if had_original:
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		var backup_error := DirAccess.rename_absolute(final_path, backup_path)
		if backup_error != OK:
			DirAccess.remove_absolute(temp_path)
			push_error("[存檔] 無法保護舊存檔：%s" % error_string(backup_error))
			return false

	var replace_error := DirAccess.rename_absolute(temp_path, final_path)
	if replace_error != OK:
		if had_original:
			DirAccess.rename_absolute(backup_path, final_path)
		DirAccess.remove_absolute(temp_path)
		push_error("[存檔] 無法更新 player_data.json：%s" % error_string(replace_error))
		return false
	if had_original and FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	return true

func _parse_json_text(raw_text: String, source_path: String) -> Variant:
	if raw_text.strip_edges().is_empty():
		return null
	var parser := JSON.new()
	var parse_error := parser.parse(raw_text)
	if parse_error != OK:
		var repaired_text := raw_text.replace("\\t", "\t")
		if repaired_text != raw_text:
			parser = JSON.new()
			parse_error = parser.parse(repaired_text)
	if parse_error != OK:
		push_warning("[存檔] JSON 無效：%s，第 %d 行：%s；原檔不會被自動覆蓋。" % [source_path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data

func read_json_file(path:String)->Variant:
	if not FileAccess.file_exists(path): return null
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null: return null
	var raw:=f.get_as_text()
	f.close()
	return _parse_json_text(raw,path)

func load_decks() -> void:
	if not FileAccess.file_exists(PROFILE_PATH):
		save_profile()
		return
	var parsed = read_json_file(PROFILE_PATH)
	if parsed is Dictionary:
		if _apply_profile(parsed):
			# Normalize legacy formatting and missing optional fields once loaded.
			save_profile()
	else:
		# Do not replace a file that could not be parsed: that could destroy
		# the user's only copy of their decks and match history.
		push_warning("[存檔] 玩家資料未能讀取，已保留原檔；請檢查 player_data.json。")

func _apply_profile(data: Dictionary) -> bool:
	var incoming: Variant = data.get("decks", [])
	if incoming is Array:
		for i in range(mini(2, incoming.size())):
			if not incoming[i] is Dictionary:
				continue
			var raw_units: Variant = incoming[i].get("units", [])
			var raw_quantities: Variant = incoming[i].get("quantities", [])
			var units: Array = raw_units.duplicate() if raw_units is Array else []
			var quantities: Array = raw_quantities.duplicate() if raw_quantities is Array else []
			while units.size() < 8:
				units.append("")
			while quantities.size() < 8:
				quantities.append(1)
			units.resize(8)
			quantities.resize(8)
			var known: Dictionary = UNIT_DATA.get_all_units()
			for slot in range(8):
				var key := str(units[slot])
				if key.is_empty() or not known.has(key) or bool(known[key].get("is_king", false)):
					units[slot] = ""
					quantities[slot] = 0
				else:
					quantities[slot] = clampi(int(quantities[slot]), 1, 99)
			var king := str(incoming[i].get("king", "King"))
			if not UNIT_DATA.get_king_keys().has(king):
				king = "King"
			decks[i] = {"units": units, "quantities": quantities, "king": king}
	player_name = str(data.get("player_name", player_name))
	replays.clear()
	var incoming_replays: Variant = data.get("replays", [])
	if incoming_replays is Array:
		for index in range(incoming_replays.size()):
			var item: Variant = incoming_replays[index]
			if item is Dictionary:
				var replay: Dictionary = item.duplicate(true)
				if not replay.has("id"):
					replay["id"] = "legacy_%d_%d" % [index, randi()]
				replays.append(replay)
	return true

func export_profile(path:String)->bool:
	if not save_profile():
		push_warning("[存檔] 玩家資料寫入失敗，取消導出以避免輸出舊資料。")
		return false
	var src:=FileAccess.open(PROFILE_PATH,FileAccess.READ)
	if src==null: return false
	var contents:=src.get_as_text(); src.close()
	var dst:=FileAccess.open(path,FileAccess.WRITE)
	if dst==null: return false
	dst.store_string(contents); dst.flush()
	var err:=dst.get_error(); dst.close()
	return err==OK

func import_profile(path: String) -> bool:
	var parsed: Variant = read_json_file(path)
	if not parsed is Dictionary:
		return false

	# Keep the current in-memory profile if the imported data cannot be saved.
	var previous_decks: Array = decks.duplicate(true)
	var previous_name := player_name
	var previous_replays: Array[Dictionary] = replays.duplicate(true)

	if not _apply_profile(parsed):
		return false
	if save_profile():
		return true

	decks = previous_decks
	player_name = previous_name
	replays = previous_replays
	return false

func save_replay(data:Dictionary)->String:
	var entry:=data.duplicate(true)
	entry["id"]=str(Time.get_unix_time_from_system())+"_"+str(randi())
	replays.push_front(entry)
	save_profile()
	return str(entry["id"])

func list_replays()->Array[String]:
	var out:Array[String]=[]
	for replay in replays: out.append(str(replay.get("id","")))
	return out

func get_replay(replay_id:String)->Dictionary:
	for replay in replays:
		if str(replay.get("id",""))==replay_id: return replay.duplicate(true)
	return {}

func delete_replay(replay_id:String)->bool:
	for i in range(replays.size()):
		if str(replays[i].get("id",""))==replay_id:
			replays.remove_at(i)
			save_profile()
			return true
	return false
