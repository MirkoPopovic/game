class_name FollowCamera
extends Camera3D
## Fixed-angle isometric camera that smoothly follows a target.
## The angle never changes at runtime; only the position tracks the target.

## Node to follow (usually the player).
@export var target: Node3D
## Downward tilt from the horizon, in degrees.
@export_range(0.0, 90.0) var pitch_degrees: float = 55.0
## Rotation around the vertical axis, in degrees.
@export_range(-180.0, 180.0) var yaw_degrees: float = 45.0
## Distance from the target along the view direction, in meters.
@export var distance: float = 20.0
## Higher values follow more tightly. Frame-rate independent.
@export var follow_sharpness: float = 8.0


func _ready() -> void:
	# Moved manually in _process from the target's interpolated transform,
	# so the camera itself must not be physics-interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rotation = Vector3(deg_to_rad(-pitch_degrees), deg_to_rad(yaw_degrees), 0.0)
	if target:
		global_position = _desired_position()


func _process(delta: float) -> void:
	if target == null:
		return
	var weight: float = 1.0 - exp(-follow_sharpness * delta)
	global_position = global_position.lerp(_desired_position(), weight)


func _desired_position() -> Vector3:
	# Use the interpolated transform so motion stays smooth on displays
	# running faster than the physics tick rate.
	var focus: Vector3 = target.get_global_transform_interpolated().origin
	return focus + global_basis.z * distance
