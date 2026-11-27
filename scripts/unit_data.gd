extends RefCounted
class_name RiverUnitData

# 所有棋子（包含王棋）只在此字典聲明一次。
# 每個棋子自帶數值、pattern 移動路徑、傷害屬性與 effects 效果參數。
# effects 為字典：鍵是效果 ID，值是該棋子自己的效果設定與說明。
const UNIT_DATA := {
	"Pawn": {"name":"步兵", "cost":2, "hp":5, "atk":2, "move":1, "move_cost":1, "attack_cost":1, "space":50, "cool":1.2, "color":Color("#78c6ff"), "pattern":"pawn", "pattern_desc":"向前移動一格；攻擊時斜向前一格", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Knight": {"name":"騎士", "cost":4, "hp":7, "atk":3, "move":2, "move_cost":2, "attack_cost":2, "space":100, "cool":3.0, "color":Color("#f2c46d"), "pattern":"knight", "pattern_desc":"馬步：橫二縱一或橫一縱二", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Rook": {"name":"戰車", "cost":4, "hp":8, "atk":3, "move":2, "move_cost":2, "attack_cost":2, "space":100, "cool":3.5, "color":Color("#8de0bd"), "pattern":"rook", "pattern_desc":"直線移動，不能穿過棋子", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Bishop": {"name":"主教", "cost":4, "hp":5, "atk":3, "move":2, "move_cost":2, "attack_cost":2, "space":100, "cool":3.5, "color":Color("#c4a2ff"), "pattern":"bishop", "pattern_desc":"斜線移動，不能穿過棋子", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Queen": {"name":"皇后", "cost":8, "hp":9, "atk":4, "move":3, "move_cost":3, "attack_cost":3, "space":200, "cool":7.0, "color":Color("#ff91b5"), "pattern":"queen", "pattern_desc":"直線及斜線移動，不能穿過棋子", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Guard": {"name":"重衛", "cost":8, "hp":9, "atk":2, "move":1, "move_cost":1, "attack_cost":2, "space":200, "cool":7.0, "color":Color("#d2d8e2"), "pattern":"king", "pattern_desc":"周圍八格移動", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"King": {"name":"普通王", "cost":0, "hp":9, "atk":2, "move":1, "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#ffd36a"), "pattern":"king", "pattern_desc":"周圍八格移動；不可越過河道", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}, "is_king":true},
	"ShieldBearer": {"name":"盾衛", "cost":3, "hp":8, "atk":1, "move":1, "move_cost":1, "attack_cost":1, "space":100, "cool":2.0, "color":Color("#8bb9d9"), "pattern":"pawn", "pattern_desc":"向前移動一格；攻擊時斜向前一格", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "resistances":{"physical":0.15}, "effects":{"shield":{"description":"護盾：減少受到的傷害", "value":1}}},
	"Medic": {"name":"療癒師", "cost":4, "hp":5, "atk":1, "move":1, "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#9de6b2"), "pattern":"bishop", "pattern_desc":"斜線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"holy", "damage_name":"聖光", "effects":{"heal":{"description":"治療：回復附近友軍", "value":2, "radius":1}}},
	"Leech": {"name":"血噬者", "cost":4, "hp":6, "atk":2, "move":1, "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#c45f83"), "pattern":"pawn", "pattern_desc":"向前移動一格；攻擊時斜向前一格", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"lifesteal":{"description":"吸血：按造成傷害回復自身", "ratio":0.5}}},
	"VenomArcher": {"name":"毒弩手", "cost":4, "hp":4, "atk":2, "move":2, "move_cost":1, "attack_cost":2, "space":100, "cool":3.0, "color":Color("#9cc86e"), "pattern":"bishop", "pattern_desc":"斜線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"poison", "damage_name":"毒素", "effects":{"poison":{"description":"中毒：持續造成傷害", "damage":1, "turns":2}}},
	"Piercer": {"name":"穿甲兵", "cost":5, "hp":6, "atk":2, "move":2, "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#d3b477"), "pattern":"rook", "pattern_desc":"直線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"pierce":{"description":"穿透：攻擊直線上的額外目標", "targets":2}, "knockback":{"description":"擊退：將目標向後推一格", "distance":1}}},
	"FrostMage": {"name":"霜法師", "cost":5, "hp":4, "atk":2, "move":2, "move_cost":1, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#8ee5ef"), "pattern":"bishop", "pattern_desc":"斜線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"frost", "damage_name":"寒冰", "effects":{"freeze":{"description":"凍結：目標跳過下一次行動", "turns":1}, "area":{"description":"範圍傷：對周圍敵軍造成傷害", "radius":1, "ratio":0.5}}},
	"Summoner": {"name":"召喚師", "cost":5, "hp":5, "atk":1, "move":1, "move_cost":1, "attack_cost":2, "space":150, "cool":4.0, "color":Color("#b99ae8"), "pattern":"queen", "pattern_desc":"直線及斜線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"summon":{"description":"召喚：擊敗敵人後召喚援軍", "unit":"Pawn"}}},
	"Infernal": {"name":"地獄使者", "cost":6, "hp":7, "atk":2, "move":1, "move_cost":1, "attack_cost":2, "space":150, "cool":5.0, "color":Color("#e68a55"), "pattern":"rook", "pattern_desc":"直線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"fire", "damage_name":"火焰", "effects":{"hell":{"description":"地獄：連續攻擊傷害遞增", "step":1, "max_bonus":3}, "splash":{"description":"濺射：對主目標周圍造成傷害", "radius":1, "ratio":0.5}}},
	"Bomber": {"name":"爆裂兵", "cost":5, "hp":4, "atk":3, "move":1, "move_cost":1, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#e1a06b"), "pattern":"pawn", "pattern_desc":"向前移動一格；攻擊時斜向前一格", "attack_type":"effects", "damage_type":"fire", "damage_name":"火焰", "effects":{"area":{"description":"範圍傷：對周圍敵軍造成傷害", "radius":1, "ratio":0.5}, "death_rattle":{"description":"亡語：死亡時對周圍敵軍造成傷害", "radius":1, "damage":2}}},
	"Phantom": {"name":"幻影", "cost":6, "hp":4, "atk":2, "move":2, "move_cost":2, "attack_cost":2, "space":100, "cool":5.0, "color":Color("#b4a6d9"), "pattern":"knight", "pattern_desc":"馬步：橫二縱一或橫一縱二", "attack_type":"effects", "damage_type":"arcane", "damage_name":"奧術", "effects":{"invisible":{"description":"隱形：未顯形前不能被指定攻擊", "untargetable":true}}},
	"Reflector": {"name":"鏡盾兵", "cost":5, "hp":8, "atk":1, "move":1, "move_cost":1, "attack_cost":1, "space":150, "cool":4.0, "color":Color("#a5c7d8"), "pattern":"rook", "pattern_desc":"直線移動，不能穿過棋子", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "resistances":{"physical":0.2}, "effects":{"shield":{"description":"護盾：減少受到的傷害", "value":1}, "reflect":{"description":"反彈：反射部分受到的傷害", "ratio":0.5}}},
	"SkyLancer": {"name":"翔空槍兵", "cost":6, "hp":6, "atk":3, "move":2, "move_cost":2, "attack_cost":2, "space":150, "cool":5.0, "color":Color("#91c9e8"), "pattern":"knight", "pattern_desc":"馬步：橫二縱一或橫一縱二", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"pierce":{"description":"穿透：攻擊直線上的額外目標", "targets":2}}},
	"RiverWalker": {"name":"水行者", "cost":4, "hp":6, "atk":2, "move":2, "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#72c9c8"), "pattern":"pawn", "pattern_desc":"向前移動一格；攻擊時斜向前一格", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Blinker": {"name":"閃躍者", "cost":5, "hp":5, "atk":2, "move":3, "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#b9a4ed"), "pattern":"king", "pattern_desc":"周圍八格移動", "attack_type":"normal", "damage_type":"physical", "damage_name":"物理", "effects":{}},
	"Assassin": {"name":"刺客", "cost":5, "hp":5, "atk":3, "move":1, "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#b38bd9"), "pattern":"bishop", "pattern_desc":"斜向移動及攻擊；成功攻擊後可沿攻擊方向突進至目標後方", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"assassin_follow":{"description":"背刺：攻擊後移動到敵方棋子後方的空格", "distance":1}}},
	"FortressKing": {"name":"壁壘王", "cost":0, "hp":12, "atk":1, "move":1, "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#a8c4d8"), "pattern":"king", "pattern_desc":"周圍八格移動；不可越過河道", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"shield":{"description":"護盾：減少受到的傷害", "value":1}}, "is_king":true},
	"WarKing": {"name":"戰王", "cost":0, "hp":8, "atk":3, "move":1, "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#e68b6b"), "pattern":"king", "pattern_desc":"周圍八格移動；不可越過河道", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"hell":{"description":"地獄：連續攻擊傷害遞增", "step":1, "max_bonus":3}}, "is_king":true},
	"HealerKing": {"name":"聖療王", "cost":0, "hp":9, "atk":1, "move":1, "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#9cdaa9"), "pattern":"king", "pattern_desc":"周圍八格移動；不可越過河道", "attack_type":"effects", "damage_type":"physical", "damage_name":"物理", "effects":{"heal":{"description":"治療：回復附近友軍", "value":2, "radius":1}}, "is_king":true},
	"PhantomKing": {"name":"幻影王", "cost":0, "hp":7, "atk":2, "move":2, "move_cost":2, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#b8a8e8"), "pattern":"king", "pattern_desc":"周圍八格移動；不可越過河道", "attack_type":"effects", "damage_type":"arcane", "damage_name":"奧術", "effects":{"invisible":{"description":"隱形：未顯形前不能被指定攻擊", "untargetable":true}}, "is_king":true}
}


