class_name Player
extends CharacterBody3D
## Player character: camera-relative WASD movement with acceleration and gravity.
## Left mouse button swings the sword at enemies in front; right mouse button
## casts a fireball toward the crosshair (the third-person camera's center).
## Enemies hit it and remove health; kills give XP, and enough XP raises the
## level. At zero health it falls over and stops moving and casting.
##
## Visuals come from `hero.glb` (the `Model` child): Idle and Run play while
## moving. Attack_Melee deals its damage when the swing passes the front, and
## Attack_Cast releases the fireball from the left hand (`CastPoint`) at the
## moment the arm is thrown forward. The player turns toward the crosshair for
## every attack. Attacks only work while the camera has captured the mouse, so
## the click that captures it doesn't also attack.

signal health_changed(current: float, maximum: float)
signal xp_changed(current: int, required: int, level: int)
signal died

const FIREBALL_SCENE: PackedScene = preload("res://entities/fireball/fireball.tscn")
## Fallback spawn point, relative to the player's origin (its feet), used if
## the model has no `CastPoint` node.
const CAST_OFFSET := Vector3(0.0, 1.2, 0.0)
const HIT_FLASH_COLOR := Color(1.0, 0.15, 0.15, 0.6)

const ANIM_IDLE := &"Idle"
const ANIM_RUN := &"Run"
const ANIM_CAST := &"Attack_Cast"
const ANIM_MELEE := &"Attack_Melee"
## Seconds into Attack_Cast (at normal speed) where the hand is thrown forward.
const CAST_RELEASE_TIME: float = 0.46
## Seconds into Attack_Melee (at normal speed) where the sword passes the front.
const MELEE_HIT_TIME: float = 0.42
## Horizontal speed above which the Run animation plays, in m/s.
const RUN_THRESHOLD: float = 0.5
## Cross-fade between animations, in seconds.
const ANIM_BLEND: float = 0.15

## Top horizontal speed, in m/s.
@export var speed: float = 6.0
## How fast the player reaches top speed while input is held, in m/s².
@export var acceleration: float = 40.0
## How fast the player stops once input is released, in m/s².
@export var deceleration: float = 60.0
## Seconds between two fireballs while the right mouse button is held.
@export var cast_interval: float = 0.8
## Playback speed of the Attack_Cast animation. Higher means the fireball
## leaves the hand sooner after the click.
@export var cast_anim_speed: float = 1.8
## Seconds between two sword swings while the left mouse button is held.
@export var melee_interval: float = 0.6
## Playback speed of the Attack_Melee animation.
@export var melee_anim_speed: float = 1.5
## Health removed from each enemy the sword hits.
@export var melee_damage: float = 40.0
## The sword reaches enemies within this horizontal distance, in m.
@export var melee_range: float = 2.6
## Width of the swing in front of the player, in degrees.
@export var melee_arc_degrees: float = 140.0
## How fast the model turns toward where it moves or aims (higher is snappier).
@export var turn_speed: float = 14.0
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
var _melee_cooldown: float = 0.0
## The attack animation playing right now (empty when none is).
var _attack_anim: StringName = &""
## Seconds until the attack's effect (fireball or sword hit); negative once done.
var _effect_left: float = -1.0
## Seconds until the attack animation ends.
var _attack_time_left: float = 0.0
## Horizontal direction toward the crosshair when the attack started.
var _attack_direction: Vector3 = Vector3.BACK
var _flash_material: StandardMaterial3D
var _flash_tween: Tween

@onready var _model: Node3D = $Model
@onready var _anim: AnimationPlayer = _model.find_child("AnimationPlayer") as AnimationPlayer
@onready var _cast_point: Node3D = _model.find_child("CastPoint") as Node3D


func _ready() -> void:
	health = max_health
	xp_to_next_level = _xp_for_level(level)

	for anim_name: StringName in [ANIM_IDLE, ANIM_RUN]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play(ANIM_IDLE)

	# Hit flash: a transparent red overlay on every mesh of the model, faded
	# in and out, so the model's own materials are never touched.
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(HIT_FLASH_COLOR, 0.0)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _flash_material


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
		_update_attacks(delta)
		_update_facing(delta)
		_update_animation()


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
	_flash_material.albedo_color = HIT_FLASH_COLOR
	_flash_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_flash_tween.tween_property(_flash_material, "albedo_color:a", 0.0, 0.3)


