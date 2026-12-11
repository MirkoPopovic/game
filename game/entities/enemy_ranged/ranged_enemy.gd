class_name RangedEnemy
extends Enemy
## Ranged enemy (the cultist). On its turn it casts a bolt if its target (the nearest party member) is
## within `attack_range` and in line of sight; otherwise it walks closer
## (stopping about `preferred_distance` away) and casts if it then can.
## It only casts with a clear shot: another enemy or an obstacle in the way
## blocks it, and then it walks closer instead. The bolt is a d20 roll like
## spell attack against the target's magic resist (MR), ignoring armor
## (DR); it costs `attack_ap_cost` AP (2), so with 4 AP it casts twice.
## It flies to the target either way, and a miss flies past.

const BOLT_SCENE: PackedScene = preload("res://entities/enemy_ranged/spell_bolt.tscn")
const CAST_OFFSET := Vector3(0.0, 1.2, 0.0)
const BOLT_SPEED: float = 14.0

## Where it stops when walking closer, in m from its target.
@export var preferred_distance: float = 9.0

@onready var _cast_point: Node3D = _model.find_child("CastPoint") as Node3D


func _wants_to_close_in(distance: float) -> bool:
	return distance > attack_range or not _can_see_target()


func _can_attack_from_here(distance: float) -> bool:
	return distance <= attack_range and _can_see_target()


func _stop_distance() -> float:
	return preferred_distance


func _attack_effect(target: PartyMember) -> void:
	var roll: Dictionary = roll_attack(target)
	var dmg: Dictionary = roll_damage(target, roll)
	_combat.report_attack(display_name, target.display_name, roll, dmg)
	var origin: Vector3 = _cast_point.global_position if _cast_point != null else global_position + CAST_OFFSET
	var chest: Vector3 = target.global_position + Vector3.UP * 1.1
	var aim: Vector3 = chest
	if not roll["hit"]:
		# Fly past the target's shoulder and a few meters beyond.
		var side: Vector3 = (chest - origin).cross(Vector3.UP).normalized() * 0.9
		aim = chest + side + (chest - origin).normalized() * 4.0
	await _combat.fly_projectile(BOLT_SCENE, origin, aim, BOLT_SPEED)
	if target.is_dead():
		return
	if roll["hit"]:
		_combat.log_line("%s's bolt hits %s: %s. Damage %s = [color=#ff8080]%d[/color]" % [
			display_name, target.display_name, roll["text"], dmg["text"], dmg["total"]])
		target.take_damage(float(dmg["total"]), global_position)
	else:
		_combat.log_line("%s's bolt misses %s: %s" % [display_name, target.display_name, roll["text"]])


func _can_see_target() -> bool:
	if not is_instance_valid(_target) or _target.is_dead():
		return false
	var from: Vector3 = _cast_point.global_position if _cast_point != null else global_position + CAST_OFFSET
	return CombatManager.shot_blocker(get_world_3d(), from, _target.global_position + Vector3.UP * 1.1,
			self, _target) == null
