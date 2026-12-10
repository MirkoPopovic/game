class_name Enemy
extends CharacterBody3D
## Melee enemy (the brute) and base class for the other enemy types.
##
## Walks straight toward the player (the first node in the "player" group);
## there is no pathfinding yet, so it slides along obstacles and can get stuck
## behind them. Once close enough it attacks: the Attack animation winds up
## (the model glows orange as a warning) and the hit lands at `attack_hit_time`.
## The player can dodge by getting out of range before that. Has health and a
## health bar that always faces the camera. At zero health it plays Death,
## stops colliding, gives the player XP and is removed a moment later.
##
## The look comes from the `Model` child (an imported .glb) with the
## animations Idle, Run, Attack and Death. Subclasses (like RangedEnemy)
## override `_wants_to_move`, `_can_attack` and `_attack_effect`.

## Emitted once, the moment the enemy's health reaches zero.
signal died

const ANIM_IDLE := &"Idle"
const ANIM_RUN := &"Run"
const ANIM_ATTACK := &"Attack"
const ANIM_DEATH := &"Death"
const ANIM_BLEND: float = 0.15
## Horizontal speed above which the Run animation plays, in m/s.
const RUN_THRESHOLD: float = 0.4
const WINDUP_COLOR := Color(1.0, 0.55, 0.15, 0.55)
const HURT_COLOR := Color(1.0, 1.0, 1.0, 0.5)
## The hit still lands if the player is at most this far beyond `attack_range`.
const HIT_TOLERANCE: float = 0.3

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
## Keep it at or above the Attack animation's length.
@export var attack_cooldown: float = 1.2
## Seconds into the Attack animation where the hit (or the cast) happens.
@export var attack_hit_time: float = 0.46
## Show the orange wind-up glow before the hit.
@export var telegraph_attack: bool = true
## XP the player gets for killing this enemy.
@export var xp_reward: int = 20
## Height of the body's center above the node origin; projectiles aim here.
@export var aim_height: float = 0.8
## How fast the model turns toward where it moves or attacks.
@export var turn_speed: float = 10.0
## Seconds the body stays on the ground after the Death animation ends.
@export var corpse_time: float = 1.5

var _target: Player
var _health: float
var _attack_cooldown_left: float = 0.0
var _attacking: bool = false
## Seconds until the attack's hit or cast; negative once it happened.
var _effect_left: float = -1.0
## Seconds until the Attack animation ends.
var _attack_time_left: float = 0.0
var _overlay: StandardMaterial3D
var _overlay_tween: Tween

@onready var _model: Node3D = $Model
@onready var _anim: AnimationPlayer = _model.find_child("AnimationPlayer") as AnimationPlayer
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
	_update_health_bar()

	for anim_name: StringName in [ANIM_IDLE, ANIM_RUN]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play(ANIM_IDLE)
	# Start the idle at a random point so a group of enemies doesn't move in sync.
	_anim.seek(randf() * _anim.current_animation_length, true)

	# Wind-up glow and hurt flash: a transparent overlay on every mesh of this
	# enemy's model, faded in and out, so the shared imported materials are
	# never touched.
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(WINDUP_COLOR, 0.0)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _overlay


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)
	if _attacking:
		_update_attack(delta)

	var target_velocity := Vector3.ZERO
	var look := Vector3.ZERO
	if _has_live_target():
		var to_target: Vector3 = _target.global_position - global_position
		to_target.y = 0.0
		var distance: float = to_target.length()
		look = to_target
		if not _attacking:
			if _wants_to_move(distance):
				target_velocity = to_target.normalized() * speed
			if _can_attack(distance) and _attack_cooldown_left <= 0.0:
				_start_attack()

	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()

	if look != Vector3.ZERO:
		var target_yaw: float = atan2(look.x, look.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
	_update_animation()
	_face_health_bar_to_camera()


func take_damage(amount: float) -> void:
	if is_dead():
		return
	_health = maxf(_health - amount, 0.0)
	_update_health_bar()
	if _health <= 0.0:
		_die()
	else:
		_flash(HURT_COLOR, 0.0, 0.15)


func is_dead() -> bool:
	return _health <= 0.0 or is_queued_for_deletion()


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * aim_height


## True while the enemy should walk toward the player, `distance` meters away.
func _wants_to_move(distance: float) -> bool:
	return distance > stop_distance


## True when an attack may start against the player `distance` meters away.
func _can_attack(distance: float) -> bool:
	return distance <= attack_range


## What the attack does at `attack_hit_time`: the melee hit.
func _attack_effect() -> void:
	if not _has_live_target():
		return
	var to_target: Vector3 = _target.global_position - global_position
	to_target.y = 0.0
	if to_target.length() <= attack_range + HIT_TOLERANCE:
		_target.take_damage(attack_damage, global_position)


func _has_live_target() -> bool:
	return is_instance_valid(_target) and not _target.is_dead()


func _start_attack() -> void:
	_attacking = true
	_attack_cooldown_left = attack_cooldown
	_effect_left = attack_hit_time
	_attack_time_left = _anim.get_animation(ANIM_ATTACK).length
	_anim.play(ANIM_ATTACK, ANIM_BLEND)
	if telegraph_attack:
		_flash(Color(WINDUP_COLOR, 0.0), WINDUP_COLOR.a, attack_hit_time, true)


func _update_attack(delta: float) -> void:
	if _effect_left >= 0.0:
		_effect_left -= delta
		if _effect_left < 0.0:
			if telegraph_attack:
				_flash(WINDUP_COLOR, 0.0, 0.2)
			_attack_effect()
	_attack_time_left -= delta
	if _attack_time_left <= 0.0:
		_attacking = false


## Fades the overlay from `color` (its alpha ignored when `fade_in`) to
## `to_alpha` over `duration` seconds.
func _flash(color: Color, to_alpha: float, duration: float, fade_in: bool = false) -> void:
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay.albedo_color = Color(color, 0.0) if fade_in else color
	_overlay_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_overlay_tween.tween_property(_overlay, "albedo_color:a", to_alpha, duration)


func _update_animation() -> void:
	if _attacking:
		return
	var moving: bool = Vector2(velocity.x, velocity.z).length() > RUN_THRESHOLD
	var wanted: StringName = ANIM_RUN if moving else ANIM_IDLE
	if _anim.current_animation != wanted:
		_anim.play(wanted, ANIM_BLEND)


## Plays Death, stops colliding and counting as an enemy, gives the player
## XP, and frees the body after the animation plus `corpse_time`.
func _die() -> void:
	_attacking = false
	remove_from_group(&"enemy")
	collision_layer = 0
	collision_mask = 1
	_health_bar.visible = false
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay.albedo_color.a = 0.0
	velocity = Vector3.ZERO
	set_physics_process(false)
	_anim.play(ANIM_DEATH, ANIM_BLEND)
	if is_instance_valid(_target):
		_target.register_kill(xp_reward)
	died.emit()
	var linger: float = _anim.get_animation(ANIM_DEATH).length + corpse_time
	get_tree().create_timer(linger, false, true).timeout.connect(queue_free)


## Shrinks the fill quad from the right, keeping its left edge in place.
func _update_health_bar() -> void:
	var ratio: float = clampf(_health / max_health, 0.0, 1.0)
	_health_fill.visible = ratio > 0.0
	if ratio > 0.0:
		_health_fill.scale.x = ratio
		_health_fill.position.x = -(1.0 - ratio) * _fill_width * 0.5


## Done in the physics tick (not _process) so it plays well with physics
## interpolation.
func _face_health_bar_to_camera() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_health_bar.global_basis = camera.global_basis
