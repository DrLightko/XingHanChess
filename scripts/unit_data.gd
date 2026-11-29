extends RefCounted



const EFFECT_DATA := {
	"shield":{"description":"護盾：減少受到的傷害","value":1},
	"hell":{"description":"地獄：連續攻擊傷害遞增","step":1,"max_bonus":3},
	"heal":{"description":"治療：選擇友軍攻擊以恢復生命","value":2},
	"lifesteal":{"description":"吸血：按實際傷害比例恢復自身","ratio":0.5},
	"poison":{"description":"中毒：持續造成傷害","damage":1,"turns":2},
	"pierce":{"description":"穿透：攻擊線上的敵軍均受傷害","targets":99},
	"knockback":{"description":"擊退：每三次攻擊觸發","distance":1,"every":3},
	"area":{"description":"範圍傷害：對目標周圍敵軍造成傷害","ratio":0.5,"radius":1},
	"splash":{"description":"路徑濺射：距離越遠傷害越低","ratio":0.5},
	"summon":{"description":"召喚：擊敗敵人後召喚援軍","unit":"Pawn"},
	"death_rattle":{"description":"亡語：死亡時對周圍敵軍造成傷害","radius":1,"damage":2},
	"reflect":{"description":"反彈：每三次受擊反射傷害","ratio":0.5,"every":3},
	"assassin_follow":{"description":"背刺：攻擊後移動到目標後方","distance":1},
	"percent_damage":{"description":"百分比傷害：基礎1點並造成目標生命百分比傷害","ratio":0.1,"base":1},
	"modifier_wound":{"trigger":"on_attack","recipient":"target","hp_loss":1,"mods":{},"label":"裂傷","link_to_other":true,"description":"攻擊敵人後額外造成1點傷害"},
	"modifier_attack_tax":{"trigger":"on_attacked","recipient":"attacker","mods":{"attack_cost":1},"label":"反制","link_to_other":true,"description":"被攻擊後提高攻擊者的攻擊費用"},
	"modifier_kill_discount":{"trigger":"on_kill","recipient":"self","deploy_cost_delta":-1.0,"mods":{},"label":"獵獲折扣","link_to_other":false,"description":"擊殺敵人後降低同兵種再次部署費用"},
	"modifier_self_fury":{"trigger":"on_attack","recipient":"self","mods":{"atk":1},"label":"戰意","link_to_other":true,"description":"攻擊後提高自身傷害"},
	"modifier_move_cost_tax":{"trigger":"on_attack","recipient":"target","mods":{"move_cost":1},"label":"遲滯","link_to_other":true,"description":"攻擊後提高目標移動費用"},
	"modifier_damage_suppress":{"trigger":"on_attacked","recipient":"attacker","mods":{"atk":-1},"label":"壓制","link_to_other":true,"description":"被攻擊後降低攻擊者傷害"},
	"modifier_range_seal":{"trigger":"on_attack","recipient":"target","mods":{"attack_range":-1},"label":"封距","link_to_other":true,"description":"攻擊後降低目標攻擊距離"},
	"modifier_vitality":{"trigger":"on_attack","recipient":"self","mods":{"hp":1},"label":"生命強化","link_to_other":true,"description":"攻擊後提高自身生命上限及當前生命"},
	"modifier_deploy_tax":{"trigger":"on_attack","recipient":"target","deploy_cost_delta":1.0,"mods":{},"label":"徵稅","link_to_other":true,"description":"攻擊後提高敵方同兵種再次部署費用"}
}

