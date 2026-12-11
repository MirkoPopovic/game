class_name HeroClasses
extends RefCounted
## The four classes from the design doc: starting stats (5 in each plus 10
## points), armor, starting weapon and abilities, model and portrait.
##
## Each ability: name, kind ("melee", "ranged" or "spell"), stat it uses,
## dice, base and factor for damage, range in m, mana cost, the projectile
## scene for ranged ones, and when in the Attack animation the hit or the
## release happens (seconds at normal speed).

const ORDER: Array[String] = ["warrior", "ranger", "mage", "rogue"]

const DATA: Dictionary = {
	"warrior": {
		"name": "Warrior",
		"blurb": "Tough frontliner with sword and shield. Most health and armor, but has to get close.",
		"stats": {"STR": 10, "DEX": 5, "INT": 5, "VIT": 9, "SPI": 5, "LCK": 6},
		"armor": 4,
		"armor_name": "Chain mail",
		"model": "res://entities/party/models/warrior.glb",
		"portrait": "res://entities/party/portraits/warrior.png",
		"attack_length": 1.0,
		"abilities": [
			{"name": "Long sword", "kind": "melee", "stat": "STR", "dice": "1d8", "base": 3, "factor": 0.5,
				"range": 2.2, "mana": 0, "effect_time": 0.42},
		],
	},
	"ranger": {
		"name": "Ranger",
		"blurb": "Shoots from afar with a short bow. Lucky, so loot drops are better.",
		"stats": {"STR": 5, "DEX": 10, "INT": 5, "VIT": 7, "SPI": 5, "LCK": 8},
		"armor": 2,
		"armor_name": "Leather armor",
		"model": "res://entities/party/models/ranger.glb",
		"portrait": "res://entities/party/portraits/ranger.png",
		"attack_length": 1.17,
		"abilities": [
			{"name": "Short bow", "kind": "ranged", "stat": "DEX", "dice": "1d8", "base": 2, "factor": 0.5,
				"range": 18.0, "mana": 0, "effect_time": 0.62, "projectile": "res://entities/projectiles/arrow.tscn"},
		],
	},
	"mage": {
		"name": "Mage",
		"blurb": "Hurls fireballs: the strongest and least predictable hits, paid for with mana. Little health.",
		"stats": {"STR": 5, "DEX": 5, "INT": 10, "VIT": 6, "SPI": 9, "LCK": 5},
		"armor": 0,
		"armor_name": "No armor",
		"model": "res://entities/party/models/mage.glb",
		"portrait": "res://entities/party/portraits/mage.png",
		"attack_length": 1.08,
		"abilities": [
			{"name": "Fireball", "kind": "spell", "stat": "INT", "dice": "2d6", "base": 2, "factor": 0.5,
				"range": 15.0, "mana": 8, "effect_time": 0.46, "projectile": "res://entities/fireball/fireball.tscn"},
			{"name": "Staff strike", "kind": "melee", "stat": "STR", "dice": "1d6", "base": 0, "factor": 0.3,
				"range": 2.0, "mana": 0, "effect_time": 0.46},
		],
	},
	"rogue": {
		"name": "Rogue",
		"blurb": "Quick daggers with steady damage. High luck: critical hits on 19-20, twice as often.",
		"stats": {"STR": 6, "DEX": 9, "INT": 5, "VIT": 5, "SPI": 5, "LCK": 10},
		"armor": 2,
		"armor_name": "Leather armor",
		"model": "res://entities/party/models/rogue.glb",
		"portrait": "res://entities/party/portraits/rogue.png",
		"attack_length": 0.83,
		"abilities": [
			{"name": "Daggers", "kind": "melee", "stat": "DEX", "dice": "1d4", "base": 2, "factor": 0.7,
				"range": 1.9, "mana": 0, "effect_time": 0.29},
		],
	},
}


static func get_data(class_id: String) -> Dictionary:
	return DATA.get(class_id, DATA["warrior"])
