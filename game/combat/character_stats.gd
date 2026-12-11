class_name CharacterStats
extends RefCounted
## The six stats of a party member and everything derived from them, as in
## the design doc "Sistem statova, kockica i klasa":
##
## - rank of a stat = floor(stat / 5) (Luck counts every 10 for crits)
## - HP = 20 + 5 × VIT, mana = 10 + 5 × SPI, mana regen per turn = 1 + rank SPI
## - AC = 10 + armor AC bonus + rank DEX; armor also gives damage reduction
##   (DR) and sets the meters walked per AP (see Gear)
## - magic resist (MR) = 10 + rank SPI (gear MR comes later)
## - initiative bonus = rank DEX
## - to hit (physical) = d20 + 2 + rank of the weapon's stat + weapon weight
##   modifier, against AC; spells roll d20 + 2 + rank INT against MR
## - damage = dice + base + floor(stat × factor); a critical doubles the dice.
##   A physical hit loses max(0, DR − penetration), spells ignore DR; a hit
##   always deals at least 1
## - a critical happens on a natural roll of 20 − floor(LCK / 10) or more

const STAT_NAMES: Array[String] = ["STR", "DEX", "INT", "VIT", "SPI", "LCK"]
const BASE_HIT_BONUS: int = 2

var strength: int = 5
var dexterity: int = 5
var intelligence: int = 5
var vitality: int = 5
var spirit: int = 5
var luck: int = 5
## Weight class of the worn armor: "none", "light", "medium" or "heavy".
var armor: String = "none"


static func from_dict(values: Dictionary, armor_weight: String) -> CharacterStats:
	var stats := CharacterStats.new()
	stats.strength = values.get("STR", 5)
	stats.dexterity = values.get("DEX", 5)
	stats.intelligence = values.get("INT", 5)
	stats.vitality = values.get("VIT", 5)
	stats.spirit = values.get("SPI", 5)
	stats.luck = values.get("LCK", 5)
	stats.armor = armor_weight
	return stats


func get_stat(stat_name: String) -> int:
	match stat_name:
		"STR": return strength
		"DEX": return dexterity
		"INT": return intelligence
		"VIT": return vitality
		"SPI": return spirit
		"LCK": return luck
	return 0


static func rank(value: int) -> int:
	return floori(value / 5.0)


func max_health() -> float:
	return 20.0 + 5.0 * vitality


func max_mana() -> float:
	return 10.0 + 5.0 * spirit


func mana_regen() -> float:
	return 1.0 + rank(spirit)


func armor_class() -> int:
	return 10 + int(Gear.armor(armor)["ac"]) + rank(dexterity)


func damage_reduction() -> int:
	return int(Gear.armor(armor)["dr"])


func magic_resist() -> int:
	return 10 + rank(spirit)


## Meters walked for 1 AP in this armor.
func meters_per_ap() -> float:
	return float(Gear.armor(armor)["meters_per_ap"])


func initiative_bonus() -> int:
	return rank(dexterity)


## Bonus added to the d20 when attacking with something that uses `stat_name`.
func attack_bonus(stat_name: String, item_bonus: int = 0) -> int:
	return BASE_HIT_BONUS + rank(get_stat(stat_name)) + item_bonus


## The lowest natural d20 roll that is a critical hit (20, then 19 at LCK 10, ...).
func crit_threshold() -> int:
	return 20 - floori(luck / 10.0)


## Damage in dice notation, e.g. "1d8" + base 3 + floor(STR 10 × 0.5) -> "1d8+8".
func damage_notation(dice: String, base: int, stat_name: String, factor: float) -> String:
	var flat: int = base + floori(get_stat(stat_name) * factor)
	if flat == 0:
		return dice
	return "%s%s%d" % [dice, "+" if flat > 0 else "-", absi(flat)]
