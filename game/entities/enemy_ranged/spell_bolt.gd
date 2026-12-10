class_name SpellBolt
extends Node3D
## Enemy projectile: flies straight along `direction` and damages the player
## if it passes close to them. Enemies don't block it; walls and the ground
## stop it. It disappears after `lifetime`.

## Flight speed, in m/s. Set by the caster.
@export var speed: float = 11.0
## Health removed from the player on hit. Set by the caster.
@export var damage: float = 8.0
## The player is hit if their chest passes within this distance, in m.
@export var hit_radius: float = 0.55
## Safety limit: the bolt is removed after this many seconds.
@export var lifetime: float = 4.0

## Normalized flight direction. Set by the caster.
var direction: Vector3 = Vector3.FORWARD

var _time_left: float
var _player: Player


func _ready() -> void:
	_time_left = lifetime
	_player = get_tree().get_first_node_in_group(&"player") as Player


func _physics_process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return

	var next_position: Vector3 = global_position + direction * speed * delta

	if is_instance_valid(_player) and not _player.is_dead():
		var chest: Vector3 = _player.global_position + Vector3.UP * 1.0
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(chest, global_position, next_position)
		if closest.distance_to(chest) <= hit_radius:
			var source: Vector3 = global_position - direction
			_player.take_damage(damage, source)
			queue_free()
			return

	if _hits_wall(next_position):
		queue_free()
		return
	global_position = next_position


## True if a wall, obstacle or the ground is in the way of this tick's
## movement. Characters (the player, enemies) are ignored here.
func _hits_wall(next_position: Vector3) -> bool:
	var exclude: Array[RID] = []
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for _i: int in 4:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, next_position, 0xFFFFFFFF, exclude))
		if hit.is_empty():
			return false
		if hit["collider"] is CharacterBody3D:
			exclude.append(hit["rid"] as RID)
			continue
		return true
	return false