const UNIT_DATA := {
	"King": {"name":"国王", "cost":0, "hp":9, "atk":3, "move":1, "moves":[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)], "move_cost":1, "attack_cost":2, "space":0, "cool":0.0, "color":Color("#ffd36a"), "damage_type":"physical", "damage_name":"物理", "effects":[], "is_king":true},
	"ShieldKing": {"name":"衛王", "cost":0, "hp":7, "atk":2, "move":1, "moves":[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)], "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#a8c4d8"), "damage_type":"physical", "damage_name":"物理", "effects":["shield"], "is_king":true},
	"WarKing": {"name":"暴君", "cost":0, "hp":8, "atk":5, "move":1, "moves":[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)], "move_cost":2, "attack_cost":3, "space":0, "cool":0.0, "color":Color("#e68b6b"), "damage_type":"physical", "damage_name":"物理", "effects":["hell"], "is_king":true},
	"HealerKing": {"name":"聖療王", "cost":0, "hp":9, "atk":1, "move":1, "moves":[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)], "move_cost":1, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#9cdaa9"), "damage_type":"physical", "damage_name":"物理", "effects":["heal"], "is_king":true},
	"PhantomKing": {"name":"幻影王", "cost":0, "hp":7, "atk":2, "move":2, "moves":[Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, -1), Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(-2, 1), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(-2, 2), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)], "move_cost":2, "attack_cost":1, "space":0, "cool":0.0, "color":Color("#b8a8e8"), "damage_type":"arcane", "damage_name":"奧術", "effects":["modifier_attack_tax"], "is_king":true},
	"Pawn": {"name":"步兵", "cost":2, "hp":5, "atk":2, "move":1, "moves":[Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], "move_cost":1, "attack_cost":1, "space":50, "cool":1.2, "color":Color("#78c6ff"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"Knight": {"name":"騎士", "cost":4, "hp":7, "atk":3, "move":2, "moves":[Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2)], "move_cost":2, "attack_cost":2, "space":100, "cool":3.0, "color":Color("#f2c46d"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"Rook": {"name":"戰車", "cost":4, "hp":8, "atk":3, "move":2, "moves":[Vector2i(1, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(-2, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, -1), Vector2i(0, -2)], "move_cost":2, "attack_cost":2, "space":100, "cool":3.5, "color":Color("#8de0bd"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"Bishop": {"name":"主教", "cost":4, "hp":5, "atk":3, "move":2, "moves":[Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, -1), Vector2i(2, -2), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-1, -1), Vector2i(-2, -2)], "move_cost":2, "attack_cost":2, "space":100, "cool":3.5, "color":Color("#c4a2ff"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"Queen": {"name":"皇后", "cost":8, "hp":9, "atk":4, "move":3, "moves":[Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(-1, 0), Vector2i(-2, 0), Vector2i(-3, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, -1), Vector2i(0, -2), Vector2i(0, -3), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3), Vector2i(1, -1), Vector2i(2, -2), Vector2i(3, -3), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-3, 3), Vector2i(-1, -1), Vector2i(-2, -2), Vector2i(-3, -3)], "move_cost":3, "attack_cost":3, "space":200, "cool":7.0, "color":Color("#ff91b5"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"Guard": {"name":"重衛", "cost":8, "hp":9, "atk":2, "move":1, "moves":[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)], "move_cost":1, "attack_cost":2, "space":200, "cool":7.0, "color":Color("#d2d8e2"), "damage_type":"physical", "damage_name":"物理", "effects":[]},
	"ShieldBearer": {"name":"盾衛", "cost":3, "hp":8, "atk":1, "move":1, "moves":[Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], "move_cost":1, "attack_cost":1, "space":100, "cool":2.0, "color":Color("#8bb9d9"), "damage_type":"physical", "damage_name":"物理", "resistances":{"physical":0.15}, "effects":["shield"]},
	"Medic": {"name":"療癒師", "cost":4, "hp":5, "atk":1, "move":1, "moves":[Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)], "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#9de6b2"), "damage_type":"holy", "damage_name":"聖光", "effects":["heal"]},
	"Leech": {"name":"血噬者", "cost":4, "hp":6, "atk":2, "move":1, "moves":[Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#c45f83"), "damage_type":"physical", "damage_name":"物理", "effects":["lifesteal"]},
	"VenomArcher": {"name":"毒弩手", "cost":4, "hp":4, "atk":2, "move":2, "moves":[Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, -1), Vector2i(2, -2), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-1, -1), Vector2i(-2, -2)], "move_cost":1, "attack_cost":2, "space":100, "cool":3.0, "color":Color("#9cc86e"), "damage_type":"poison", "damage_name":"毒素", "effects":["poison","modifier_move_cost_tax"]},
	"Piercer": {"name":"穿甲兵", "cost":5, "hp":6, "atk":2, "move":2, "moves":[Vector2i(1, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(-2, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, -1), Vector2i(0, -2)], "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#d3b477"), "damage_type":"physical", "damage_name":"物理", "effects":["pierce", "knockback"]},
	"FrostMage": {"name":"霜法師", "cost":5, "hp":4, "atk":2, "move":2, "moves":[Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, -1), Vector2i(2, -2), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-1, -1), Vector2i(-2, -2)], "move_cost":1, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#8ee5ef"), "damage_type":"frost", "damage_name":"寒冰", "effects":["area","modifier_range_seal"]},
	"Summoner": {"name":"召喚師", "cost":5, "hp":5, "atk":1, "move":1, "moves":[Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)], "move_cost":1, "attack_cost":2, "space":150, "cool":4.0, "color":Color("#b99ae8"), "damage_type":"physical", "damage_name":"物理", "effects":["summon"]},
	"Infernal": {"name":"地獄使者", "cost":6, "hp":7, "atk":2, "move":1, "moves":[Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)], "move_cost":1, "attack_cost":2, "space":150, "cool":5.0, "color":Color("#e68a55"), "damage_type":"fire", "damage_name":"火焰", "effects":["hell", "splash"]},
	"Bomber": {"name":"爆裂兵", "cost":5, "hp":4, "atk":3, "move":1, "moves":[Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], "move_cost":1, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#e1a06b"), "damage_type":"fire", "damage_name":"火焰", "effects":["area", "death_rattle"]},
	"Phantom": {"name":"幻影", "cost":6, "hp":4, "atk":2, "move":2, "moves":[Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2)], "move_cost":2, "attack_cost":2, "space":100, "cool":5.0, "color":Color("#b4a6d9"), "damage_type":"arcane", "damage_name":"奧術", "effects":["modifier_wound"]},
	"Reflector": {"name":"鏡盾兵", "cost":5, "hp":8, "atk":1, "move":1, "moves":[Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)], "move_cost":1, "attack_cost":1, "space":150, "cool":4.0, "color":Color("#a5c7d8"), "damage_type":"physical", "damage_name":"物理", "resistances":{"physical":0.2}, "effects":["shield", "reflect", "modifier_damage_suppress"]},
	"SkyLancer": {"name":"翔空槍兵", "cost":6, "hp":6, "atk":3, "move":2, "moves":[Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2)], "move_cost":2, "attack_cost":2, "space":150, "cool":5.0, "color":Color("#91c9e8"), "damage_type":"physical", "damage_name":"物理", "effects":["pierce"]},
	"RiverWalker": {"name":"水行者", "cost":4, "hp":6, "atk":2, "move":2, "moves":[Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], "move_cost":1, "attack_cost":1, "space":100, "cool":3.0, "color":Color("#72c9c8"), "damage_type":"physical", "damage_name":"物理", "effects":["modifier_kill_discount"]},
	"Blinker": {"name":"閃躍者", "cost":5, "hp":5, "atk":2, "move":3, "moves":[Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-1, -3), Vector2i(0, -3), Vector2i(1, -3), Vector2i(2, -3), Vector2i(3, -3), Vector2i(-3, -2), Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2), Vector2i(3, -2), Vector2i(-3, -1), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, -1), Vector2i(3, -1), Vector2i(-3, 0), Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(-3, 1), Vector2i(-2, 1), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(-3, 2), Vector2i(-2, 2), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(-3, 3), Vector2i(-2, 3), Vector2i(-1, 3), Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)], "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#b9a4ed"), "damage_type":"physical", "damage_name":"物理", "effects":["modifier_self_fury","modifier_vitality"]},
	"Assassin": {"name":"刺客", "cost":5, "hp":5, "atk":3, "move":1, "moves":[Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)], "move_cost":2, "attack_cost":2, "space":100, "cool":4.0, "color":Color("#b38bd9"), "damage_type":"physical", "damage_name":"物理", "effects":["assassin_follow","modifier_deploy_tax"]},
	"Test": {"name":"测试兵种", "cost":1, "hp":5, "atk":3, "move":2, "moves":[Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, -1), Vector2i(2, -2), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-1, -1), Vector2i(-2, -2)], "move_cost":1, "attack_cost":1, "space":100, "cool":1.0, "color":Color("ffffffff"), "damage_type":"physical", "damage_name":"物理", "effects":["modifier_kill_discount"]},
	"Example": {"name":"1费兵种", "cost":1, "hp":9, "atk":1, "move":1, "moves":[Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, -1), Vector2i(2, -2), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(-1, -1), Vector2i(-2, -2)], "move_cost":1, "attack_cost":1, "space":100, "cool":1.0, "color":Color("000000ff"), "damage_type":"physical", "damage_name":"物理", "effects":[]}
}


