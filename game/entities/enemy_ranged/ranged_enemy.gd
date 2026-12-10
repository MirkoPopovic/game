class_name RangedEnemy
extends Enemy
## Ranged enemy (the cultist). Walks toward the player until it is within
## `attack_range` and can see them, then stops and casts spell bolts from its
## left hand (`CastPoint`) every `attack_cooldown` seconds. The bolt flies
## straight at where the player was at the moment of the cast, so moving
## sideways dodges it.

const BOLT_SCENE: PackedScene = preload("res://entities/enemy_ranged/spell_bolt.tscn")
## Where the bolt starts if the model has no `CastPoint`, relative to the feet.
const CAST_OFFSET := Vector3(0.0, 1.2, 0.0)

## It stops walking once it is this close and can see the player; it keeps
## a little inside `attack_range` so a step back doesn't break the cast.
@export var preferred_distance: float = 11.0
## Speed of its bolts, in m/s.
@export var bolt_speed: float = 11.0

@onready var _cast_point: Node3D = _model.find_child("CastPoint") as Node3D


func _wants_to_move(distance: float) -> bool:
	return distance > preferred_distance or not _can_see_target()


func _can_attack(distance: float) -> bool:
	return distance <= attack_range and _can_see_target()


## Fires one bolt at the player's chest.
func _attack_effect() -> void:
	if not _has_live_target():
		return
	var origin: Vector3 = _cast_origin()
	var aim: Vector3 = _target.global_position + Vector3.UP * 1.1
	var direction: Vector3 = aim - origin
	if direction.length_squared() < 0.01:
		return
	var bolt := BOLT_SCENE.instantiate() as SpellBolt
	bolt.direction = direction.normalized()
	bolt.speed = bolt_speed
	bolt.damage = attack_damage
	get_parent().add_child(bolt)
	bolt.global_position = origin
	bolt.reset_physics_interpolation()


func _cast_origin() -> Vector3:
	if _cast_point != null:
		return _cast_point.global_position
	return global_position + CAST_OFFSET


## True if nothing but the player is between this enemy's chest and theirs.
## Other enemies don't block the view (bolts pass through them).
func _can_see_target() -> bool:
	if not _has_live_target():
		return false
	var from: Vector3 = global_position + CAST_OFFSET
	var to: Vector3 = _target.global_position + Vector3.UP * 1.1
	var exclude: Array[RID] = [get_rid()]
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for _i: int in 4:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude))
		if hit.is_empty():
			return true
		if hit["collider"] == _target:
			return true
		if hit["collider"] is Enemy:
			exclude.append(hit["rid"] as RID)
			continue
		return false
	return true
