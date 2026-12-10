class_name Player
extends CharacterBody3D
## Player character.
##
## Outside combat: free real-time WASD movement (relative to the camera).
## Combat is turn-based (see CombatManager). On the player's turn they can
## walk up to `move_range` meters (a ring on the ground shows what is left)
## and take one action: left-click an enemy to swing the sword (within
## `melee_range`) or right-click one to throw a fireball (within
## `fireball_range` and in line of sight). Space ends the turn; it also
## ends by itself once both movement and the action are used up.
##
## Attacks are d20 + `attack_bonus` against the enemy's armor class; a hit
## rolls the damage dice. Clicking an enemy outside combat starts a fight
## where the player goes first.
##
## Visuals come from `hero.glb` (the `Model` child): Idle, Run, Attack_Melee
## and Attack_Cast; the fireball leaves the left hand (`CastPoint`).

signal health_changed(current: float, maximum: float)
signal xp_changed(current: int, required: int, level: int)
signal died
## Emitted when the player's combat turn ends.
signal turn_ended
## Emitted when the remaining movement or the action changes on a turn.
signal turn_state_changed

enum Attack { MELEE, FIREBALL }

const FIREBALL_SCENE: PackedScene = preload("res://entities/fireball/fireball.tscn")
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
const RUN_THRESHOLD: float = 0.5
const ANIM_BLEND: float = 0.15
const FIREBALL_SPEED: float = 16.0

## Top horizontal speed, in m/s.
@export var speed: float = 6.0
@export var acceleration: float = 40.0
@export var deceleration: float = 60.0
@export var turn_speed: float = 14.0
@export var max_health: float = 50.0
## Enemy attacks must reach this to hit.
@export var armor_class: int = 14
@export var initiative_bonus: int = 2
## Added to the d20 for both attacks.
@export var attack_bonus: int = 6
## Meters the player can walk on each combat turn.
@export var move_range: float = 8.0
@export var melee_damage: String = "1d10+4"
## The sword reaches enemies within this horizontal distance, in m.
@export var melee_range: float = 2.2
@export var fireball_damage: String = "2d6+2"
@export var fireball_range: float = 15.0
@export var melee_anim_speed: float = 1.3
@export var cast_anim_speed: float = 1.4
## XP needed to go from level 1 to level 2.
@export var first_level_xp: int = 100
## Each level needs this many times the XP of the previous one.
@export var level_xp_growth: float = 1.25
## Health regained per second outside combat. A testing convenience until
## there are potions and rests.
@export var regen_out_of_combat: float = 3.0

var health: float
var level: int = 1
var xp: int = 0
var xp_to_next_level: int
var kills: int = 0
## Enemy under the mouse cursor, if any.
var hovered_enemy: Enemy
var in_combat: bool = false
var my_turn: bool = false
## Meters of movement left on this turn.
var move_left: float = 0.0
## True while this turn's action is still unused.
var action_left: bool = false

var _attack_anim: StringName = &""
var _attack_direction: Vector3 = Vector3.BACK
var _combat: CombatManager
var _flash_material: StandardMaterial3D
var _flash_tween: Tween
var _move_ring: MeshInstance3D
var _move_ring_mesh: TorusMesh

@onready var _model: Node3D = $Model
@onready var _anim: AnimationPlayer = _model.find_child("AnimationPlayer") as AnimationPlayer
@onready var _cast_point: Node3D = _model.find_child("CastPoint") as Node3D


func _ready() -> void:
	health = max_health
	xp_to_next_level = _xp_for_level(level)
	_combat = get_tree().get_first_node_in_group(&"combat") as CombatManager

	for anim_name: StringName in [ANIM_IDLE, ANIM_RUN]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play(ANIM_IDLE)

	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(HIT_FLASH_COLOR, 0.0)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _flash_material

	_build_move_ring()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input := Vector2.ZERO
	if _can_walk():
		input = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var target_velocity: Vector3 = _camera_relative(input) * speed
	var rate: float = acceleration if input != Vector2.ZERO else deceleration
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, rate * delta)
	if in_combat and my_turn:
		# Never step past what is left of this turn's movement.
		var step: float = horizontal.length() * delta
		if step > move_left and step > 0.0:
			horizontal *= move_left / step
	elif in_combat:
		horizontal = Vector3.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	var before: Vector3 = global_position
	move_and_slide()
	if in_combat and my_turn:
		var moved: float = Vector2(global_position.x - before.x, global_position.z - before.z).length()
		if moved > 0.0001:
			move_left = maxf(move_left - moved, 0.0)
			turn_state_changed.emit()
			_try_auto_end_turn()

	if not is_dead():
		_update_facing(delta)
		_update_animation()
		if not in_combat and health < max_health and regen_out_of_combat > 0.0:
			health = minf(health + regen_out_of_combat * delta, max_health)
			health_changed.emit(health, max_health)
	_update_move_ring()


