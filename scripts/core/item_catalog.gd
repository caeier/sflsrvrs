extends RefCounted

## Complete Vampire Survivors-style catalog of 11 Weapons (Lv 1-8 + Evolutions),
## 12 Passive Items (Lv 1-5, Duplicator Lv 1-2), and 6W / 6P inventory rules.

const MAX_WEAPON_SLOTS: int = 6
const MAX_PASSIVE_SLOTS: int = 6

enum ItemKind {
	WEAPON,
	PASSIVE,
	CONSUMABLE,
}


class ItemDef extends RefCounted:
	var id: String = ""
	var title: String = ""
	var kind: int = ItemKind.WEAPON
	var max_level: int = 8
	var evolved_id: String = ""
	var evolved_title: String = ""
	var evolved_desc: String = ""
	var required_passive: String = ""
	var base_desc: String = ""
	var level_descs: Array[String] = []
	var accent_color: Color = Color(0.32, 0.78, 0.98)


class UpgradeChoice extends RefCounted:
	var item_id: String = ""
	var title: String = ""
	var category_label: String = ""
	var description: String = ""
	var current_level: int = 0
	var next_level: int = 1
	var max_level: int = 8
	var is_evolution: bool = false
	var icon_id: String = ""
	var accent_color: Color = Color(0.32, 0.78, 0.98)


static var _cached_defs: Array[ItemDef] = []
static var _cached_map: Dictionary = {}


