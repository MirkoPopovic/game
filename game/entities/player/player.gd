class_name Player
extends CharacterBody3D
## Player character: camera-relative WASD movement with acceleration and gravity.
## Automatically casts a homing fireball at the nearest enemy in range.

const FIREBALL_SCENE: PackedScene = preload("res://entities/fireball/fireball.tscn")
## Where fireballs spawn, relative to the player's origin (its feet).
const CAST_OFFSET := Vector3(0.0, 1.2, 0.0)

## Top horizontal speed, in m/s.
@export var speed: float = 6.0
## How fast the player reaches top speed while input is held, in m/s².
@export var acceleration: float = 40.0
## How fast the player stops once input is released, in m/s².
@export var deceleration: float = 60.0
## Seconds between two fireballs.
@export var cast_interval: float = 0.8
## Only enemies within this distance are targeted, in m.
@export var cast_range: float = 15.0

var _cast_cooldown: float = 0.0


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var target_velocity: Vector3 = _camera_relative(input) * speed
	var rate: float = acceleration if input != Vector2.ZERO else deceleration

	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()
	_update_casting(delta)


## Counts down the cooldown and, once it is ready, fires at the nearest enemy
## in range. With no enemy in range it stays ready and fires as soon as one is.
func _update_casting(delta: float) -> void:
	_cast_cooldown = maxf(_cast_cooldown - delta, 0.0)
	if _cast_cooldown > 0.0:
		return
	var target: Enemy = Enemy.find_nearest(get_tree(), global_position, cast_range)
	if target == null:
		return
	var fireball := FIREBALL_SCENE.instantiate() as Fireball
	fireball.target = target
	get_parent().add_child(fireball)
	fireball.global_position = global_position + CAST_OFFSET
	fireball.reset_physics_interpolation()
	_cast_cooldown = cast_interval


## Rotates a 2D input vector by the active camera's yaw, so "up" always means
## "away from the camera" on screen. Falls back to world axes without a camera.
func _camera_relative(input: Vector2) -> Vector3:
	var direction := Vector3(input.x, 0.0, input.y)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return direction
	return direction.rotated(Vector3.UP, camera.global_rotation.y)