static func get_all_units() -> Dictionary:
	return UNIT_DATA.duplicate(true)

static func get_king_keys() -> Array:
	var result: Array = []
	for key in UNIT_DATA:
		if bool(UNIT_DATA[key].get("is_king", false)):
			result.append(key)
	return result

static func has_effect(data:Dictionary,effect_name:String)->bool:
	var effects=data.get("effects",[])
	if not EFFECT_DATA.has(effect_name) or not (effects is Array and effects.has(effect_name)):
		return false
	var definition:Dictionary=EFFECT_DATA.get(effect_name,{})
	return not bool(definition.get("master",false))

static func get_effect(data:Dictionary,effect_name:String)->Dictionary:
	if not has_effect(data,effect_name): return {}
	return EFFECT_DATA.get(effect_name,{}).duplicate(true)

static func resolve_stat_modifier_effects(trigger: String, caster: Dictionary, other: Dictionary) -> Array[Dictionary]:
	# Resolve only effects assigned to the event currently being processed.
	var result: Array[Dictionary] = []
	var caster_data: Dictionary = UNIT_DATA.get(str(caster.get("type", "")), {})

	for effect_name in caster_data.get("effects", []):
		var config: Dictionary = EFFECT_DATA.get(str(effect_name), {})
		if str(config.get("trigger", "")) != trigger:
			continue

		var recipient: Dictionary = {}
		match str(config.get("recipient", "self")):
			"self":
				recipient = caster
			"target", "attacker", "enemy":
				recipient = other
			_:
				recipient = caster
		if recipient.is_empty():
			continue
		var linked_id := int(other.get("id", -1)) if bool(config.get("link_to_other", true)) else -1
		result.append({
			"effect_name": str(effect_name),
			"label": str(config.get("label", "數值修改")),
			"caster_id": int(caster.get("id", -1)),
			"recipient_id": int(recipient.get("id", -1)),
			"recipient_side": int(recipient.get("side", -1)),
			"recipient_type": str(recipient.get("type", "")),
			"unit_mods": config.get("mods", {}).duplicate(true),
			"deploy_cost_delta": float(config.get("deploy_cost_delta", 0.0)),
			"deploy_side": int(recipient.get("side", -1)),
			"deploy_type": str(recipient.get("type", "")),
			"hp_loss": int(config.get("hp_loss", 0)),
			"lifetime_target_id": linked_id
		})
	return result

