class_name FollowCamera
extends Camera3D
## Third-person camera behind the target's shoulder, turned with the mouse.
## The first click on the game captures the mouse (needed in the browser,
## where pointer lock only works after a click); Esc releases it again.
## The camera is pulled in when a wall would come between it and the target,
## and a small crosshair marks the screen center, which is where the player aims.

## Node to follow (usually the player).
@export var target: Node3D
## Height above the target's origin (its feet) that the camera orbits around, in m.
@export var pivot_height: float = 1.6
## Sideways offset to the right, so the target doesn't block the crosshair, in m.
@export var shoulder_offset: float = 0.6
## Distance from the pivot, in m.
@export var distance: float = 4.5
## Mouse sensitivity, in degrees per pixel moved.
@export var mouse_sensitivity: float = 0.15
## Starting downward tilt, in degrees.
@export_range(-89.0, 89.0) var pitch_degrees: float = 15.0
## Lowest and highest tilt the mouse can reach, in degrees (positive looks down).
@export var min_pitch_degrees: float = -30.0
@export var max_pitch_degrees: float = 60.0
## Starting rotation around the vertical axis, in degrees. 180 puts the
## camera behind the hero model, which faces +Z.
@export_range(-180.0, 180.0) var yaw_degrees: float = 180.0
## How far the camera stays in front of a wall that blocks it, in m.
@export var wall_margin: float = 0.3

var _yaw: float
var _pitch: float


func _ready() -> void:
	# Moved manually in _process from the target's interpolated transform,
	# so the camera itself must not be physics-interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Keep reading Esc while the game is paused (death menu).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_yaw = deg_to_rad(yaw_degrees)
	_pitch = deg_to_rad(pitch_degrees)
	_add_crosshair()
	if target:
		_update_transform()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"ui_cancel") and captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and captured:
		var motion: Vector2 = (event as InputEventMouseMotion).screen_relative
		_yaw -= deg_to_rad(motion.x * mouse_sensitivity)
		_pitch = clampf(_pitch + deg_to_rad(motion.y * mouse_sensitivity),
				deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


func _process(_delta: float) -> void:
	if target != null:
		_update_transform()


## Point in the world under the crosshair (the screen center), up to
## `max_distance` meters away. Ignores the player and anything in `exclude`.
func get_aim_point(max_distance: float = 100.0, exclude: Array[RID] = []) -> Vector3:
	var from: Vector3 = global_position
	var to: Vector3 = from - global_basis.z * max_distance
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return to if hit.is_empty() else hit["position"] as Vector3


func _update_transform() -> void:
	rotation = Vector3(-_pitch, _yaw, 0.0)
	# Use the interpolated transform so motion stays smooth on displays
	# running faster than the physics tick rate.
	var focus: Vector3 = target.get_global_transform_interpolated().origin
	var pivot: Vector3 = focus + Vector3.UP * pivot_height + global_basis.x * shoulder_offset
	global_position = pivot + global_basis.z * _clear_distance(pivot, pivot + global_basis.z * distance)


## How far the camera can go from `pivot` toward `wanted` before hitting a
## wall. Characters (the target, enemies) don't block it.
func _clear_distance(pivot: Vector3, wanted: Vector3) -> float:
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append((target as CollisionObject3D).get_rid())
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for _i: int in 4:
		var query := PhysicsRayQueryParameters3D.create(pivot, wanted, 0xFFFFFFFF, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return distance
		if hit["collider"] is CharacterBody3D:
			exclude.append(hit["rid"] as RID)
			continue
		return maxf(pivot.distance_to(hit["position"] as Vector3) - wall_margin, 0.2)
	return distance


## A small white dot with a dark outline in the middle of the screen.
func _add_crosshair() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var outline := ColorRect.new()
	outline.color = Color(0.0, 0.0, 0.0, 0.6)
	outline.set_anchors_preset(Control.PRESET_CENTER)
	outline.offset_left = -3.0
	outline.offset_top = -3.0
	outline.offset_right = 3.0
	outline.offset_bottom = 3.0
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(outline)
	var dot := ColorRect.new()
	dot.color = Color.WHITE
	dot.size = Vector2(2.0, 2.0)
	dot.position = Vector2(2.0, 2.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.add_child(dot)
