class_name Player
extends CharacterBody3D
## Player character: camera-relative WASD movement with acceleration and gravity.

## Top horizontal speed, in m/s.
@export var speed: float = 6.0
## How fast the player reaches top speed while input is held, in m/s².
@export var acceleration: float = 40.0
## How fast the player stops once input is released, in m/s².
@export var deceleration: float = 60.0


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


## Rotates a 2D input vector by the active camera's yaw, so "up" always means
## "away from the camera" on screen. Falls back to world axes without a camera.
func _camera_relative(input: Vector2) -> Vector3:
	var direction := Vector3(input.x, 0.0, input.y)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return direction
	return direction.rotated(Vector3.UP, camera.global_rotation.y)