func _process(_delta: float) -> void:
	_update_hover()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead():
		return
	if event.is_action_pressed(&"melee"):
		_try_attack(hovered_enemy, Attack.MELEE)
	elif event.is_action_pressed(&"cast"):
		_try_attack(hovered_enemy, Attack.FIREBALL)
	elif event.is_action_pressed(&"end_turn"):
		end_turn()


# ---------------------------------------------------------------- combat API

func enter_combat() -> void:
	in_combat = true
	my_turn = false
	velocity.x = 0.0
	velocity.z = 0.0


func exit_combat() -> void:
	in_combat = false
	var was_my_turn: bool = my_turn
	my_turn = false
	turn_state_changed.emit()
	if was_my_turn:
		turn_ended.emit()


func begin_turn() -> void:
	my_turn = true
	move_left = move_range
	action_left = true
	turn_state_changed.emit()


func end_turn() -> void:
	if not in_combat or not my_turn or _attack_anim != &"":
		return
	my_turn = false
	velocity.x = 0.0
	velocity.z = 0.0
	turn_state_changed.emit()
	turn_ended.emit()


## Hit chance (0..1) and range check for an attack on `enemy`, for the HUD.
func describe_attack(enemy: Enemy, kind: Attack) -> Dictionary:
	var distance: float = _horizontal_distance(enemy.global_position)
	var max_range: float = melee_range if kind == Attack.MELEE else fireball_range
	var in_range: bool = distance <= max_range
	if kind == Attack.FIREBALL and in_range:
		in_range = CombatManager.line_of_sight(get_world_3d(), _cast_origin(), enemy.get_aim_point())
	return {
		"chance": Dice.hit_chance(attack_bonus, enemy.armor_class),
		"damage": melee_damage if kind == Attack.MELEE else fireball_damage,
		"in_range": in_range,
		"distance": distance,
		"range": max_range,
	}


func take_damage(amount: float, _source_position: Vector3) -> void:
	if is_dead():
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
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


# ---------------------------------------------------------------- attacks

func _try_attack(enemy: Enemy, kind: Attack) -> void:
	if enemy == null or enemy.is_dead() or _attack_anim != &"" or _combat == null:
		return
	if in_combat and not my_turn:
		return
	var info: Dictionary = describe_attack(enemy, kind)
	if not info["in_range"]:
		var what: String = "the sword" if kind == Attack.MELEE else "a fireball"
		_combat.log_line("[color=#c0c0c0]Too far for %s (%.1f m, max %.1f m), or no line of sight.[/color]" % [
			what, info["distance"], info["range"]])
		return
	if not in_combat:
		# Attacking first: start the fight with the player's turn.
		var group: Array[Enemy] = [enemy]
		_combat.start_combat(group, true)
		if not my_turn:
			return
	if not action_left:
		_combat.log_line("[color=#c0c0c0]Your action is used up. Move, or press Space to end the turn.[/color]")
		return
	action_left = false
	turn_state_changed.emit()
	_perform_attack(enemy, kind)


func _perform_attack(enemy: Enemy, kind: Attack) -> void:
	var to_enemy: Vector3 = enemy.global_position - global_position
	to_enemy.y = 0.0
	if to_enemy.length_squared() > 0.0001:
		_attack_direction = to_enemy.normalized()
		_model.rotation.y = atan2(_attack_direction.x, _attack_direction.z)
	var anim_name: StringName = ANIM_MELEE if kind == Attack.MELEE else ANIM_CAST
	var play_speed: float = melee_anim_speed if kind == Attack.MELEE else cast_anim_speed
	var effect_time: float = (MELEE_HIT_TIME if kind == Attack.MELEE else CAST_RELEASE_TIME) / play_speed
	var length: float = _anim.get_animation(anim_name).length / play_speed
	_attack_anim = anim_name
	_anim.play(anim_name, ANIM_BLEND, play_speed)

	await _wait(effect_time)
	if kind == Attack.MELEE:
		_resolve_melee(enemy)
	else:
		await _resolve_fireball(enemy)
	await _wait(maxf(length - effect_time, 0.0))
	_attack_anim = &""
	_try_auto_end_turn()


func _resolve_melee(enemy: Enemy) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	var roll: Dictionary = Dice.attack(attack_bonus, enemy.armor_class)
	if roll["hit"]:
		var dmg: Dictionary = Dice.roll(melee_damage, roll["crit"])
		_combat.log_line("You hit %s with the sword: %s. Damage %s = [color=#ffd080]%d[/color]" % [
			enemy.display_name, roll["text"], dmg["text"], dmg["total"]])
		enemy.take_damage(float(dmg["total"]))
	else:
		_combat.log_line("You miss %s: %s" % [enemy.display_name, roll["text"]])


