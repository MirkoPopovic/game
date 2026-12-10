class_name FollowCamera
extends Camera3D
## Isometric top-down camera that follows the target. The mouse stays free
## (it is used to pick enemies). Q and E turn the view by 45°, the mouse
## wheel zooms.

## Node to follow (usually the player).
@export var target: Node3D
## Downward tilt, in degrees.
@export_range(10.0, 89.0) var pitch_degrees: float = 55.0
## Starting rotation around the vertical axis, in degrees.
@export var yaw_degrees: float = 45.0
## Starting distance from the target, in m.
@export var distance: float = 16.0
@export var min_distance: float = 7.0
@export var max_distance: float = 30.0
## How much one mouse wheel step changes the distance (fraction).
@export var zoom_step: float = 0.1
## How quickly the camera catches up with the target (higher is snappier).
@export var follow_sharpness: float = 10.0
## Height above the target's feet that the camera looks at, in m.
@export var focus_height: float = 1.0

var _yaw: float
var _wanted_yaw: float
var _distance: float
var _wanted_distance: float
var _focus: Vector3


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_yaw = deg_to_rad(yaw_degrees)
	_wanted_yaw = _yaw
	_distance = distance
	_wanted_distance = distance
	if target:
		_focus = target.global_position
		_update_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"camera_rotate_left"):
		_wanted_yaw -= PI * 0.25
	elif event.is_action_pressed(&"camera_rotate_right"):
		_wanted_yaw += PI * 0.25
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button: MouseButton = (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			_wanted_distance = clampf(_wanted_distance * (1.0 - zoom_step), min_distance, max_distance)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			_wanted_distance = clampf(_wanted_distance * (1.0 + zoom_step), min_distance, max_distance)


func _process(delta: float) -> void:
	if target == null:
		return
	var weight: float = 1.0 - exp(-follow_sharpness * delta)
	_focus = _focus.lerp(target.get_global_transform_interpolated().origin, weight)
	_yaw = lerp_angle(_yaw, _wanted_yaw, weight)
	_distance = lerpf(_distance, _wanted_distance, weight)
	_update_transform()


func _update_transform() -> void:
	rotation = Vector3(-deg_to_rad(pitch_degrees), _yaw, 0.0)
	global_position = _focus + Vector3.UP * focus_height + global_basis.z * _distance
