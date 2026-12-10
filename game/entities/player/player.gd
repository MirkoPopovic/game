class_name Player
extends CharacterBody3D
## Player character.
##
## Moving: right-click the ground to walk there (WASD also works). Outside
## combat movement is free and real-time. Combat is turn-based (see
## CombatManager): on the player's turn they can walk up to `move_range`
## meters (a blue ring shows what is left; hovering the ground previews the
## path and its length) and take one action.
##
## Attacking: choose an attack in the action bar (or press 1 / 2), then
## left-click an enemy. The sword reaches `melee_range`; the fireball reaches
## `fireball_range` and needs a clear shot: if an enemy or an obstacle is in
## the way, the attack doesn't happen and a message says what blocks it.
## While an attack is chosen, an orange ring shows its range. Esc cancels.
##
## Attacks are d20 + `attack_bonus` against the enemy's armor class; a hit
## rolls the damage dice. Attacking an enemy outside combat starts a fight
## where the player goes first. Space ends the turn; it also ends by itself
## once both movement and the action are used up.
##
## Visuals come from `hero.glb` (the `Model` child): Idle, Run, Attack_Melee
## and Attack_Cast; the fireball leaves the left hand (`CastPoint`).

signal health_changed(current: float, maximum: float)
signal xp_changed(current: int, required: int, level: int)
signal died
## Emitted when the player's combat turn ends.
signal turn_ended
## Emitted when movement left, the action or the chosen attack changes.
signal turn_state_changed

enum Attack { MELEE, FIREBALL }
const NO_ATTACK: int = -1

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
const MOVE_COLOR := Color(0.45, 0.8, 1.0, 0.75)
const TOO_FAR_COLOR := Color(1.0, 0.4, 0.35, 0.75)
const RANGE_COLOR := Color(1.0, 0.6, 0.15, 0.6)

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
## The attack chosen in the action bar (an Attack value), or NO_ATTACK.
var selected_attack: int = NO_ATTACK
## Path preview on the player's turn: {"visible": bool, "distance": float, "reachable": bool}.
var move_preview: Dictionary = {"visible": false, "distance": 0.0, "reachable": true}

var _attack_anim: StringName = &""
var _attack_direction: Vector3 = Vector3.BACK
var _combat: CombatManager
var _flash_material: StandardMaterial3D
var _flash_tween: Tween
var _move_ring: MeshInstance3D
var _move_ring_mesh: TorusMesh
var _range_ring: MeshInstance3D
var _range_ring_mesh: TorusMesh
var _path_line: MeshInstance3D
var _path_mesh: ImmediateMesh
var _path_material: StandardMaterial3D
var _has_move_target: bool = false
var _move_target: Vector3
var _mouse_ground: Vector3
var _mouse_on_ground: bool = false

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

	var move_ring: Array = _make_ring(MOVE_COLOR)
	_move_ring = move_ring[0]
	_move_ring_mesh = move_ring[1]
	var range_ring: Array = _make_ring(RANGE_COLOR)
	_range_ring = range_ring[0]
	_range_ring_mesh = range_ring[1]
	_build_path_line()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var direction := Vector3.ZERO
	if _can_walk():
		var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if input != Vector2.ZERO:
			_has_move_target = false
			direction = _camera_relative(input)
		elif _has_move_target:
			var to_target: Vector3 = _move_target - global_position
			to_target.y = 0.0
			if to_target.length() <= 0.15:
				_has_move_target = false
			else:
				# Slow down over the last stretch so it stops on the spot.
				direction = to_target.normalized() * minf(1.0, to_target.length() / 0.6)
	else:
		_has_move_target = false
	var target_velocity: Vector3 = direction * speed
	var rate: float = acceleration if direction != Vector3.ZERO else deceleration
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
			if move_left <= 0.05:
				_has_move_target = false
			_try_auto_end_turn()

	if not is_dead():
		_update_facing(delta)
		_update_animation()
		if not in_combat and health < max_health and regen_out_of_combat > 0.0:
			health = minf(health + regen_out_of_combat * delta, max_health)
			health_changed.emit(health, max_health)
	_update_rings()