static func execute_stat_modifier_effects(trigger:String,caster:Dictionary,other:Dictionary,units:Array,active_effects:Array,death_cb:Callable,flash_cb:Callable,shake_cb:Callable)->void:
	# 母效果的實際執行：註冊持續修改、處理生命變化及額外傷害。
	for payload in resolve_stat_modifier_effects(trigger,caster,other):
		if not units.has(caster):
			break
		var record:Dictionary = payload.duplicate(true)
		active_effects.append(record)
		var recipient:Dictionary={}
		for candidate in units:
			if int(candidate.get("id",-1))==int(record.get("recipient_id",-2)):
				recipient=candidate
				break
		if recipient.is_empty():
			active_effects.erase(record)
			continue
		var mods:Dictionary=record.get("unit_mods",{})
		if mods.has("hp"):
			var hp_delta:=int(mods["hp"])
			var base:Dictionary=UNIT_DATA[str(recipient["type"])]
			var effective_max:=int(get_effective_unit_data(base,recipient,active_effects,false).get("hp",1))
			recipient["hp"]=clampi(int(recipient.get("hp",1))+hp_delta,0,effective_max)
		var extra_loss:=int(record.get("hp_loss",0))
		if extra_loss>0:
			recipient["hp"]=int(recipient.get("hp",0))-extra_loss
			flash_cb.call(recipient["cell"])
			shake_cb.call(int(caster.get("id",-1)))
		if units.has(recipient) and int(recipient.get("hp",0))<=0:
			death_cb.call(recipient,int(caster.get("side",0)))

