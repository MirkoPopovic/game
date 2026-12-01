class_name Enemy
extends CharacterBody3D
## Enemy that walks straight toward the player (the first node in the
## "player" group). There is no pathfinding yet, so it slides along obstacles
## and can get stuck behind them. Has health and a health bar that always
## faces the camera; it is removed when its health reaches zero.

## Top horizontal speed, in m/s. Keep it below the player's so they can escape.
@export var speed: float = 3.5
## How fast the enemy changes its horizontal velocity, in m/s².
@export var acceleration: float = 20.0
## The enemy stops once it is this close to the player (horizontal distance, in m).
@export var stop_distance: float = 1.5
## Starting (and maximum) health.
@export var max_health: float = 100.0

## Height of the body's center above the node origin; projectiles aim here.
const AIM_HEIGHT: float = 1.0

var _target: Node3D
var _health: float

@onready var _health_bar: Node3D = $HealthBar
@onready var _health_fill: MeshInstance3D = $HealthBar/Fill
@onready var _fill_width: float = (_health_fill.mesh as QuadMesh).size.x


## Returns the living enemy closest to `from` within `max_distance` meters,
## or null if there is none.
static func find_nearest(tree: SceneTree, from: Vector3, max_distance: float = INF) -> Enemy:
	var nearest: Enemy = null
	var best_distance_sq: float = max_distance * max_distance
	for node: Node in tree.get_nodes_in_group(&"enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead():
			continue
		var distance_sq: float = from.distance_squared_to(enemy.global_position)
		if distance_sq < best_distance_sq:
			best_distance_sq = distance_sq
			nearest = enemy
	return nearest


func _ready() -> void:
	_target = get_tree().get_first_node_in_group(&"player") as Node3D
	_health = max_health
	_update_health_bar()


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
	_face_health_bar_to_camera()


func take_damage(amount: float) -> void:
	if is_dead():
		return
	_health = maxf(_health - amount, 0.0)
	_update_health_bar()
	if _health <= 0.0:
		queue_free()


func is_dead() -> bool:
	return _health <= 0.0 or is_queued_for_deletion()


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * AIM_HEIGHT


## Shrinks the fill quad from the right, keeping its left edge in place.
func _update_health_bar() -> void:
	var ratio: float = clampf(_health / max_health, 0.0, 1.0)
	_health_fill.visible = ratio > 0.0
	if ratio > 0.0:
		_health_fill.scale.x = ratio
		_health_fill.position.x = -(1.0 - ratio) * _fill_width * 0.5


## Done in the physics tick (not _process) so it plays well with physics
## interpolation. The camera angle is fixed, so this is cheap and stable.
func _face_health_bar_to_camera() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_health_bar.global_basis = camera.global_basis