func _process(_delta: float) -> void:
	_update_mouse()
	_update_path_preview()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead():
		return
	if event.is_action_pressed(&"click"):
		if selected_attack != NO_ATTACK and hovered_enemy != null:
			_try_attack(hovered_enemy, selected_attack)
		elif hovered_enemy != null and _combat != null:
			_combat.notify("Choose an attack first: the buttons below, or 1 / 2")
	elif event.is_action_pressed(&"move_to"):
		if _mouse_on_ground and hovered_enemy == null:
			_move_target = _mouse_ground
			_has_move_target = true
	elif event.is_action_pressed(&"ui_cancel"):
		select_attack(NO_ATTACK)
	elif event.is_action_pressed(&"end_turn"):
		end_turn()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: Key = (event as InputEventKey).physical_keycode
		if key == KEY_1:
			select_attack(Attack.MELEE)
		elif key == KEY_2:
			select_attack(Attack.FIREBALL)


# ---------------------------------------------------------------- combat API

## Chooses an attack in the action bar; choosing the same one again cancels it.
func select_attack(kind: int) -> void:
	if kind != NO_ATTACK and kind == selected_attack:
		kind = NO_ATTACK
	if kind != NO_ATTACK:
		if in_combat and not my_turn:
			_notify("Wait for your turn")
			return
		if in_combat and not action_left:
			_notify("Your action is used up this turn")
			return
	selected_attack = kind
	turn_state_changed.emit()


func enter_combat() -> void:
	in_combat = true
	my_turn = false
	_has_move_target = false
	velocity.x = 0.0
	velocity.z = 0.0
	turn_state_changed.emit()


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
	_has_move_target = false
	selected_attack = NO_ATTACK
	velocity.x = 0.0
	velocity.z = 0.0
	turn_state_changed.emit()
	turn_ended.emit()