static func clear_stat_modifier_effects_for_death(dead_id:int,units:Array,active_effects:Array)->void:
	# 施法者或連結目標死亡時，解除其效果並恢復仍存活目標的上限值。
	var affected_ids:Array[int]=[]
	for index in range(active_effects.size()-1,-1,-1):
		var record:Dictionary=active_effects[index]
		if int(record.get("caster_id",-2))==dead_id or int(record.get("lifetime_target_id",-2))==dead_id:
			var recipient_id:=int(record.get("recipient_id",-1))
			if recipient_id!=dead_id and not affected_ids.has(recipient_id):
				affected_ids.append(recipient_id)
			active_effects.remove_at(index)
	for recipient_id in affected_ids:
		for unit in units:
			if int(unit.get("id",-1))==recipient_id:
				var base:Dictionary=UNIT_DATA[str(unit["type"])]
				var new_max:=int(get_effective_unit_data(base,unit,active_effects,false).get("hp",1))
				unit["hp"]=mini(int(unit.get("hp",0)),new_max)
				break

static func get_effective_deploy_cost(base_cost:float,side:int,unit_type:String,active_effects:Array)->float:
	var result:=base_cost
	for record in active_effects:
		if int(record.get("deploy_side",-1))==side and str(record.get("deploy_type",""))==unit_type:
			result+=float(record.get("deploy_cost_delta",0.0))
	return maxf(0.0,result)

static func get_effective_unit_data(base_data:Dictionary,unit:Dictionary,active_effects:Array,for_attack:bool=false)->Dictionary:
	var result:Dictionary=base_data.duplicate(true)
	var mods:Dictionary={}
	var unit_id:=int(unit.get("id",-1))
	for record in active_effects:
		if int(record.get("recipient_id",-2))!=unit_id:
			continue
		var record_mods:Dictionary=record.get("unit_mods",{})
		for stat in record_mods:
			mods[stat]=float(mods.get(stat,0.0))+float(record_mods[stat])
	result["hp"]=maxi(1,int(base_data.get("hp",1))+int(mods.get("hp",0.0)))
	result["atk"]=maxi(0,int(base_data.get("atk",0))+int(mods.get("atk",0.0)))
	result["move"]=maxi(0,int(base_data.get("move",0))+int(mods.get("move",0.0)))
	result["move_cost"]=maxf(0.0,float(base_data.get("move_cost",0.0))+float(mods.get("move_cost",0.0)))
	result["attack_cost"]=maxf(0.0,float(base_data.get("attack_cost",0.0))+float(mods.get("attack_cost",0.0)))
	var range_bonus:=int(mods.get("attack_range",0.0)) if for_attack else int(mods.get("move",0.0))
	result["moves"]=_extend_move_offsets(base_data.get("moves",[]),range_bonus)
	result["attack_range"]=get_attack_range(result)
	return result

static func get_attack_range(data:Dictionary)->int:
	var max_range:=0
	for offset in data.get("moves",[]):
		max_range=maxi(max_range,maxi(absi(offset.x),absi(offset.y)))
	return max_range

static func _extend_move_offsets(base_moves:Array,bonus:int)->Array:
	var result:Array=[]
	var base_range:=0
	for raw_offset in base_moves:
		var offset:Vector2i=raw_offset
		base_range=maxi(base_range,maxi(absi(offset.x),absi(offset.y)))
	var allowed_range:=maxi(0,base_range+bonus)
	for raw_offset in base_moves:
		var offset:Vector2i=raw_offset
		if bonus<0:
			if maxi(absi(offset.x),absi(offset.y))<=allowed_range:
				result.append(offset)
		else:
			result.append(offset)
	if bonus>0:
		for raw_offset in base_moves:
			var offset:Vector2i=raw_offset
			var direction:=Vector2i(signi(offset.x),signi(offset.y))
			for extra in range(1,bonus+1):
				var extended:=offset+direction*extra
				if not result.has(extended):
					result.append(extended)
	return result

