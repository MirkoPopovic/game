class_name Enemy
extends CharacterBody3D
## Melee enemy (the brute) and base class for the other enemy types.
##
## Enemies are placed on the map in advance and wait where they stand. When
## a party member comes within `sight_range` and in line of sight, the enemy
## starts a fight (see CombatManager), and its whole group joins.
##
## In combat it acts only on its turn (`take_turn`) and uses action points
## like the party (see ActionPoints): +4 AP a turn, up to 6. It picks the
## nearest party member in the fight; while that member is in reach it
## attacks as long as it has `attack_ap_cost` AP, otherwise it walks closer
## along a path around obstacles (1 AP per `meters_per_ap` m) and then
## attacks with what is left.
##
## A physical attack is d20 + `attack_bonus` against the member's AC; a hit
## deals `damage` (dice notation, e.g. "1d6+2") minus the member's DR less
## `armor_penetration`. With `attack_is_spell` it rolls against the member's
## MR instead and ignores DR. A hit deals at least 1. Party attacks against
## this enemy use `armor_class`, `magic_resist` and `damage_reduction`. XP
## for the kill is shared by the living party members.
##
## The look comes from the `Model` child (an imported .glb) with the
## animations Idle, Run, Attack and Death. Subclasses (like RangedEnemy)
## override `_wants_to_close_in`, `_can_attack_from_here`, `_stop_distance`
## and `_attack_effect`.

## Emitted once, the moment the enemy's health reaches zero.
signal died

const ANIM_IDLE := &"Idle"
const ANIM_RUN := &"Run"
const ANIM_ATTACK := &"Attack"
const ANIM_DEATH := &"Death"
const ANIM_BLEND: float = 0.15
const RUN_THRESHOLD: float = 0.4
const HURT_COLOR := Color(1.0, 1.0, 1.0, 0.5)
const HOVER_COLOR := Color(1.0, 0.25, 0.2, 0.22)

## Name shown in the turn order and the combat log.
@export var display_name: String = "Brute"
@export var max_health: float = 30.0
## Physical attacks must reach this to hit (d20 + bonus >= armor class).
@export var armor_class: int = 12
## Taken off each physical hit (less the weapon's armor penetration).
@export var damage_reduction: int = 2
## Spells must reach this to hit (d20 + bonus >= magic resist).
@export var magic_resist: int = 10
@export var initiative_bonus: int = 0
@export var attack_bonus: int = 4
## Damage on a hit, in dice notation.
@export var damage: String = "1d6+2"
## The enemy can attack a party member within this horizontal distance, in m.
@export var attack_range: float = 1.9
## Meters walked for 1 AP.
@export var meters_per_ap: float = 2.5
## AP one attack costs (2 for a medium weapon or a spell).
@export var attack_ap_cost: int = 2
## Lowers the target's damage reduction for this enemy's hits.
@export var armor_penetration: int = 2
## True if the attack is a spell: it rolls against MR and ignores DR.
@export var attack_is_spell: bool = false
## Walking speed while it moves on its turn, in m/s.
@export var speed: float = 3.5
## The enemy notices a party member within this distance (with line of sight), in m.
@export var sight_range: float = 9.0
## Seconds into the Attack animation where the hit (or the cast) happens.
@export var attack_hit_time: float = 0.46
## XP the party shares for killing this enemy.
@export var xp_reward: int = 20
## Height of the body's center above the node origin; attacks aim here.
@export var aim_height: float = 0.8
## How fast the model turns toward where it moves or attacks.
@export var turn_speed: float = 10.0
## Seconds the body stays on the ground after the Death animation ends.
@export var corpse_time: float = 1.5

var health: float
var in_combat: bool = false
var ap: ActionPoints = ActionPoints.new()
var _party: Party
var _target: PartyMember
var _combat: CombatManager
var _attacking: bool = false
var _moving: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _look_at: Vector3 = Vector3.ZERO
var _sight_timer: float = 0.0
var _hovered: bool = false
var _overlay: StandardMaterial3D
var _overlay_tween: Tween

@onready var _model: Node3D = $Model
@onready var _anim: AnimationPlayer = _model.find_child("AnimationPlayer") as AnimationPlayer
@onready var _health_bar: Node3D = $HealthBar
@onready var _health_fill: MeshInstance3D = $HealthBar/Fill
@onready var _fill_width: float = (_health_fill.mesh as QuadMesh).size.x