static func get_all_items() -> Array[ItemDef]:
	if not _cached_defs.is_empty():
		return _cached_defs

	var weapon_col := Color(0.28, 0.78, 0.98)
	var passive_col := Color(0.62, 0.72, 0.88)

	# 11 Weapons
	_add(_make_weapon("magic_wand", "Magic Wand", "Fires bolts at the nearest enemy.", [
		"Fires 1 bolt at the nearest enemy.",
		"Fires +1 projectile.",
		"Cooldown reduced by 0.2s.",
		"Fires +1 projectile.",
		"Base Damage +10.",
		"Fires +1 projectile.",
		"Passes through +1 enemy.",
		"Base Damage +10.",
	], "holy_wand", "Holy Wand", "Fires a relentless stream of bolts at nearest enemies.", "empty_tome", weapon_col))

	_add(_make_weapon("whip", "Whip", "Lashes nearby threats and unleashes a piercing crescent wave (20% crit).", [
		"Close lash + piercing crescent wave toward threats or your path.",
		"Adds +1 staggered slash & crescent wave.",
		"Base Damage +5.",
		"Base Damage +5, Area +10%.",
		"Base Damage +5.",
		"Base Damage +5, Area +10%.",
		"Base Damage +5.",
		"Base Damage +5.",
	], "bloody_tear", "Bloody Tear", "Crimson crescent waves with high crits that siphon 6 HP per cast.", "hollow_heart", weapon_col))

	_add(_make_weapon("knife", "Knife", "Throws fast piercing daggers at the nearest enemy.", [
		"Throws fast piercing daggers at the nearest enemy.",
		"Throws +1 dagger.",
		"Throws +1 dagger, Base Damage +5.",
		"Throws +1 dagger.",
		"Passes through +1 enemy.",
		"Throws +1 dagger.",
		"Base Damage +5, Pierce +1.",
		"Throws +1 dagger.",
	], "thousand_edge", "Thousand Edge", "Unleashes an endless stream of piercing daggers.", "bracer", weapon_col))

	_add(_make_weapon("axe", "Axe", "High-arcing cleavers with heavy damage & pierce.", [
		"Hurls a heavy arcing axe.",
		"Fires +1 axe.",
		"Base Damage +20.",
		"Passes through +2 enemies.",
		"Fires +1 axe.",
		"Base Damage +20.",
		"Passes through +2 enemies.",
		"Base Damage +20.",
	], "death_spiral", "Death Spiral", "Hurls a full ring of giant piercing scythes.", "candelabrador", weapon_col))

	_add(_make_weapon("cross", "Cross", "Aims at nearest enemy and boomerangs back.", [
		"Boomerangs through enemies.",
		"Base Damage +10.",
		"Area +10%, Speed +25%.",
		"Fires +1 cross.",
		"Base Damage +10.",
		"Area +15%, Speed +25%.",
		"Fires +1 cross.",
		"Base Damage +10.",
	], "heaven_sword", "Heaven Sword", "Huge radiant blades capable of devastating crits.", "clover", weapon_col))

	_add(_make_weapon("king_bible", "King Bible", "Orbits around the character in protective rings.", [
		"1 orbiting tome circles you.",
		"Adds +1 orbiting tome.",
		"Orbits 20% faster, Area +25%.",
		"Base Damage +10.",
		"Adds +1 orbiting tome.",
		"Orbits faster, Area +25%.",
		"Base Damage +10.",
		"Adds +1 orbiting tome.",
	], "unholy_vespers", "Unholy Vespers", "Never stops orbiting around you.", "spellbinder", weapon_col))

	_add(_make_weapon("fire_wand", "Fire Wand", "Fires heavy bolts at random enemies.", [
		"Slow, high-damage fire bolt.",
		"Base Damage +10.",
		"Fires +1 bolt.",
		"Base Damage +15.",
		"Fires +1 bolt.",
		"Base Damage +15.",
		"Base Damage +15.",
		"Base Damage +15.",
	], "hellfire", "Hellfire", "Fires massive piercing meteor fireballs.", "spinach", weapon_col))

	_add(_make_weapon("garlic", "Garlic", "Damages nearby enemies and knocks them back.", [
		"Protective close-range damage aura.",
		"Area +40%, Base Damage +2.",
		"Cooldown -0.1s, Base Damage +1.",
		"Area +20%, Base Damage +2.",
		"Cooldown -0.1s, Base Damage +1.",
		"Area +20%, Base Damage +2.",
		"Cooldown -0.1s, Base Damage +1.",
		"Area +20%, Base Damage +2.",
	], "soul_eater", "Soul Eater", "Steals HP and grows stronger as it slays foes.", "pummarola", weapon_col))

	_add(_make_weapon("santa_water", "Santa Water", "Generates damaging frost pools on the ground.", [
		"Drops flasks forming damaging pools.",
		"Drops +1 flask, Area +20%.",
		"Duration +0.5s, Base Damage +10.",
		"Drops +1 flask, Area +20%.",
		"Duration +0.3s, Base Damage +10.",
		"Drops +1 flask, Area +20%.",
		"Duration +0.3s, Base Damage +10.",
		"Area +20%.",
	], "la_borra", "La Borra", "Expanding pools gradually follow you.", "attractorb", weapon_col))

	_add(_make_weapon("lightning_ring", "Lightning Ring", "Strikes random enemies on screen with AoE shock.", [
		"Calls down 1 lightning bolt.",
		"Strikes +1 target.",
		"Area +100%, Base Damage +10.",
		"Strikes +1 target.",
		"Area +50%, Base Damage +10.",
		"Strikes +1 target.",
		"Area +50%, Base Damage +15.",
		"Strikes +1 target.",
	], "thunder_loop", "Thunder Loop", "Strikes every targeted area twice.", "duplicator", weapon_col))

	_add(_make_weapon("runetracer", "Runetracer", "Piercing rune that ricochets off screen bounds.", [
		"Fires 1 bouncing piercing rune.",
		"Base Damage +5, Speed +20%.",
		"Base Damage +5, Duration +0.3s.",
		"Fires +1 rune.",
		"Base Damage +5, Speed +20%.",
		"Base Damage +5, Duration +0.3s.",
		"Fires +1 rune.",
		"Duration +0.5s.",
	], "no_future", "NO FUTURE", "Explodes on impact and screen bounces.", "armor", weapon_col))

	# 12 Passives (organic discoverable stats, zero evolution spoilers)
	_add(_make_passive("spinach", "Spinach", 5, "Raises inflicted damage by 10% per level.", passive_col))
	_add(_make_passive("empty_tome", "Empty Tome", 5, "Reduces weapon cooldowns by 8% per level.", passive_col))
	_add(_make_passive("duplicator", "Duplicator", 2, "Weapons gain +1 projectile per level.", passive_col))
	_add(_make_passive("wings", "Wings", 5, "Character moves 10% faster per level.", passive_col))
	_add(_make_passive("attractorb", "Attractorb", 5, "Pickup range increases sharply per level.", passive_col))
	_add(_make_passive("hollow_heart", "Hollow Heart", 5, "Augments max health by 20% per level.", passive_col))
	_add(_make_passive("pummarola", "Pummarola", 5, "Recovers +0.2 HP per second per level.", passive_col))
	_add(_make_passive("spellbinder", "Spellbinder", 5, "Weapon effects last 10% longer per level.", passive_col))
	_add(_make_passive("candelabrador", "Candelabrador", 5, "Weapon attack area +10% per level.", passive_col))
	_add(_make_passive("bracer", "Bracer", 5, "Projectiles move 10% faster per level.", passive_col))
	_add(_make_passive("clover", "Clover", 5, "Character luck +10% per level.", passive_col))
	_add(_make_passive("armor", "Armor", 5, "Reduces incoming damage by 1 per level.", passive_col))

	return _cached_defs