static func trigger_every(owner:Dictionary,key:String,every:int=3)->bool:
	var count:=int(owner.get(key,0))+1
	owner[key]=count
	if count>=maxi(1,every):
		owner[key]=0
		return true
	return false

static func execute_attack_effects(attacker:Dictionary,target:Dictionary,attacker_data:Dictionary,target_data:Dictionary,units:Array,actual_damage:int,base_damage:int,flash_cb:Callable,death_cb:Callable,cols:int,rows:int,river_row:int)->bool:
	if has_effect(attacker_data,"lifesteal") and actual_damage>0:
		var ratio:=float(get_effect(attacker_data,"lifesteal").get("ratio",0.5))
		attacker["hp"]=mini(int(attacker_data.get("hp",1)),int(attacker["hp"])+int(floor(actual_damage*ratio)))
	if has_effect(attacker_data,"poison"):
		var poison:=get_effect(attacker_data,"poison")
		target["statuses"]["poison"]=int(poison.get("turns",2))
		target["statuses"]["poison_damage"]=int(poison.get("damage",1))
	if has_effect(target_data,"reflect") and actual_damage>0:
		var reflect:=get_effect(target_data,"reflect")
		if trigger_every(target,"_reflect_counter",int(reflect.get("every",3))):
			var reflected:=int(floor(actual_damage*float(reflect.get("ratio",0.5))))
			attacker["hp"]-=reflected
			if reflected>0: flash_cb.call(attacker["cell"])
	if has_effect(attacker_data,"area"):
		_effect_area(target,attacker,attacker_data,units,base_damage,flash_cb,death_cb)
	if has_effect(attacker_data,"splash"):
		_effect_path_splash(attacker,target,attacker_data,units,base_damage,flash_cb,death_cb)
	if has_effect(attacker_data,"pierce"):
		_effect_pierce(attacker,target,attacker_data,units,base_damage,flash_cb,death_cb)
	if has_effect(attacker_data,"knockback"):
		var knockback_ready:=trigger_every(attacker,"_knockback_counter",int(get_effect(attacker_data,"knockback").get("every",3)))
		if knockback_ready and int(target.get("hp",0))>0:
			apply_knockback(target,attacker,units,cols,rows,river_row)
	if has_effect(attacker_data,"assassin_follow") and int(attacker.get("hp",0))>0:
		return apply_assassin_follow(attacker,target,units,cols,rows,river_row)
	return false

static func _effect_area(primary:Dictionary,source:Dictionary,data:Dictionary,units:Array,damage:int,flash_cb:Callable,death_cb:Callable)->void:
	var effect:=get_effect(data,"area")
	var radius:=int(effect.get("radius",1))
	var ratio:=float(effect.get("ratio",0.5))
	for other in units.duplicate():
		if other["side"]==source["side"] or other["id"]==primary["id"]:continue
		if maxi(absi(other["cell"].x-primary["cell"].x),absi(other["cell"].y-primary["cell"].y))<=radius:
			var amount:=int(floor(damage*ratio))
			if amount<=0:continue
			other["hp"]-=amount
			flash_cb.call(other["cell"])
			if other["hp"]<=0:death_cb.call(other,int(source["side"]))

static func _effect_path_splash(source:Dictionary,primary:Dictionary,data:Dictionary,units:Array,damage:int,flash_cb:Callable,death_cb:Callable)->void:
	var origin:Vector2i=source["cell"]
	var dest:Vector2i=primary["cell"]
	var delta:=dest-origin
	var steps:=_gcd(absi(delta.x),absi(delta.y))
	if steps<=0:return
	var dir:=Vector2i(int(float(delta.x) / float(steps)), int(float(delta.y) / float(steps)))
	var ratio:=float(get_effect(data,"splash").get("ratio",0.5))
	for other in units.duplicate():
		if other["side"]==source["side"] or other["id"]==primary["id"]:continue
		var rel:Vector2i=other["cell"]-origin
		if rel.x*dir.y!=rel.y*dir.x:continue
		var distance:=rel.x*dir.x+rel.y*dir.y
		if distance<=0:continue
		var amount:=int(floor(damage*ratio/maxf(1.0,float(distance-1))))
		if amount<=0:continue
		other["hp"]-=amount
		flash_cb.call(other["cell"])
		if other["hp"]<=0:death_cb.call(other,int(source["side"]))