## What an attack on `enemy` would be like, for the HUD and the checks:
## {"chance", "damage", "in_range", "distance", "range", "blocker"}.
## "blocker" is the name of what blocks the shot, or "" when it is clear.
func describe_attack(enemy: Enemy, kind: int) -> Dictionary:
	var distance: float = _horizontal_distance(enemy.global_position)
	var max_range: float = melee_range if kind == Attack.MELEE else fireball_range
	var blocker: String = ""
	if kind == Attack.FIREBALL:
		var hit: Object = CombatManager.shot_blocker(get_world_3d(), _cast_origin(), enemy.get_aim_point(), self, enemy)
		if hit != null:
			blocker = CombatManager.describe_blocker(hit)
	return {
		"chance": Dice.hit_chance(attack_bonus, enemy.armor_class),
		"damage": melee_damage if kind == Attack.MELEE else fireball_damage,
		"in_range": distance <= max_range,
		"distance": distance,
		"range": max_range,
		"blocker": blocker,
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

func _try_attack(enemy: Enemy, kind: int) -> void:
	if enemy == null or enemy.is_dead() or _attack_anim != &"" or _combat == null:
		return
	if in_combat and not my_turn:
		_notify("Wait for your turn")
		return
	if in_combat and not action_left:
		_notify("Your action is used up this turn")
		return
	var info: Dictionary = describe_attack(enemy, kind)
	var what: String = "Sword" if kind == Attack.MELEE else "Fireball"
	if not info["in_range"]:
		_notify("%s: %s is out of range (%.1f m, max %.0f m)" % [what, enemy.display_name, info["distance"], info["range"]])
		return
	if info["blocker"] != "":
		_notify("Can't throw a fireball: %s is in the way" % info["blocker"])
		return
	if not in_combat:
		# Attacking first: start the fight with the player's turn.
		var group: Array[Enemy] = [enemy]
		_combat.start_combat(group, true)
		if not my_turn:
			return
	action_left = false
	selected_attack = NO_ATTACK
	_has_move_target = false
	turn_state_changed.emit()
	_perform_attack(enemy, kind)


func _perform_attack(enemy: Enemy, kind: int) -> void:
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
	var dmg: Dictionary = Dice.roll(melee_damage, roll["crit"]) if roll["hit"] else {}
	_combat.report_attack("You", enemy.display_name, roll, dmg)
	if roll["hit"]:
		_combat.log_line("You hit %s with the sword: %s. Damage %s = [color=#ffd080]%d[/color]" % [
			enemy.display_name, roll["text"], dmg["text"], dmg["total"]])
		enemy.take_damage(float(dmg["total"]))
	else:
		_combat.log_line("You miss %s: %s" % [enemy.display_name, roll["text"]])


func _resolve_fireball(enemy: Enemy) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	var roll: Dictionary = Dice.attack(attack_bonus, enemy.armor_class)
	var dmg: Dictionary = Dice.roll(fireball_damage, roll["crit"]) if roll["hit"] else {}
	_combat.report_attack("You", enemy.display_name, roll, dmg)
	var origin: Vector3 = _cast_origin()
	var aim: Vector3 = enemy.get_aim_point()
	if not roll["hit"]:
		var side: Vector3 = (aim - origin).cross(Vector3.UP).normalized() * 0.9
		aim = aim + side + (aim - origin).normalized() * 4.0
	await _combat.fly_projectile(FIREBALL_SCENE, origin, aim, FIREBALL_SPEED)
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	if roll["hit"]:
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

func _notify(text: String) -> void:
	if _combat != null:
		_combat.notify(text)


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


## Finds the living enemy under the mouse cursor (and highlights it) and the
## point on the ground under the cursor.
func _update_mouse() -> void:
	var found: Enemy = null
	_mouse_on_ground = false
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and not is_dead():
		var mouse: Vector2 = get_viewport().get_mouse_position()
		var from: Vector3 = camera.project_ray_origin(mouse)
		var dir: Vector3 = camera.project_ray_normal(mouse)
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0, 0xFFFFFFFF, [get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			found = hit["collider"] as Enemy
			if found != null and found.is_dead():
				found = null
		var ground: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
		if ground != null:
			_mouse_ground = ground as Vector3
			_mouse_on_ground = true
	if found != hovered_enemy:
		if is_instance_valid(hovered_enemy):
			hovered_enemy.set_hovered(false)
		hovered_enemy = found
		if found != null:
			found.set_hovered(true)


## On the player's turn, a line from the player to the ground under the
## cursor: blue if it can be walked this turn, red if it is too far.
func _update_path_preview() -> void:
	var show: bool = in_combat and my_turn and _mouse_on_ground and hovered_enemy == null \
			and selected_attack == NO_ATTACK and _attack_anim == &"" and move_left > 0.05
	_path_line.visible = show
	move_preview["visible"] = show
	if not show:
		return
	var start := Vector3(global_position.x, 0.06, global_position.z)
	var end := Vector3(_mouse_ground.x, 0.06, _mouse_ground.z)
	var distance: float = start.distance_to(end)
	var reachable: bool = distance <= move_left
	move_preview["distance"] = distance
	move_preview["reachable"] = reachable
	_path_material.albedo_color = MOVE_COLOR if reachable else TOO_FAR_COLOR
	_path_mesh.clear_surfaces()
	var side: Vector3 = (end - start).cross(Vector3.UP).normalized() * 0.06
	if side == Vector3.ZERO:
		return
	_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Vector3 = to_local(start - side)
	var b: Vector3 = to_local(start + side)
	var c: Vector3 = to_local(end + side)
	var d: Vector3 = to_local(end - side)
	for v: Vector3 in [a, b, c, a, c, d]:
		_path_mesh.surface_add_vertex(v)
	_path_mesh.surface_end()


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
	selected_attack = NO_ATTACK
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


## A flat ring on the ground around the player. Returns [MeshInstance3D, TorusMesh].
func _make_ring(color: Color) -> Array:
	var mesh := TorusMesh.new()
	mesh.rings = 64
	mesh.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	mesh.material = material
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.04
	ring.scale.y = 0.05
	ring.visible = false
	add_child(ring)
	return [ring, mesh]


func _build_path_line() -> void:
	_path_mesh = ImmediateMesh.new()
	_path_material = StandardMaterial3D.new()
	_path_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_path_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_path_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_path_line = MeshInstance3D.new()
	_path_line.mesh = _path_mesh
	_path_line.material_override = _path_material
	_path_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path_line.visible = false
	add_child(_path_line)


## Blue ring: movement left on the player's turn. Orange ring: range of the
## chosen attack.
func _update_rings() -> void:
	var show_move: bool = in_combat and my_turn and move_left > 0.05
	_move_ring.visible = show_move
	if show_move:
		_set_ring_radius(_move_ring_mesh, move_left)
	var show_range: bool = selected_attack != NO_ATTACK and not is_dead()
	_range_ring.visible = show_range
	if show_range:
		_set_ring_radius(_range_ring_mesh, melee_range if selected_attack == Attack.MELEE else fireball_range)


func _set_ring_radius(mesh: TorusMesh, radius: float) -> void:
	if absf(mesh.outer_radius - (radius + 0.06)) > 0.001:
		mesh.outer_radius = radius + 0.06
		mesh.inner_radius = maxf(radius - 0.06, 0.01)


## Rotates a 2D input vector by the camera's yaw, so "up" always means
## "away from the camera" on screen.
func _camera_relative(input: Vector2) -> Vector3:
	var direction := Vector3(input.x, 0.0, input.y)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return direction
	return direction.rotated(Vector3.UP, camera.global_rotation.y)