static func _add(def: ItemDef) -> void:
	_cached_defs.append(def)
	_cached_map[def.id] = def


static func get_item(item_id: String) -> ItemDef:
	if _cached_defs.is_empty():
		get_all_items()
	return _cached_map.get(item_id, null) as ItemDef


static func _make_weapon(
	id: String,
	title: String,
	base_desc: String,
	level_descs: Array[String],
	evolved_id: String,
	evolved_title: String,
	evolved_desc: String,
	required_passive: String,
	accent: Color
) -> ItemDef:
	var d := ItemDef.new()
	d.id = id
	d.title = title
	d.kind = ItemKind.WEAPON
	d.max_level = 8
	d.base_desc = base_desc
	d.level_descs = level_descs
	d.evolved_id = evolved_id
	d.evolved_title = evolved_title
	d.evolved_desc = evolved_desc
	d.required_passive = required_passive
	d.accent_color = accent
	return d


static func _make_passive(
	id: String,
	title: String,
	max_level: int,
	desc: String,
	accent: Color
) -> ItemDef:
	var d := ItemDef.new()
	d.id = id
	d.title = title
	d.kind = ItemKind.PASSIVE
	d.max_level = max_level
	d.base_desc = desc
	d.accent_color = accent
	return d


static func pick_level_up_choices(
	owned_weapons: Dictionary,
	owned_passives: Dictionary,
	luck_mult: float,
	rng: RandomNumberGenerator
) -> Array[UpgradeChoice]:
	var pool: Array[UpgradeChoice] = []
	var weights: Array[float] = []
	var weapon_slots_full: bool = owned_weapons.size() >= MAX_WEAPON_SLOTS
	var passive_slots_full: bool = owned_passives.size() >= MAX_PASSIVE_SLOTS
	var focus_owned: bool = owned_weapons.size() >= 2

	for def in get_all_items():
		if def.kind == ItemKind.WEAPON:
			var cur: int = int(owned_weapons.get(def.id, 0))
			if cur >= def.max_level:
				continue
			if cur == 0 and weapon_slots_full:
				continue
			var c := UpgradeChoice.new()
			c.item_id = def.id
			c.title = def.title
			c.category_label = "NEW WEAPON" if cur == 0 else "WEAPON"
			c.current_level = cur
			c.next_level = cur + 1
			c.max_level = def.max_level
			c.icon_id = def.id
			c.accent_color = def.accent_color
			if cur < def.level_descs.size():
				c.description = def.level_descs[cur]
			else:
				c.description = def.base_desc
			pool.append(c)
			weights.append(1.65 if (focus_owned and cur > 0) else 1.0)
		elif def.kind == ItemKind.PASSIVE:
			var cur_p: int = int(owned_passives.get(def.id, 0))
			if cur_p >= def.max_level:
				continue
			if cur_p == 0 and passive_slots_full:
				continue
			var cp := UpgradeChoice.new()
			cp.item_id = def.id
			cp.title = def.title
			cp.category_label = "NEW PASSIVE" if cur_p == 0 else "PASSIVE"
			cp.current_level = cur_p
			cp.next_level = cur_p + 1
			cp.max_level = def.max_level
			cp.icon_id = def.id
			cp.accent_color = def.accent_color
			cp.description = def.base_desc
			pool.append(cp)
			weights.append(1.65 if (focus_owned and cur_p > 0) else 1.0)

	# VS offers 3 choices normally, or 4 on a Luck roll
	var count: int = 3
	var extra_chance: float = clampf((luck_mult - 1.0) * 0.45 + 0.04, 0.0, 0.45)
	if rng.randf() < extra_chance:
		count = 4

	var out: Array[UpgradeChoice] = []
	var target_picks: int = mini(count, pool.size())
	for _pick in range(target_picks):
		var total_w: float = 0.0
		for wt in weights:
			total_w += wt
		var r_w: float = rng.randf() * total_w
		var accum_w: float = 0.0
		var chosen_idx: int = pool.size() - 1
		for idx in range(pool.size()):
			accum_w += weights[idx]
			if r_w <= accum_w:
				chosen_idx = idx
				break
		out.append(pool[chosen_idx])
		pool.remove_at(chosen_idx)
		weights.remove_at(chosen_idx)

	if out.is_empty():
		var chicken := UpgradeChoice.new()
		chicken.item_id = "_floor_chicken"
		chicken.title = "Floor Chicken"
		chicken.category_label = "RECOVERY"
		chicken.description = "Restores 30 HP."
		chicken.icon_id = "_floor_chicken"
		chicken.accent_color = Color(0.95, 0.56, 0.36)
		out.append(chicken)

		var coin_bag := UpgradeChoice.new()
		coin_bag.item_id = "_coin_bag"
		coin_bag.title = "Gold Cache"
		coin_bag.category_label = "BONUS"
		coin_bag.description = "Grants +25 Score."
		coin_bag.icon_id = "_coin_bag"
		coin_bag.accent_color = Color(1.0, 0.82, 0.28)
		out.append(coin_bag)

	return out