func _ready() -> void:
	_combat = get_tree().get_first_node_in_group(&"combat") as CombatManager
	if _combat != null:
		_party = _combat.party
	health = max_health
	ap = ActionPoints.new(meters_per_ap)
	_update_health_bar()
	_sight_timer = randf() * 0.2

	for anim_name: StringName in [ANIM_IDLE, ANIM_RUN]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play(ANIM_IDLE)
	# Start the idle at a random point so a group doesn't move in sync.
	_anim.seek(randf() * _anim.current_animation_length, true)

	# Hover highlight and hurt flash: a transparent overlay on every mesh of
	# this enemy's model, so the shared imported materials are never touched.
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(HOVER_COLOR, 0.0)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _overlay


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if not is_dead():
		_watch_for_party(delta)

	var target_velocity := Vector3.ZERO
	if _moving:
		while _path_index < _path.size():
			var to_point: Vector3 = _path[_path_index] - global_position
			to_point.y = 0.0
			if to_point.length() > 0.25:
				target_velocity = to_point.normalized() * minf(speed, to_point.length() / delta)
				_look_at = to_point
				break
			_path_index += 1
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, 30.0 * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()

	if _look_at != Vector3.ZERO:
		var target_yaw: float = atan2(_look_at.x, _look_at.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))
	_update_animation()
	_face_health_bar_to_camera()


## Plays this enemy's turn: against the nearest party member in the fight,
## attack while it is in reach and AP allows, otherwise walk closer and
## attack with the AP that is left. A new target is picked if one falls.
func take_turn(party: Party) -> void:
	if is_dead():
		return
	ap.begin_turn()
	await _wait(0.3)
	var attacked: bool = false
	var moved: bool = false
	while not is_dead() and in_combat:
		var target: PartyMember = party.nearest_member(global_position, true)
		if target == null:
			break
		_target = target
		var distance: float = _horizontal_distance(target.global_position)
		if _can_attack_from_here(distance) and not _wants_to_close_in(distance):
			if not ap.can_afford(attack_ap_cost):
				break
			ap.spend(attack_ap_cost)
			attacked = true
			await _attack(target)
			continue
		# Walk closer; it stops in reach, so the AP it doesn't need stays
		# for attacking.
		if not ap.can_move():
			break
		var walked: float = await _move_toward(target)
		if walked < 0.1:
			# Can't get any closer (blocked, or already as close as it goes).
			if _can_attack_from_here(_horizontal_distance(target.global_position)) and ap.can_afford(attack_ap_cost):
				ap.spend(attack_ap_cost)
				attacked = true
				await _attack(target)
				continue
			break
		moved = true
	if not is_dead() and moved and not attacked:
		_combat.log_line("%s moves closer." % display_name)
	ap.end_turn()
	await _wait(0.25)


func enter_combat() -> void:
	in_combat = true
	ap.start_combat()


## Back to standing guard (when everyone it fought has fallen); it can
## notice the party again.
func exit_combat() -> void:
	in_combat = false
	_attacking = false
	_moving = false


## `attacker` (optional) gets the kill counted.
func take_damage(amount: float, attacker: PartyMember = null) -> void:
	if is_dead():
		return
	health = maxf(health - amount, 0.0)
	_update_health_bar()
	if health <= 0.0:
		if attacker != null:
			attacker.kills += 1
		_die()
	else:
		_flash(HURT_COLOR)


func is_dead() -> bool:
	return health <= 0.0 or is_queued_for_deletion()


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * aim_height


## Red tint while the mouse is over this enemy.
func set_hovered(value: bool) -> void:
	if _hovered == value or is_dead():
		return
	_hovered = value
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay.albedo_color = HOVER_COLOR if value else Color(HOVER_COLOR, 0.0)


## True while the enemy should walk toward its target, `distance` meters away.
func _wants_to_close_in(distance: float) -> bool:
	return distance > attack_range


## True when it can attack its target `distance` meters away from where it stands.
func _can_attack_from_here(distance: float) -> bool:
	return distance <= attack_range + 0.15


## How close it walks to its target before stopping, in m.
func _stop_distance() -> float:
	return attack_range - 0.3


## The attack at `attack_hit_time`: a melee roll against the target.
func _attack_effect(target: PartyMember) -> void:
	var roll: Dictionary = roll_attack(target)
	var dmg: Dictionary = roll_damage(target, roll)
	_combat.report_attack(display_name, target.display_name, roll, dmg)
	if roll["hit"]:
		_combat.log_line("%s hits %s: %s. Damage %s = [color=#ff8080]%d[/color]" % [
			display_name, target.display_name, roll["text"], dmg["text"], dmg["total"]])
		target.take_damage(float(dmg["total"]), global_position)
	else:
		_combat.log_line("%s misses %s: %s" % [display_name, target.display_name, roll["text"]])


## d20 + `attack_bonus` against the target's AC, or its MR for a spell.
func roll_attack(target: PartyMember) -> Dictionary:
	if attack_is_spell:
		return Dice.attack(attack_bonus, target.magic_resist(), 20, "MR")
	return Dice.attack(attack_bonus, target.armor_class(), 20, "AC")


