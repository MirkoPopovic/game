class_name Fireball
extends Node3D
## Straight-flying projectile: moves along `direction` every physics tick.
## The first enemy in its way takes the damage; anything else (a wall, an
## obstacle, the ground) just stops it. It disappears after `lifetime`.

## Flight speed, in m/s.
@export var speed: float = 14.0
## Health removed from the enemy on hit.
@export var damage: float = 25.0
## An enemy whose aim point passes within this distance counts as hit, in m.
## Makes aiming forgiving, since the collision ray itself is infinitely thin.
@export var hit_radius: float = 0.6
## Safety limit: the fireball is removed after this many seconds.
@export var lifetime: float = 5.0

## Normalized flight direction. Set by whoever spawns the fireball.
var direction: Vector3 = Vector3.FORWARD

var _time_left: float
## Bodies the collision ray ignores (the player who cast it).
var _exclude: Array[RID] = []


func _ready() -> void:
	_time_left = lifetime
	var player := get_tree().get_first_node_in_group(&"player") as CollisionObject3D
	if player != null:
		_exclude.append(player.get_rid())


func _physics_process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return

	var next_position: Vector3 = global_position + direction * speed * delta

	var enemy: Enemy = _enemy_near_segment(global_position, next_position)
	if enemy != null:
		enemy.take_damage(damage)
		queue_free()
		return

	if _check_collision(next_position):
		queue_free()
		return
	global_position = next_position


## Returns the living enemy whose aim point is closest to this tick's
## movement segment, if it is within `hit_radius`.
func _enemy_near_segment(from: Vector3, to: Vector3) -> Enemy:
	var best: Enemy = null
	var best_distance: float = hit_radius
	for node: Node in get_tree().get_nodes_in_group(&"enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead():
			continue
		var aim: Vector3 = enemy.get_aim_point()
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(aim, from, to)
		var distance: float = closest.distance_to(aim)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best


## Casts a ray along this tick's movement. Returns true if something was hit:
## an enemy in the way takes the damage, anything else (a wall) just stops it.
func _check_collision(next_position: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position, next_position, 0xFFFFFFFF, _exclude)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var enemy := hit["collider"] as Enemy
	if enemy != null:
		enemy.take_damage(damage)
	return true
