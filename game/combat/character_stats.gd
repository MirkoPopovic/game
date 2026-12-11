class_name CharacterStats
extends RefCounted
## The six stats of a party member and everything derived from them, as in
## the design doc "Sistem statova, kockica i klasa":
##
## - rank of a stat = floor(stat / 5) (Luck counts every 10 for crits)
## - HP = 20 + 5 × VIT, mana = 10 + 5 × SPI, mana regen per turn = 1 + rank SPI
## - AC = 10 + armor + rank DEX
## - initiative bonus = rank DEX
## - to hit = d20 + 2 + rank of the weapon's stat + item bonus, against AC
## - damage = dice + base + floor(stat × factor); a critical doubles the dice
## - a critical happens on a natural roll of 20 − floor(LCK / 10) or more

const STAT_NAMES: Array[String] = ["STR", "DEX", "INT", "VIT", "SPI", "LCK"]
const BASE_HIT_BONUS: int = 2

var strength: int = 5
var dexterity: int = 5
var intelligence: int = 5
var vitality: int = 5
var spirit: int = 5
var luck: int = 5
## Armor value of the worn armor (leather 2, chain 4, plate 6).
var armor: int = 0


static func from_dict(values: Dictionary, armor_value: int) -> CharacterStats:
	var stats := CharacterStats.new()
	stats.strength = values.get("STR", 5)
	stats.dexterity = values.get("DEX", 5)
	stats.intelligence = values.get("INT", 5)
	stats.vitality = values.get("VIT", 5)
	stats.spirit = values.get("SPI", 5)
	stats.luck = values.get("LCK", 5)
	stats.armor = armor_value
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
	return 10 + armor + rank(dexterity)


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