## Damage of a hit after the target's DR (empty on a miss); spells ignore DR.
func roll_damage(target: PartyMember, roll: Dictionary) -> Dictionary:
	if not roll["hit"]:
		return {}
	var reduction: int = 0 if attack_is_spell else Gear.reduction(target.damage_reduction(), armor_penetration)
	return Dice.reduce(Dice.roll(damage, roll["crit"]), reduction)


func _attack(target: PartyMember) -> void:
	_attacking = true
	_look_at = target.global_position - global_position
	_look_at.y = 0.0
	_anim.play(ANIM_ATTACK, ANIM_BLEND)
	var length: float = _anim.get_animation(ANIM_ATTACK).length
	await _wait(attack_hit_time)
	if not is_dead():
		await _attack_effect(target)
	await _wait(maxf(length - attack_hit_time, 0.0))
	_attacking = false


## Walks along a path toward the target, as far as its AP allows, and stops
## once it is `_stop_distance` away. Pays the AP for the meters walked and
## returns them (0 if it could not move).
func _move_toward(target: PartyMember) -> float:
	if _horizontal_distance(target.global_position) <= _stop_distance():
		return 0.0
	var limit: float = ap.meters_available()
	_path = _combat.find_path(global_position, target.global_position)
	_path_index = 1
	_moving = true
	var walked: float = 0.0
	var time_left: float = limit / speed + 1.0
	var last: Vector3 = global_position
	while time_left > 0.0 and not is_dead():
		await get_tree().physics_frame
		time_left -= get_physics_process_delta_time()
		walked += Vector2(global_position.x - last.x, global_position.z - last.z).length()
		last = global_position
		if walked >= limit or _path_index >= _path.size() \
				or _horizontal_distance(target.global_position) <= _stop_distance():
			break
	_moving = false
	velocity.x = 0.0
	velocity.z = 0.0
	ap.spend_meters(minf(walked, limit))
	return walked


## Looks for party members within `sight_range` and in line of sight. Out
## of combat, seeing one starts a fight; in a fight, a member who is not in
## it yet is pulled in.
func _watch_for_party(delta: float) -> void:
	_sight_timer -= delta
	if _sight_timer > 0.0:
		return
	_sight_timer = 0.2
	if _combat == null or _party == null:
		return
	var eye: Vector3 = global_position + Vector3.UP * 1.4
	for member: PartyMember in _party.living_members():
		if in_combat and member.in_combat:
			continue
		if _horizontal_distance(member.global_position) > sight_range:
			continue
		if not CombatManager.line_of_sight(get_world_3d(), eye, member.global_position + Vector3.UP * 1.2):
			continue
		if in_combat:
			_combat.join_member(member)
		else:
			_look_at = member.global_position - global_position
			_look_at.y = 0.0
			var me: Array[Enemy] = [self]
			_combat.start_combat(me, null, member)
		return


func _horizontal_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false, true).timeout


func _flash(color: Color) -> void:
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay.albedo_color = color
	var rest: Color = HOVER_COLOR if _hovered else Color(HOVER_COLOR, 0.0)
	_overlay_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_overlay_tween.tween_property(_overlay, "albedo_color", rest, 0.2)


func _update_animation() -> void:
	if _attacking:
		return
	var moving: bool = Vector2(velocity.x, velocity.z).length() > RUN_THRESHOLD
	var wanted: StringName = ANIM_RUN if moving else ANIM_IDLE
	if _anim.current_animation != wanted:
		_anim.play(wanted, ANIM_BLEND)


## Plays Death, stops colliding, shares XP with the party, tells the combat, and
## frees the body after the animation plus `corpse_time`.
func _die() -> void:
	_attacking = false
	_moving = false
	remove_from_group(&"enemy")
	collision_layer = 0
	_health_bar.visible = false
	if _overlay_tween:
		_overlay_tween.kill()
	_overlay.albedo_color.a = 0.0
	velocity = Vector3.ZERO
	set_physics_process(false)
	_anim.play(ANIM_DEATH, ANIM_BLEND)
	if _combat != null:
		_combat.log_line("[color=#8fd18f]%s dies.[/color]" % display_name)
	if _party != null:
		_party.share_xp(xp_reward)
	died.emit()
	if _combat != null:
		_combat.on_enemy_died()
	var linger: float = _anim.get_animation(ANIM_DEATH).length + corpse_time
	get_tree().create_timer(linger, false, true).timeout.connect(queue_free)


func _update_health_bar() -> void:
	var ratio: float = clampf(health / max_health, 0.0, 1.0)
	_health_fill.visible = ratio > 0.0
	if ratio > 0.0:
		_health_fill.scale.x = ratio
		_health_fill.position.x = -(1.0 - ratio) * _fill_width * 0.5


func _face_health_bar_to_camera() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_health_bar.global_basis = camera.global_basis