static func find_eligible_evolutions(
	owned_weapons: Dictionary,
	evolved_weapons: Dictionary,
	owned_passives: Dictionary
) -> Array[String]:
	var eligible: Array[String] = []
	for w_id_var in owned_weapons.keys():
		var w_id: String = str(w_id_var)
		if bool(evolved_weapons.get(w_id, false)):
			continue
		var def: ItemDef = get_item(w_id)
		if def == null or def.required_passive == "":
			continue
		if int(owned_weapons.get(w_id, 0)) >= def.max_level and int(owned_passives.get(def.required_passive, 0)) >= 1:
			eligible.append(w_id)
	return eligible


static func roll_chest_rewards(
	owned_weapons: Dictionary,
	evolved_weapons: Dictionary,
	owned_passives: Dictionary,
	weapon_order: Array[String],
	passive_order: Array[String],
	luck_mult: float,
	rng: RandomNumberGenerator,
	allow_evo: bool = true
) -> Dictionary:
	var gold_chance: float = clampf(0.05 * luck_mult, 0.05, 0.30)
	var silver_chance: float = clampf(0.23 * luck_mult, 0.20, 0.55)
	var roll: float = rng.randf()
	var tier: int = 1
	var tier_title: String = "TREASURE CHEST"
	if roll < gold_chance:
		tier = 5
		tier_title = "GOLDEN JACKPOT ×5!"
	elif roll < gold_chance + silver_chance:
		tier = 3
		tier_title = "SILVER TRIPLE CHEST!"

	var w_sim: Dictionary = owned_weapons.duplicate()
	var e_sim: Dictionary = evolved_weapons.duplicate()
	var p_sim: Dictionary = owned_passives.duplicate()

	var rewards: Array[Dictionary] = []
	var max_evos: int = 2 if tier == 5 else 1
	var evo_count: int = 0
	var has_evo: bool = false

	for _slot in range(tier):
		var picked_evo: bool = false
		if allow_evo and evo_count < max_evos:
			var evos: Array[String] = find_eligible_evolutions(w_sim, e_sim, p_sim)
			if not evos.is_empty():
				var w_id: String = evos[rng.randi_range(0, evos.size() - 1)]
				e_sim[w_id] = true
				evo_count += 1
				has_evo = true
				picked_evo = true
				var def_e: ItemDef = get_item(w_id)
				var req_p_def: ItemDef = get_item(def_e.required_passive)
				rewards.append({
					"action": "evolve",
					"item_id": w_id,
					"icon_id": w_id,
					"title": def_e.evolved_title,
					"subtitle": "EVOLVED!",
					"desc": def_e.evolved_desc,
					"evolved": true,
					"base_weapon_id": w_id,
					"base_title": def_e.title,
					"required_passive_id": def_e.required_passive,
					"required_passive_title": req_p_def.title if req_p_def != null else def_e.required_passive,
					"evolved_title": def_e.evolved_title,
					"evolved_desc": def_e.evolved_desc,
				})
		if picked_evo:
			continue

		var upgradeable: Array[String] = []
		for w_var in weapon_order:
			var w_key: String = str(w_var)
			var def_w: ItemDef = get_item(w_key)
			if def_w != null and int(w_sim.get(w_key, 0)) < def_w.max_level:
				upgradeable.append(w_key)
		for p_var in passive_order:
			var p_key: String = str(p_var)
			var def_p: ItemDef = get_item(p_key)
			if def_p != null and int(p_sim.get(p_key, 0)) < def_p.max_level:
				upgradeable.append(p_key)

		if not upgradeable.is_empty():
			var chosen: String = upgradeable[rng.randi_range(0, upgradeable.size() - 1)]
			var def_c: ItemDef = get_item(chosen)
			var desc_txt: String = def_c.base_desc
			var new_lvl: int = 1
			if def_c.kind == ItemKind.WEAPON:
				var cur_w: int = int(w_sim.get(chosen, 0))
				new_lvl = mini(def_c.max_level, cur_w + 1)
				w_sim[chosen] = new_lvl
				if cur_w < def_c.level_descs.size():
					desc_txt = def_c.level_descs[cur_w]
			else:
				var cur_p: int = int(p_sim.get(chosen, 0))
				new_lvl = mini(def_c.max_level, cur_p + 1)
				p_sim[chosen] = new_lvl

			rewards.append({
				"action": "upgrade",
				"item_id": chosen,
				"icon_id": chosen,
				"title": def_c.title,
				"subtitle": "Lv %d" % new_lvl,
				"desc": desc_txt,
				"evolved": false,
			})
		else:
			rewards.append({
				"action": "bonus",
				"item_id": "_coin_bag",
				"icon_id": "_coin_bag",
				"title": "Royal Cache",
				"subtitle": "+50 Score & +30 HP",
				"desc": "Equipped arsenal is already at maximum power.",
				"evolved": true,
			})

	var reel_pool: Array[Dictionary] = []
	for w_var in weapon_order:
		var wid: String = str(w_var)
		reel_pool.append({"icon_id": wid, "evolved": bool(e_sim.get(wid, false))})
	for p_var in passive_order:
		var pid: String = str(p_var)
		reel_pool.append({"icon_id": pid, "evolved": false})
	for d in get_all_items():
		if reel_pool.size() >= 14:
			break
		reel_pool.append({"icon_id": d.id, "evolved": false})
	reel_pool.append({"icon_id": "_coin_bag", "evolved": true})

	return {
		"tier": tier,
		"tier_title": tier_title,
		"has_evolution": has_evo,
		"rewards": rewards,
		"reel_pool": reel_pool,
	}
