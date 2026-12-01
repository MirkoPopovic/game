class_name Enemy
extends CharacterBody3D
## Enemy that walks straight toward the player (the first node in the
## "player" group). There is no pathfinding yet, so it slides along obstacles
## and can get stuck behind them. Once close enough it attacks: it leans back
## and glows (wind-up), then lunges forward and hits. The player can dodge by
## getting out of range during the wind-up. Has health and a health bar that
## always faces the camera; it is removed when its health reaches zero, and the
## player gets XP for the kill.

## Top horizontal speed, in m/s. Keep it below the player's so they can escape.
@export var speed: float = 3.5
## How fast the enemy changes its horizontal velocity, in m/s².
@export var acceleration: float = 20.0
## The enemy stops once it is this close to the player (horizontal distance, in m).
@export var stop_distance: float = 1.5
## Starting (and maximum) health.
@export var max_health: float = 100.0
## Health removed from the player per hit.
@export var attack_damage: float = 10.0
## The enemy starts an attack within this horizontal distance, in m.
## Keep it at or above `stop_distance`.
@export var attack_range: float = 2.0
## Seconds from the start of one attack to the start of the next.
@export var attack_cooldown: float = 1.2
## Length of the wind-up before the lunge, in seconds.
@export var windup_time: float = 0.35
## XP the player gets for killing this enemy.
@export var xp_reward: int = 20

## Height of the body's center above the node origin; projectiles aim here.
const AIM_HEIGHT: float = 1.0
const WINDUP_COLOR := Color(1.0, 0.6, 0.25)
## How far the body mesh leans back during the wind-up and lunges forward, in m.
const WINDUP_OFFSET: float = 0.35
const LUNGE_OFFSET: float = 0.6
## The lunge still lands if the player is at most this far beyond `attack_range`.
const HIT_TOLERANCE: float = 0.3

var _target: Player
var _health: float
var _attack_cooldown_left: float = 0.0
var _attacking: bool = false
var _material: StandardMaterial3D
var _base_color: Color
var _mesh_rest_position: Vector3

@onready var _body_mesh: MeshInstance3D = $MeshInstance3D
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
	_target = get_tree().get_first_node_in_group(&"player") as Player
	_health = max_health
	# The mesh's material is shared by every enemy; take a copy so the
	# wind-up glow only tints this one.
	_material = (_body_mesh.mesh as PrimitiveMesh).material.duplicate() as StandardMaterial3D
	_base_color = _material.albedo_color
	_body_mesh.material_override = _material
	_mesh_rest_position = _body_mesh.position
	_update_health_bar()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)
	var target_velocity := Vector3.ZERO
	if _has_live_target() and not _attacking:
		var to_target: Vector3 = _target.global_position - global_position
		to_target.y = 0.0
		var distance: float = to_target.length()
		if distance > stop_distance:
			target_velocity = to_target.normalized() * speed
		if distance <= attack_range and _attack_cooldown_left <= 0.0:
			_start_attack(to_target.normalized())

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
		if is_instance_valid(_target):
			_target.register_kill(xp_reward)
		queue_free()


func is_dead() -> bool:
	return _health <= 0.0 or is_queued_for_deletion()


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * AIM_HEIGHT


func _has_live_target() -> bool:
	return is_instance_valid(_target) and not _target.is_dead()


## Plays the attack on the body mesh only (the collider stays put):
## lean back and glow, lunge forward and hit, then return to rest.
func _start_attack(direction: Vector3) -> void:
	_attacking = true
	_attack_cooldown_left = attack_cooldown
	var local_direction: Vector3 = global_basis.inverse() * direction

	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(_body_mesh, "position", _mesh_rest_position - local_direction * WINDUP_OFFSET, windup_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_material, "albedo_color", WINDUP_COLOR, windup_time)
	tween.tween_property(_body_mesh, "position", _mesh_rest_position + local_direction * LUNGE_OFFSET, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_land_hit)
	tween.tween_property(_body_mesh, "position", _mesh_rest_position, 0.25) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_material, "albedo_color", _base_color, 0.25)
	tween.tween_callback(_end_attack)


func _land_hit() -> void:
	if not _has_live_target():
		return
	var to_target: Vector3 = _target.global_position - global_position
	to_target.y = 0.0
	if to_target.length() <= attack_range + HIT_TOLERANCE:
		_target.take_damage(attack_damage, global_position)


func _end_attack() -> void:
	_attacking = false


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
