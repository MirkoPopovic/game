class_name Player
extends CharacterBody3D
## Player character: camera-relative WASD movement with acceleration and gravity.
## Automatically casts a homing fireball at the nearest enemy in range.
## Enemies hit it and remove health; kills give XP, and enough XP raises the
## level. At zero health it falls over and stops moving and casting.

signal health_changed(current: float, maximum: float)
signal xp_changed(current: int, required: int, level: int)
signal died

const FIREBALL_SCENE: PackedScene = preload("res://entities/fireball/fireball.tscn")
## Where fireballs spawn, relative to the player's origin (its feet).
const CAST_OFFSET := Vector3(0.0, 1.2, 0.0)
const HIT_FLASH_COLOR := Color(1.0, 0.15, 0.15)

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
## Starting (and maximum) health.
@export var max_health: float = 100.0
## Speed of the shove away from an enemy that hits the player, in m/s.
@export var knockback_speed: float = 7.0
## XP needed to go from level 1 to level 2.
@export var first_level_xp: int = 100
## Each level needs this many times the XP of the previous one.
@export var level_xp_growth: float = 1.25

var health: float
var level: int = 1
## XP collected toward the next level.
var xp: int = 0
var xp_to_next_level: int
var kills: int = 0

var _cast_cooldown: float = 0.0
var _material: StandardMaterial3D
var _base_color: Color
var _flash_tween: Tween

@onready var _mesh: MeshInstance3D = $MeshInstance3D


func _ready() -> void:
	health = max_health
	xp_to_next_level = _xp_for_level(level)
	# Own copy of the material, so the hit flash only tints this player and
	# never carries over into the next run after a restart.
	_material = (_mesh.mesh as PrimitiveMesh).material.duplicate() as StandardMaterial3D
	_base_color = _material.albedo_color
	_mesh.material_override = _material


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input := Vector2.ZERO
	if not is_dead():
		input = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var target_velocity: Vector3 = _camera_relative(input) * speed
	var rate: float = acceleration if input != Vector2.ZERO else deceleration

	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()
	if not is_dead():
		_update_casting(delta)


## Removes health, flashes red and shoves the player away from `source_position`.
func take_damage(amount: float, source_position: Vector3) -> void:
	if is_dead():
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)

	var away: Vector3 = global_position - source_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		velocity += away.normalized() * knockback_speed
	_flash()

	if is_dead():
		_die()


func is_dead() -> bool:
	return health <= 0.0


## Called by an enemy when it dies.
func register_kill(xp_reward: int) -> void:
	kills += 1
	xp += xp_reward
	while xp >= xp_to_next_level:
		xp -= xp_to_next_level
		level += 1
		xp_to_next_level = _xp_for_level(level)
	xp_changed.emit(xp, xp_to_next_level, level)


func _xp_for_level(for_level: int) -> int:
	return maxi(roundi(first_level_xp * pow(level_xp_growth, for_level - 1)), 1)


func _flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_material.albedo_color = HIT_FLASH_COLOR
	_flash_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_flash_tween.tween_property(_material, "albedo_color", _base_color, 0.3)


## Tips the capsule over onto its side (radius 0.5, so its center ends at 0.5 m).
func _die() -> void:
	died.emit()
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	tween.tween_property(_mesh, "rotation:z", PI * 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_mesh, "position:y", 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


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