static func get_all_units() -> Dictionary:
	return UNIT_DATA.duplicate(true)

static func get_king_keys() -> Array:
	var result: Array = []
	for key in UNIT_DATA:
		if bool(UNIT_DATA[key].get("is_king", false)):
			result.append(key)
	return result

static func get_attack_type(data: Dictionary) -> String:
	return str(data.get("attack_type", "effects" if not data.get("effects", {}).is_empty() else "normal"))

static func get_effect(data: Dictionary, effect_name: String) -> Dictionary:
	var effects = data.get("effects", {})
	if effects is Dictionary:
		var effect = effects.get(effect_name, {})
		return effect if effect is Dictionary else {}
	return {}

static func can_move(data: Dictionary, from: Vector2i, target: Vector2i, side: int, river_row: int, cols: int, rows: int, allow_occupied: bool, occupant_side: int, path_clear: Callable) -> bool:
	if target.x < 0 or target.x >= cols or target.y < 0 or target.y >= rows or target.y == river_row:
		return false
	if bool(data.get("is_king", false)) and ((from.y < river_row) != (target.y < river_row)):
		return false
	if occupant_side != -1 and (not allow_occupied or occupant_side == side):
		return false
	var dx := target.x - from.x
	var dy := target.y - from.y
	if dx == 0 and dy == 0:
		return false
	var limit := int(data.get("move", 1))
	match str(data.get("pattern")):
		"knight":
			return (absi(dx) == 2 and absi(dy) == 1) or (absi(dx) == 1 and absi(dy) == 2)
		"pawn":
			var forward := -1 if side == 0 else 1
			return (absi(dx) == 1 and dy == forward) if allow_occupied else (dx == 0 and dy == forward)
		"rook":
			return (dx == 0 or dy == 0) and absi(dx) + absi(dy) <= limit and path_clear.call(from, target)
		"bishop":
			return absi(dx) == absi(dy) and absi(dx) <= limit and path_clear.call(from, target)
		"queen":
			return (dx == 0 or dy == 0 or absi(dx) == absi(dy)) and maxi(absi(dx), absi(dy)) <= limit and path_clear.call(from, target)
		_:
			return maxi(absi(dx), absi(dy)) <= limit

static func calculate_damage(attacker_data: Dictionary, target_data: Dictionary, streak: int, has_hell: bool, target_shield: int, target_has_shield: bool) -> Dictionary:
	var damage_type := str(attacker_data.get("damage_type", "physical"))
	var resistance := clampf(float(target_data.get("resistances", {}).get(damage_type, 0.0)), 0.0, 1.0)
	var damage := int(floor(float(attacker_data.get("atk", 0)) * (1.0 - resistance)))
	if damage_type == "true":
		damage = int(attacker_data.get("atk", 0))
	if get_attack_type(attacker_data) == "effects" and has_hell:
		damage += mini(streak - 1, int(get_effect(attacker_data, "hell").get("max_bonus", 3)))
	var shield := 0 if damage_type == "true" else target_shield
	if damage_type != "true" and target_has_shield:
		shield += int(get_effect(target_data, "shield").get("value", 1))
	return {"damage": damage, "actual_damage": maxi(0, damage - shield)}