## Freezes the animation and tips the model over onto its back.
func _die() -> void:
	died.emit()
	_attack_anim = &""
	_anim.pause()
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	tween.tween_property(_model, "rotation:x", -PI * 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_model, "position:y", 0.15, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Counts down the cooldowns, finishes the attack in progress (firing or
## hitting at the right frame), and starts a new one when a mouse button is
## held. The sword (left) wins if both are held.
func _update_attacks(delta: float) -> void:
	_cast_cooldown = maxf(_cast_cooldown - delta, 0.0)
	_melee_cooldown = maxf(_melee_cooldown - delta, 0.0)

	if _attack_anim != &"":
		if _effect_left >= 0.0:
			_effect_left -= delta
			if _effect_left < 0.0:
				if _attack_anim == ANIM_CAST:
					_spawn_fireball()
				else:
					_melee_hit()
		_attack_time_left -= delta
		if _attack_time_left <= 0.0:
			_attack_anim = &""
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if _melee_cooldown <= 0.0 and Input.is_action_pressed(&"melee"):
		_melee_cooldown = melee_interval
		_start_attack(ANIM_MELEE, melee_anim_speed, MELEE_HIT_TIME)
	elif _cast_cooldown <= 0.0 and Input.is_action_pressed(&"cast"):
		_cast_cooldown = cast_interval
		_start_attack(ANIM_CAST, cast_anim_speed, CAST_RELEASE_TIME)


func _start_attack(anim_name: StringName, anim_speed: float, effect_time: float) -> void:
	var play_speed: float = maxf(anim_speed, 0.01)
	_attack_anim = anim_name
	_effect_left = effect_time / play_speed
	_attack_time_left = _anim.get_animation(anim_name).length / play_speed
	var aim: Vector3 = _view_forward()
	aim.y = 0.0
	if aim.length_squared() > 0.0001:
		_attack_direction = aim.normalized()
	# Snap to the target straight away so the swing or throw goes where the
	# crosshair is, even if the player was running the other way.
	_model.rotation.y = atan2(_attack_direction.x, _attack_direction.z)
	_anim.play(anim_name, ANIM_BLEND, play_speed)


func _spawn_fireball() -> void:
	var origin: Vector3 = global_position + CAST_OFFSET
	if _cast_point != null:
		origin = _cast_point.global_position
	var forward: Vector3 = _view_forward()
	var direction: Vector3 = (_crosshair_point() - origin).normalized()
	# Something between the camera and the hand (an enemy right behind the
	# player, a point too close) would send it sideways or backward: then
	# just fly where the camera looks.
	if direction.dot(forward) < 0.3:
		direction = forward
	var fireball := FIREBALL_SCENE.instantiate() as Fireball
	fireball.direction = direction.normalized()
	get_parent().add_child(fireball)
	fireball.global_position = origin
	fireball.reset_physics_interpolation()


## Damages every living enemy within `melee_range` and inside the swing's arc
## around the attack direction.
func _melee_hit() -> void:
	var half_arc_cos: float = cos(deg_to_rad(melee_arc_degrees) * 0.5)
	for node: Node in get_tree().get_nodes_in_group(&"enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead():
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		var distance: float = offset.length()
		if distance > melee_range:
			continue
		if distance > 0.3 and offset.normalized().dot(_attack_direction) < half_arc_cos:
			continue
		enemy.take_damage(melee_damage)


## Keeps facing the attack direction during an attack, otherwise turns toward
## the direction of movement. The model faces +Z.
func _update_facing(delta: float) -> void:
	var look := Vector3.ZERO
	if _attack_anim != &"":
		look = _attack_direction
	else:
		look = Vector3(velocity.x, 0.0, velocity.z)
		if look.length() < RUN_THRESHOLD:
			look = Vector3.ZERO
	if look == Vector3.ZERO:
		return
	var target_yaw: float = atan2(look.x, look.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


## Plays Idle or Run, unless an attack is in progress.
func _update_animation() -> void:
	if _attack_anim != &"":
		return
	var moving: bool = Vector2(velocity.x, velocity.z).length() > RUN_THRESHOLD
	var wanted: StringName = ANIM_RUN if moving else ANIM_IDLE
	if _anim.current_animation != wanted:
		_anim.play(wanted, ANIM_BLEND)


## Where the camera looks (or the model faces, without a camera).
func _view_forward() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return _model.global_basis.z
	return -camera.global_basis.z


## The world point under the camera's crosshair. Without a third-person
## camera it falls back to a point straight ahead of the model.
func _crosshair_point() -> Vector3:
	var camera := get_viewport().get_camera_3d() as FollowCamera
	if camera == null:
		return global_position + CAST_OFFSET + _model.global_basis.z * 10.0
	return camera.get_aim_point(100.0, [get_rid()])


## Rotates a 2D input vector by the active camera's yaw, so "up" always means
## "away from the camera" on screen. Falls back to world axes without a camera.
func _camera_relative(input: Vector2) -> Vector3:
	var direction := Vector3(input.x, 0.0, input.y)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return direction
	return direction.rotated(Vector3.UP, camera.global_rotation.y)