static func _effect_pierce(source:Dictionary,primary:Dictionary,data:Dictionary,units:Array,damage:int,flash_cb:Callable,death_cb:Callable)->void:
	var origin:Vector2i=source["cell"]; var delta:Vector2i=primary["cell"]-origin
	var steps:=_gcd(absi(delta.x),absi(delta.y))
	if steps<=0:return
	var dir:=Vector2i(int(float(delta.x) / float(steps)), int(float(delta.y) / float(steps)))
	if absi(dir.x)>1 or absi(dir.y)>1:return
	var hits:=0; var max_hits:=int(get_effect(data,"pierce").get("targets",99))
	for distance in range(1,10):
		var cell:=origin+dir*distance
		if cell.x<0 or cell.x>=7 or cell.y<0 or cell.y>=9:break
		var other:Dictionary={}
		for candidate in units:
			if candidate["cell"]==cell:other=candidate;break
		if other.is_empty():continue
		if other["side"]==source["side"]:break
		if other["id"]!=primary["id"] and hits<max_hits:
			other["hp"]-=damage;hits+=1;flash_cb.call(cell)
			if other["hp"]<=0:death_cb.call(other,int(source["side"]))

static func _gcd(a:int,b:int)->int:
	while b!=0:
		var t:=b;b=a%b;a=t
	return maxi(1,a)

static func get_moves(data: Dictionary, side: int) -> Array:
	var result: Array = data.get("moves", []).duplicate()
	# 步兵的三個前向落點隨陣營翻轉；同一組落點同時用於移動與攻擊。
	if result.has(Vector2i(0, -1)) and result.has(Vector2i(-1, -1)) and result.has(Vector2i(1, -1)):
		for i in range(result.size()):
			var offset: Vector2i = result[i]
			result[i] = Vector2i(offset.x, -offset.y) if side == 1 else offset
	return result

static func can_move(data: Dictionary, from: Vector2i, target: Vector2i, side: int, river_row: int, cols: int, rows: int, occupant_side: int, path_clear: Callable) -> bool:
	if target.x < 0 or target.x >= cols or target.y < 0 or target.y >= rows or target.y == river_row:
		return false
	if bool(data.get("is_king", false)) and ((from.y < river_row) != (target.y < river_row)):
		return false
	if occupant_side == side:
		return false

	var offset := target - from
	if offset == Vector2i.ZERO:
		return false

	var moves := get_moves(data, side)
	if not moves.has(offset):
		return false

	# 只有「中途格本身也是這套落點中的一格」才視為有路徑、需要檢查格擋。
	# 因此馬步沒有中途落點就是跳躍；若加入 (1, 0)，就會檢查該格是否被堵。
	return path_clear.call(from, target, moves)

static func tick_status_effects(unit:Dictionary,flash_cb:Callable,death_cb:Callable)->void:
	var statuses:Dictionary=unit.get("statuses",{})
	if int(statuses.get("poison",0))>0:
		unit["hp"]-=int(statuses.get("poison_damage",1))
		flash_cb.call(unit["cell"])
		statuses["poison"]=int(statuses["poison"])-1
		if int(unit["hp"])<=0:
			death_cb.call(unit,1-int(unit["side"]))
	unit["statuses"]=statuses

static func apply_heal(attacker:Dictionary,target:Dictionary,target_max_hp:int)->int:
	var amount:=int(get_effect(UNIT_DATA[attacker["type"]],"heal").get("value",2))
	var before:=int(target["hp"])
	target["hp"]=mini(target_max_hp,before+amount)
	return int(target["hp"])-before

