class_name Dice
extends RefCounted
## Dice rolls in D&D notation ("1d8+3", "2d6", "d20") and d20 attack rolls.


## Rolls `notation` and returns {"total": int, "text": String}. With `crit`
## the dice (not the flat bonus) are rolled twice, as in D&D 5e.
static func roll(notation: String, crit: bool = false) -> Dictionary:
	var expr: String = notation.replace(" ", "").to_lower()
	var bonus: int = 0
	var dice_part: String = expr
	var plus: int = expr.find("+")
	var minus: int = expr.find("-")
	if plus >= 0:
		dice_part = expr.substr(0, plus)
		bonus = int(expr.substr(plus + 1))
	elif minus > 0:
		dice_part = expr.substr(0, minus)
		bonus = -int(expr.substr(minus + 1))
	var parts: PackedStringArray = dice_part.split("d")
	var count: int = 1 if parts[0] == "" else int(parts[0])
	var sides: int = int(parts[1])
	if crit:
		count *= 2
	var rolls: Array[String] = []
	var total: int = bonus
	for _i: int in count:
		var r: int = randi_range(1, sides)
		rolls.append(str(r))
		total += r
	var text: String = "[%s]" % ", ".join(rolls)
	if bonus != 0:
		text += " %s %d" % ["+" if bonus > 0 else "-", absi(bonus)]
	return {"total": maxi(total, 0), "text": text}


## d20 + `bonus` against `defense` (an AC, or an MR for spells; `defense_name`
## says which, for the text). A natural roll of `crit_from` or more (20 by
## default, lower with Luck) always hits and is a critical; a natural 1
## always misses. Returns {"hit", "crit", "text", "natural", "bonus",
## "total", "defense", "defense_name"}.
static func attack(bonus: int, defense: int, crit_from: int = 20, defense_name: String = "AC") -> Dictionary:
	var natural: int = randi_range(1, 20)
	var total: int = natural + bonus
	var crit: bool = natural >= crit_from
	var hit: bool = crit or (natural != 1 and total >= defense)
	var text: String = "d20 [%d] + %d = %d vs %s %d" % [natural, bonus, total, defense_name, defense]
	if crit:
		text += ", critical!"
	elif natural == 1:
		text += ", natural 1"
	return {"hit": hit, "crit": crit, "text": text, "natural": natural,
		"bonus": bonus, "total": total, "defense": defense, "defense_name": defense_name}


## Takes `reduction` (target DR minus penetration, 0 for spells) off a damage
## roll from `roll`; a hit always deals at least 1. Updates "total" and "text".
static func reduce(damage: Dictionary, reduction: int) -> Dictionary:
	var result: Dictionary = damage.duplicate()
	var before: int = damage["total"]
	result["total"] = maxi(1, before - reduction)
	if reduction > 0:
		result["text"] = "%s − DR %d" % [damage["text"], reduction]
	return result


## Chance (0..1) that d20 + `bonus` hits `defense` (AC or MR), counting
## criticals from `crit_from` (they always hit) and the natural 1 (always a miss).
static func hit_chance(bonus: int, defense: int, crit_from: int = 20) -> float:
	var lowest_hit: int = clampi(defense - bonus, 2, 21)
	lowest_hit = mini(lowest_hit, crit_from)
	return clampf((21.0 - lowest_hit) / 20.0, 0.0, 0.95)