func _resolve_fireball(enemy: Enemy) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	var roll: Dictionary = Dice.attack(attack_bonus, enemy.armor_class)
	var origin: Vector3 = _cast_origin()
	var aim: Vector3 = enemy.get_aim_point()
	if not roll["hit"]:
		var side: Vector3 = (aim - origin).cross(Vector3.UP).normalized() * 0.9
		aim = aim + side + (aim - origin).normalized() * 4.0
	await _combat.fly_projectile(FIREBALL_SCENE, origin, aim, FIREBALL_SPEED)
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	if roll["hit"]:
		var dmg: Dictionary = Dice.roll(fireball_damage, roll["crit"])
		_combat.log_line("Your fireball hits %s: %s. Damage %s = [color=#ffd080]%d[/color]" % [
			enemy.display_name, roll["text"], dmg["text"], dmg["total"]])
		enemy.take_damage(float(dmg["total"]))
	else:
		_combat.log_line("Your fireball misses %s: %s" % [enemy.display_name, roll["text"]])


## Ends the turn by itself once nothing is left to do on it.
func _try_auto_end_turn() -> void:
	if in_combat and my_turn and not action_left and move_left <= 0.05 and _attack_anim == &"":
		end_turn()


# ---------------------------------------------------------------- helpers

func _can_walk() -> bool:
	if is_dead() or _attack_anim != &"":
		return false
	if in_combat:
		return my_turn and move_left > 0.0
	return true


func _cast_origin() -> Vector3:
	if _cast_point != null:
		return _cast_point.global_position
	return global_position + CAST_OFFSET


## Finds the living enemy under the mouse cursor and highlights it.
func _update_hover() -> void:
	var found: Enemy = null
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and not is_dead():
		var mouse: Vector2 = get_viewport().get_mouse_position()
		var from: Vector3 = camera.project_ray_origin(mouse)
		var to: Vector3 = from + camera.project_ray_normal(mouse) * 200.0
		var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			found = hit["collider"] as Enemy
			if found != null and found.is_dead():
				found = null
	if found != hovered_enemy:
		if is_instance_valid(hovered_enemy):
			hovered_enemy.set_hovered(false)
		hovered_enemy = found
		if found != null:
			found.set_hovered(true)


func _horizontal_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false, true).timeout


func _xp_for_level(for_level: int) -> int:
	return maxi(roundi(first_level_xp * pow(level_xp_growth, for_level - 1)), 1)


func _flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_material.albedo_color = HIT_FLASH_COLOR
	_flash_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_flash_tween.tween_property(_flash_material, "albedo_color:a", 0.0, 0.3)


func _die() -> void:
	my_turn = false
	_attack_anim = &""
	died.emit()
	_anim.pause()
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	tween.tween_property(_model, "rotation:x", -PI * 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_model, "position:y", 0.15, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Faces the attack direction during an attack, otherwise the movement direction.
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


func _update_animation() -> void:
	if _attack_anim != &"":
		return
	var moving: bool = Vector2(velocity.x, velocity.z).length() > RUN_THRESHOLD
	var wanted: StringName = ANIM_RUN if moving else ANIM_IDLE
	if _anim.current_animation != wanted:
		_anim.play(wanted, ANIM_BLEND)


## A flat ring on the ground around the player, sized to the movement left
## on this turn. Only shown on the player's combat turn.
func _build_move_ring() -> void:
	_move_ring_mesh = TorusMesh.new()
	_move_ring_mesh.rings = 48
	_move_ring_mesh.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.45, 0.8, 1.0, 0.7)
	_move_ring_mesh.material = material
	_move_ring = MeshInstance3D.new()
	_move_ring.mesh = _move_ring_mesh
	_move_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_move_ring.position.y = 0.04
	_move_ring.scale.y = 0.05
	_move_ring.visible = false
	add_child(_move_ring)


func _update_move_ring() -> void:
	var show: bool = in_combat and my_turn and move_left > 0.05
	_move_ring.visible = show
	if show:
		_move_ring_mesh.outer_radius = move_left + 0.06
		_move_ring_mesh.inner_radius = maxf(move_left - 0.06, 0.01)


## Rotates a 2D input vector by the camera's yaw, so "up" always means
## "away from the camera" on screen.
func _camera_relative(input: Vector2) -> Vector3:
	var direction := Vector3(input.x, 0.0, input.y)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return direction
	return direction.rotated(Vector3.UP, camera.global_rotation.y)
