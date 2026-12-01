class_name Fireball
extends Node3D
## Homing projectile: flies toward its target enemy every physics tick until
## it hits. If the target dies on the way, it switches to the nearest living
## enemy; with none left, it disappears. It also disappears when it runs into
## an obstacle (or the ground), and it damages any enemy that gets in its way.

## Flight speed, in m/s.
@export var speed: float = 14.0
## Health removed from the enemy on hit.
@export var damage: float = 25.0
## Counts as a hit within this distance of the enemy's aim point, in m.
@export var hit_radius: float = 0.6
## Safety limit: the fireball is removed after this many seconds.
@export var lifetime: float = 5.0

## The enemy to chase. Set by whoever spawns the fireball.
var target: Enemy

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

	if not is_instance_valid(target) or target.is_dead():
		target = Enemy.find_nearest(get_tree(), global_position)
		if target == null:
			queue_free()
			return

	var aim: Vector3 = target.get_aim_point()
	var step: float = speed * delta
	if global_position.distance_to(aim) <= hit_radius + step:
		target.take_damage(damage)
		queue_free()
		return

	var next_position: Vector3 = global_position.move_toward(aim, step)
	if _check_collision(next_position):
		queue_free()
		return
	global_position = next_position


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
