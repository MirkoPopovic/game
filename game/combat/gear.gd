class_name Gear
extends RefCounted
## Weight classes of armor and weapons, from the design decisions.
##
## Armor: AC bonus, damage reduction (DR) and meters walked per action point.
##
## | Armor  | AC | DR | m per AP |
## |--------|----|----|----------|
## | none   | 0  | 0  | 3.0      |
## | light  | 2  | 1  | 3.0      |
## | medium | 4  | 3  | 2.5      |
## | heavy  | 6  | 6  | 2.0      |
##
## Weapons: AP per attack, to-hit modifier and armor penetration (lowers the
## target's DR for that hit).
##
## | Weapon | AP | To hit | Penetration |
## |--------|----|--------|-------------|
## | light  | 1  | +2     | 0           |
## | medium | 2  | +0     | 2           |
## | heavy  | 3  | −2     | 5           |
##
## Spells cost the AP in the ability's "ap" (2 by default), roll against
## magic resist (MR) instead of AC and ignore DR.

const ARMOR: Dictionary = {
	"none": {"name": "None", "ac": 0, "dr": 0, "meters_per_ap": 3.0},
	"light": {"name": "Light", "ac": 2, "dr": 1, "meters_per_ap": 3.0},
	"medium": {"name": "Medium", "ac": 4, "dr": 3, "meters_per_ap": 2.5},
	"heavy": {"name": "Heavy", "ac": 6, "dr": 6, "meters_per_ap": 2.0},
}

const WEAPON: Dictionary = {
	"light": {"name": "Light", "ap": 1, "hit": 2, "penetration": 0},
	"medium": {"name": "Medium", "ap": 2, "hit": 0, "penetration": 2},
	"heavy": {"name": "Heavy", "ap": 3, "hit": -2, "penetration": 5},
}

const SPELL_AP: int = 2


static func armor(weight: String) -> Dictionary:
	return ARMOR.get(weight, ARMOR["none"])


static func weapon(weight: String) -> Dictionary:
	return WEAPON.get(weight, WEAPON["medium"])


static func is_spell(ability: Dictionary) -> bool:
	return ability["kind"] == "spell"


## AP an ability costs: its weapon weight, or "ap" for a spell.
static func ap_cost(ability: Dictionary) -> int:
	if is_spell(ability):
		return int(ability.get("ap", SPELL_AP))
	return int(weapon(ability.get("weight", "medium"))["ap"])


## To-hit modifier from the weapon weight (0 for spells).
static func hit_modifier(ability: Dictionary) -> int:
	if is_spell(ability):
		return 0
	return int(weapon(ability.get("weight", "medium"))["hit"])


## Armor penetration from the weapon weight (0 for spells, which ignore DR).
static func penetration(ability: Dictionary) -> int:
	if is_spell(ability):
		return 0
	return int(weapon(ability.get("weight", "medium"))["penetration"])


## Damage a physical hit loses to armor: DR minus penetration, never negative.
static func reduction(damage_reduction: int, armor_penetration: int) -> int:
	return maxi(0, damage_reduction - armor_penetration)
