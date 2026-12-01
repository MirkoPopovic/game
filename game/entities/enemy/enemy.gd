class_name Enemy
extends CharacterBody3D
## Enemy that walks straight toward the player (the first node in the
## "player" group). There is no pathfinding yet, so it slides along obstacles
## and can get stuck behind them.

## Top horizontal speed, in m/s. Keep it below the player's so they can escape.
@export var speed: float = 3.5
## How fast the enemy changes its horizontal velocity, in m/s².
@export var acceleration: float = 20.0
## The enemy stops once it is this close to the player (horizontal distance, in m).
@export var stop_distance: float = 1.5

var _target: Node3D


func _ready() -> void:
	_target = get_tree().get_first_node_in_group(&"player") as Node3D


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var target_velocity := Vector3.ZERO
	if is_instance_valid(_target):
		var to_target: Vector3 = _target.global_position - global_position
		to_target.y = 0.0
		if to_target.length() > stop_distance:
			target_velocity = to_target.normalized() * speed

	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()