static func apply_knockback(target:Dictionary,source:Dictionary,units:Array,cols:int,rows:int,river_row:int)->void:
	var direction:=Vector2i(signi(target["cell"].x-source["cell"].x),signi(target["cell"].y-source["cell"].y))
	var distance:=int(get_effect(UNIT_DATA[source["type"]],"knockback").get("distance",1))
	var destination:Vector2i=target["cell"]+direction*distance
	var same_bank=(target["cell"].y<river_row)==(destination.y<river_row)
	var king_cannot_cross=bool(UNIT_DATA[target["type"]].get("is_king",false)) and not same_bank
	var occupied:=false
	for unit in units:
		if unit["cell"]==destination:occupied=true;break
	if destination.x>=0 and destination.x<cols and destination.y>=0 and destination.y<rows and destination.y!=river_row and not king_cannot_cross and not occupied:
		target["cell"]=destination

static func apply_assassin_follow(attacker:Dictionary,target:Dictionary,units:Array,cols:int,rows:int,river_row:int)->bool:
	if not has_effect(UNIT_DATA[attacker["type"]],"assassin_follow"):return false
	var direction:=Vector2i(signi(target["cell"].x-attacker["cell"].x),signi(target["cell"].y-attacker["cell"].y))
	if direction==Vector2i.ZERO:return false
	var destination:Vector2i=target["cell"]+direction*int(get_effect(UNIT_DATA[attacker["type"]],"assassin_follow").get("distance",1))
	if destination.x<0 or destination.x>=cols or destination.y<0 or destination.y>=rows or destination.y==river_row:return false
	for unit in units:
		if unit["cell"]==destination:return false
	if bool(UNIT_DATA[attacker["type"]].get("is_king",false)) and ((attacker["cell"].y<river_row)!=(destination.y<river_row)):return false
	attacker["cell"]=destination
	return true

static func apply_death_rattle(
	target: Dictionary,
	dead_side: int,
	units: Array,
	death_cb: Callable,
	source_side: int,
	flash_cb: Callable
) -> void:
	var data: Dictionary = UNIT_DATA[target["type"]]
	if not has_effect(data, "death_rattle"):
		return

	var effect := get_effect(data, "death_rattle")
	var radius := int(effect.get("radius", 1))
	var damage := int(effect.get("damage", 2))

	for nearby in units.duplicate():
		var distance := maxi(
			absi(nearby["cell"].x - target["cell"].x),
			absi(nearby["cell"].y - target["cell"].y)
		)
		if nearby["side"] == dead_side or distance > radius:
			continue

		nearby["hp"] -= damage
		flash_cb.call(nearby["cell"])
		if nearby["hp"] <= 0:
			death_cb.call(nearby, source_side)

static func find_summon_type(killer_side:int,units:Array)->String:
	for candidate in units:
		if int(candidate["side"])==killer_side and has_effect(UNIT_DATA[candidate["type"]],"summon"):
			return str(get_effect(UNIT_DATA[candidate["type"]],"summon").get("unit","Pawn"))
	return ""

static func calculate_damage(attacker_data: Dictionary, target_data: Dictionary, streak: int, target_shield: int, target_current_hp: int = -1) -> Dictionary:
	var damage_type := str(attacker_data.get("damage_type", "physical"))
	var resistance := clampf(float(target_data.get("resistances", {}).get(damage_type, 0.0)), 0.0, 1.0)
	var raw_damage := float(attacker_data.get("atk",0))
	if has_effect(attacker_data,"percent_damage"):
		var pct:=get_effect(attacker_data,"percent_damage")
		raw_damage=float(pct.get("base",1))+float(target_current_hp if target_current_hp >= 0 else target_data.get("hp",0))*float(pct.get("ratio",0.1))
	var damage := int(floor(raw_damage * (1.0 - resistance)))
	if damage_type == "true":
		damage = int(attacker_data.get("atk", 0))
	if has_effect(attacker_data,"hell"):
		damage += mini(streak - 1, int(get_effect(attacker_data,"hell").get("max_bonus",3)))
	var shield := 0 if damage_type == "true" else target_shield
	if damage_type != "true" and has_effect(target_data,"shield"):
		shield += int(get_effect(target_data,"shield").get("value",1))
	return {"damage": damage, "actual_damage": maxi(0, damage - shield)}

static func format_cost(value:Variant)->String:
	var amount:=float(value)
	if is_equal_approx(amount,roundf(amount)):
		return str(int(roundf(amount)))
	return str(snappedf(amount,0.01))
