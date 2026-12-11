class_name PartyMember
extends CharacterBody3D
## One member of the party: the player's character or a companion. Its
## class (see HeroClasses) sets the stats, armor, abilities and the model.
## The Party node handles input and tells members what to do; a member walks
## along navigation paths, plays its animations and resolves its attacks.
##
## In combat each member has its own turn and spends action points (AP,
## see ActionPoints): +4 AP a turn, up to 6, unused AP carries over. Walking
## costs 1 AP per `meters_per_ap` meters (3 m, 2.5 m in chain mail), each
## attack its weapon's AP (light 1, medium 2) and a spell its AP, so several
## attacks a turn are possible. Physical attacks are d20 + 2 + rank of the
## stat + weapon weight modifier against AC, and lose the target's DR minus
## the weapon's penetration; spells roll against MR and ignore DR. A hit
## deals at least 1. See CharacterStats and Gear.

signal health_changed(current: float, maximum: float)
signal mana_changed(current: float, maximum: float)
signal xp_changed
signal died
## Emitted when this member's combat turn ends.
signal turn_ended
## Emitted when AP, the movement budget or the chosen ability changes.
signal turn_state_changed

const NO_ABILITY: int = -1
const ANIM_IDLE := &"Idle"
const ANIM_RUN := &"Run"
const ANIM_ATTACK := &"Attack"
const ANIM_DEATH := &"Death"
const RUN_THRESHOLD: float = 0.4
const ANIM_BLEND: float = 0.15
const PROJECTILE_SPEED: float = 18.0
const HIT_FLASH_COLOR := Color(1.0, 0.15, 0.15, 0.6)
const MOVE_COLOR := Color(0.45, 0.8, 1.0, 0.75)
const TOO_FAR_COLOR := Color(1.0, 0.4, 0.35, 0.75)
const RANGE_COLOR := Color(1.0, 0.6, 0.15, 0.6)
const SELECT_COLOR := Color(0.4, 1.0, 0.5, 0.8)
const ACTIVE_COLOR := Color(0.95, 0.78, 0.3, 0.9)

@export var speed: float = 5.5
@export var acceleration: float = 40.0
@export var deceleration: float = 60.0
@export var turn_speed: float = 14.0
## Health and mana regained per second outside combat (testing convenience).
@export var regen_out_of_combat: float = 3.0

var class_id: String = "warrior"
var class_data: Dictionary = {}
var display_name: String = "Warrior"
## True for the character the player chose; false for companions.
var is_main_character: bool = false
var stats: CharacterStats
var abilities: Array = []
var health: float = 1.0
var max_health: float = 1.0
var mana: float = 0.0
var max_mana: float = 0.0
var level: int = 1
var xp: int = 0
var xp_to_next_level: int = 100
var kills: int = 0
var in_combat: bool = false
var my_turn: bool = false
## Action points and this turn's movement budget.
var ap: ActionPoints = ActionPoints.new()
## Index into `abilities` of the chosen ability, or NO_ABILITY.
var selected_ability: int = NO_ABILITY
## Ability button the mouse is over in the HUD; only previews its cost.
var hovered_ability: int = NO_ABILITY
var selected: bool = false
## Path preview on this member's turn: {"visible", "distance", "reachable", "ap"}.
var move_preview: Dictionary = {"visible": false, "distance": 0.0, "reachable": true, "ap": 0}

var _combat: CombatManager
var _model: Node3D
var _anim: AnimationPlayer
var _cast_point: Node3D
var _attacking: bool = false
var _attack_direction: Vector3 = Vector3.BACK
var _walk_input: Vector3 = Vector3.ZERO
var _has_move_target: bool = false
## Seconds the current walk has made almost no progress (blocked by someone).
var _stuck_time: float = 0.0
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _preview_path: PackedVector3Array = PackedVector3Array()
var _preview_goal: Vector3 = Vector3(INF, INF, INF)
var _flash_material: StandardMaterial3D
var _flash_tween: Tween
var _move_ring: MeshInstance3D
var _move_ring_mesh: TorusMesh
var _range_ring: MeshInstance3D
var _range_ring_mesh: TorusMesh
var _select_ring: MeshInstance3D
var _select_material: StandardMaterial3D
var _path_line: MeshInstance3D
var _path_mesh: ImmediateMesh
var _marker: MeshInstance3D


## Sets the class, builds stats and abilities, and loads the model. Call
## before adding the member to the scene tree.
func setup(new_class_id: String, main_character: bool) -> void:
	class_id = new_class_id
	class_data = HeroClasses.get_data(class_id)
	display_name = class_data["name"]
	is_main_character = main_character
	stats = CharacterStats.from_dict(class_data["stats"], class_data["armor"])
	abilities = class_data["abilities"]
	ap = ActionPoints.new(stats.meters_per_ap())
	max_health = stats.max_health()
	health = max_health
	max_mana = stats.max_mana()
	mana = max_mana
	xp_to_next_level = _xp_for_level(level)


func _ready() -> void:
	_combat = get_tree().get_first_node_in_group(&"combat") as CombatManager
	add_to_group(&"party")
	var scene := load(class_data["model"]) as PackedScene
	_model = scene.instantiate() as Node3D
	_model.name = "Model"
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer") as AnimationPlayer
	_cast_point = _model.find_child("CastPoint") as Node3D
	for anim_name: StringName in [ANIM_IDLE, ANIM_RUN]:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_anim.play(ANIM_IDLE)
	_anim.seek(randf() * _anim.current_animation_length, true)

	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(HIT_FLASH_COLOR, 0.0)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _flash_material

	var ring: Array = _make_ring(MOVE_COLOR)
	_move_ring = ring[0]
	_move_ring_mesh = ring[1]
	ring = _make_ring(RANGE_COLOR)
	_range_ring = ring[0]
	_range_ring_mesh = ring[1]
	ring = _make_ring(SELECT_COLOR)
	_select_ring = ring[0]
	_set_ring_radius(ring[1], 0.55)
	_select_material = (ring[1] as TorusMesh).material as StandardMaterial3D
	_build_path_line()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var direction := Vector3.ZERO
	if _can_walk():
		if _walk_input != Vector3.ZERO:
			_has_move_target = false
			direction = _walk_input
		elif _has_move_target:
			direction = _path_direction()
	else:
		_has_move_target = false
	var target_velocity: Vector3 = direction * speed
	var rate: float = acceleration if direction != Vector3.ZERO else deceleration
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, rate * delta)
	if in_combat and my_turn:
		var step: float = horizontal.length() * delta
		var available: float = ap.meters_available()
		if step > available and step > 0.0:
			horizontal *= available / step
	elif in_combat:
		horizontal = Vector3.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	var before: Vector3 = global_position
	move_and_slide()
	_check_stuck(delta, before)
	if in_combat and my_turn:
		var moved: float = Vector2(global_position.x - before.x, global_position.z - before.z).length()
		if moved > 0.0001:
			ap.spend_meters(moved)
			turn_state_changed.emit()
			if not ap.can_move():
				_has_move_target = false
			_try_auto_end_turn()

	if not is_dead():
		_update_facing(delta)
		_update_animation()
		if not in_combat:
			_regenerate(delta)
	_update_rings()
	_draw_path()


# ---------------------------------------------------------------- orders

## Walks to `point` along a path around obstacles.
func walk_to(point: Vector3) -> void:
	if is_dead():
		return
	_path = _combat.find_path(global_position, point)
	_path_index = 1
	_stuck_time = 0.0
	_has_move_target = _path.size() >= 2


## Gives up a walk that has been blocked (e.g. by a character standing on the
## path) for half a second, so the walk always ends.
func _check_stuck(delta: float, before: Vector3) -> void:
	if not _has_move_target:
		_stuck_time = 0.0
		return
	var moved: float = Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if moved < speed * delta * 0.1:
		_stuck_time += delta
		if _stuck_time > 0.5:
			_has_move_target = false
			_stuck_time = 0.0
	else:
		_stuck_time = 0.0


## Walks in a world direction while it is set (WASD); zero stops.
func set_walk_input(direction: Vector3) -> void:
	_walk_input = direction


func is_walking() -> bool:
	return _has_move_target


func set_selected(value: bool) -> void:
	selected = value


## Chooses an ability; choosing the same one again cancels it.
func select_ability(index: int) -> void:
	if index != NO_ABILITY and index == selected_ability:
		index = NO_ABILITY
	if index != NO_ABILITY:
		if index >= abilities.size():
			return
		if in_combat and not my_turn:
			_notify("Wait for %s's turn" % display_name)
			return
		if in_combat and not ap.can_afford(ability_ap(index)):
			_notify("%s: not enough AP for %s (%d needed)" % [display_name, abilities[index]["name"], ability_ap(index)])
			return
		if mana < float(abilities[index]["mana"]):
			_notify("%s: not enough mana for %s" % [display_name, abilities[index]["name"]])
			return
	selected_ability = index
	turn_state_changed.emit()


# ---------------------------------------------------------------- combat API

func enter_combat() -> void:
	in_combat = true
	my_turn = false
	ap.start_combat()
	_clear_path()
	_walk_input = Vector3.ZERO
	velocity.x = 0.0
	velocity.z = 0.0
	turn_state_changed.emit()


func exit_combat() -> void:
	in_combat = false
	_clear_path()
	var was_my_turn: bool = my_turn
	my_turn = false
	selected_ability = NO_ABILITY
	turn_state_changed.emit()
	if was_my_turn:
		turn_ended.emit()


func begin_turn() -> void:
	my_turn = true
	ap.begin_turn()
	if max_mana > 0.0:
		mana = minf(mana + stats.mana_regen(), max_mana)
		mana_changed.emit(mana, max_mana)
	turn_state_changed.emit()


func end_turn() -> void:
	if not in_combat or not my_turn or _attacking:
		return
	my_turn = false
	ap.end_turn()
	_clear_path()
	selected_ability = NO_ABILITY
	velocity.x = 0.0
	velocity.z = 0.0
	turn_state_changed.emit()
	turn_ended.emit()


func armor_class() -> int:
	return stats.armor_class()


func initiative_bonus() -> int:
	return stats.initiative_bonus()


func damage_reduction() -> int:
	return stats.damage_reduction()


func magic_resist() -> int:
	return stats.magic_resist()


## AP ability `index` costs.
func ability_ap(index: int) -> int:
	return Gear.ap_cost(abilities[index])


## True if ability `index` can be used now: enough mana and, in combat, on
## this member's turn with enough AP.
func can_use(index: int) -> bool:
	if index < 0 or index >= abilities.size():
		return false
	if mana < float(abilities[index]["mana"]):
		return false
	if in_combat:
		return my_turn and ap.can_afford(ability_ap(index))
	return true


## To-hit bonus (with the weapon weight modifier), damage notation, crit
## threshold, AP cost, penetration and whether it is a spell, for an ability.
func ability_numbers(index: int) -> Dictionary:
	var ability: Dictionary = abilities[index]
	return {
		"bonus": stats.attack_bonus(ability["stat"]) + Gear.hit_modifier(ability),
		"damage": stats.damage_notation(ability["dice"], ability["base"], ability["stat"], ability["factor"]),
		"crit_from": stats.crit_threshold(),
		"ap": Gear.ap_cost(ability),
		"penetration": Gear.penetration(ability),
		"spell": Gear.is_spell(ability),
	}


## What using ability `index` on `enemy` would be like: {"chance", "damage",
## "defense", "defense_name", "reduction", "in_range", "distance", "range",
## "blocker", "mana_ok", "ap_ok"}.
func describe_attack(enemy: Enemy, index: int) -> Dictionary:
	var ability: Dictionary = abilities[index]
	var numbers: Dictionary = ability_numbers(index)
	var distance: float = _horizontal_distance(enemy.global_position)
	var blocker: String = ""
	if ability["kind"] != "melee":
		var hit: Object = CombatManager.shot_blocker(get_world_3d(), _cast_origin(), enemy.get_aim_point(), self, enemy)
		if hit != null:
			blocker = CombatManager.describe_blocker(hit)
	var spell: bool = numbers["spell"]
	var defense: int = enemy.magic_resist if spell else enemy.armor_class
	return {
		"chance": Dice.hit_chance(numbers["bonus"], defense, numbers["crit_from"]),
		"damage": numbers["damage"],
		"defense": defense,
		"defense_name": "MR" if spell else "AC",
		"reduction": 0 if spell else Gear.reduction(enemy.damage_reduction, numbers["penetration"]),
		"in_range": distance <= float(ability["range"]),
		"distance": distance,
		"range": float(ability["range"]),
		"blocker": blocker,
		"mana_ok": mana >= float(ability["mana"]),
		"ap_ok": not in_combat or ap.can_afford(numbers["ap"]),
	}


## Uses ability `index` on `enemy` if it can; otherwise says why not.
## Outside combat this starts a fight in which the party goes first.
func try_attack(enemy: Enemy, index: int) -> void:
	if enemy == null or enemy.is_dead() or _attacking or is_dead() or _combat == null:
		return
	if index < 0 or index >= abilities.size():
		return
	if in_combat and not my_turn:
		_notify("Wait for %s's turn" % display_name)
		return
	var ability: Dictionary = abilities[index]
	if in_combat and not ap.can_afford(ability_ap(index)):
		_notify("%s: not enough AP for %s (%d needed, %d left)" % [display_name, ability["name"], ability_ap(index), ap.ap])
		return
	var info: Dictionary = describe_attack(enemy, index)
	if not info["mana_ok"]:
		_notify("%s: not enough mana for %s (%d needed)" % [display_name, ability["name"], ability["mana"]])
		return
	if not info["in_range"]:
		_notify("%s: %s is out of range (%.1f m, max %.0f m)" % [ability["name"], enemy.display_name, info["distance"], info["range"]])
		return
	if info["blocker"] != "":
		_notify("Can't use %s: %s is in the way" % [ability["name"], info["blocker"]])
		return
	if not in_combat:
		var group: Array[Enemy] = [enemy]
		_combat.start_combat(group, self)
		if not my_turn:
			return
	ap.spend(ability_ap(index))
	_has_move_target = false
	if ability["mana"] > 0:
		mana -= float(ability["mana"])
		mana_changed.emit(mana, max_mana)
	# Keep the ability chosen for the next attack while it is affordable.
	if not can_use(index):
		selected_ability = NO_ABILITY
	turn_state_changed.emit()
	_perform_attack(enemy, index)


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


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.0


## Adds XP from a kill (the party shares it) and raises the level when
## enough is collected. Stat points are not spent yet (trainers come later).
func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next_level:
		xp -= xp_to_next_level
		level += 1
		xp_to_next_level = _xp_for_level(level)
	xp_changed.emit()


## Path preview for the HUD and the ground: called by the Party every frame
## for the member being controlled, with what the mouse is over.
func update_preview(on_ground: bool, ground_point: Vector3, over_enemy: bool) -> void:
	var show: bool = in_combat and my_turn and on_ground and not over_enemy \
			and selected_ability == NO_ABILITY and not _attacking and ap.can_move() \
			and not _has_move_target
	move_preview["visible"] = show
	if not show:
		return
	if ground_point.distance_to(_preview_goal) > 0.1:
		_preview_goal = ground_point
		_preview_path = _combat.find_path(global_position, ground_point)
	_preview_path[0] = global_position
	var distance: float = CombatManager.path_length(_preview_path)
	move_preview["distance"] = distance
	move_preview["reachable"] = distance <= ap.meters_available() + 0.01
	move_preview["ap"] = ap.ap_for_meters(distance)


## AP the hovered or chosen ability, the hovered path or the walk in progress
## would use, for the HUD. Can be more than the AP left (path too long).
func pending_ap_cost() -> int:
	if not (in_combat and my_turn):
		return 0
	var ability: int = hovered_ability if hovered_ability != NO_ABILITY else selected_ability
	if ability != NO_ABILITY:
		return ability_ap(ability)
	if _has_move_target:
		return ap.ap_for_meters(CombatManager.path_length(_remaining_path()))
	if move_preview["visible"]:
		return int(move_preview["ap"])
	return 0


# ---------------------------------------------------------------- attacks

func _perform_attack(enemy: Enemy, index: int) -> void:
	var ability: Dictionary = abilities[index]
	var to_enemy: Vector3 = enemy.global_position - global_position
	to_enemy.y = 0.0
	if to_enemy.length_squared() > 0.0001:
		_attack_direction = to_enemy.normalized()
		_model.rotation.y = atan2(_attack_direction.x, _attack_direction.z)
	var effect_time: float = ability["effect_time"]
	var length: float = _anim.get_animation(ANIM_ATTACK).length
	_attacking = true
	_anim.play(ANIM_ATTACK, ANIM_BLEND)
	await _wait(effect_time)
	await _resolve_attack(enemy, index)
	await _wait(maxf(length - effect_time, 0.0))
	_attacking = false
	_try_auto_end_turn()


func _resolve_attack(enemy: Enemy, index: int) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	var ability: Dictionary = abilities[index]
	var numbers: Dictionary = ability_numbers(index)
	var spell: bool = numbers["spell"]
	var roll: Dictionary = Dice.attack(numbers["bonus"], enemy.magic_resist if spell else enemy.armor_class,
			numbers["crit_from"], "MR" if spell else "AC")
	var dmg: Dictionary = {}
	if roll["hit"]:
		var reduction: int = 0 if spell else Gear.reduction(enemy.damage_reduction, numbers["penetration"])
		dmg = Dice.reduce(Dice.roll(numbers["damage"], roll["crit"]), reduction)
	_combat.report_attack(display_name, enemy.display_name, roll, dmg)
	if ability["kind"] != "melee" and ability.has("projectile"):
		var origin: Vector3 = _cast_origin()
		var aim: Vector3 = enemy.get_aim_point()
		if not roll["hit"]:
			var side: Vector3 = (aim - origin).cross(Vector3.UP).normalized() * 0.9
			aim = aim + side + (aim - origin).normalized() * 4.0
		await _combat.fly_projectile(load(ability["projectile"]) as PackedScene, origin, aim, PROJECTILE_SPEED)
		if not is_instance_valid(enemy) or enemy.is_dead():
			return
	if roll["hit"]:
		_combat.log_line("%s hits %s with %s: %s. Damage %s = [color=#ffd080]%d[/color]" % [
			display_name, enemy.display_name, ability["name"], roll["text"], dmg["text"], dmg["total"]])
		enemy.take_damage(float(dmg["total"]), self)
	else:
		_combat.log_line("%s misses %s: %s" % [display_name, enemy.display_name, roll["text"]])


## Ends the turn by itself once nothing is left to do: no meters to walk
## and no ability affordable.
func _try_auto_end_turn() -> void:
	if not (in_combat and my_turn) or _attacking or ap.can_move():
		return
	for i: int in abilities.size():
		if can_use(i):
			return
	end_turn()


# ---------------------------------------------------------------- helpers

func _notify(text: String) -> void:
	if _combat != null:
		_combat.notify(text)


func _can_walk() -> bool:
	if is_dead() or _attacking:
		return false
	if in_combat:
		return my_turn and ap.can_move()
	return true


func _regenerate(delta: float) -> void:
	if regen_out_of_combat <= 0.0:
		return
	if health < max_health:
		health = minf(health + regen_out_of_combat * delta, max_health)
		health_changed.emit(health, max_health)
	if mana < max_mana:
		mana = minf(mana + regen_out_of_combat * delta, max_mana)
		mana_changed.emit(mana, max_mana)


func _cast_origin() -> Vector3:
	if _cast_point != null:
		return _cast_point.global_position
	return global_position + Vector3.UP * 1.2


func _horizontal_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false, true).timeout


func _xp_for_level(for_level: int) -> int:
	return maxi(roundi(100.0 * pow(1.25, for_level - 1)), 1)


func _flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_material.albedo_color = HIT_FLASH_COLOR
	_flash_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_flash_tween.tween_property(_flash_material, "albedo_color:a", 0.0, 0.3)


## Plays Death and stops colliding; the body stays where it fell.
func _die() -> void:
	var was_my_turn: bool = my_turn
	my_turn = false
	_attacking = false
	_clear_path()
	selected_ability = NO_ABILITY
	collision_layer = 0
	_anim.play(ANIM_DEATH, ANIM_BLEND)
	if _combat != null:
		_combat.log_line("[color=#ff7070]%s falls.[/color]" % display_name)
	died.emit()
	if was_my_turn:
		turn_ended.emit()


## Stops the walk and removes every line this member draws: the walked path,
## its marker and the preview to the mouse.
func _clear_path() -> void:
	_has_move_target = false
	_path = PackedVector3Array()
	_path_index = 0
	move_preview["visible"] = false
	_preview_goal = Vector3(INF, INF, INF)
	if _path_mesh != null:
		_path_mesh.clear_surfaces()
		_path_line.visible = false
		_marker.visible = false


func _path_direction() -> Vector3:
	while _path_index < _path.size():
		var to_point: Vector3 = _path[_path_index] - global_position
		to_point.y = 0.0
		var last: bool = _path_index == _path.size() - 1
		if to_point.length() > (0.15 if last else 0.35):
			if last:
				return to_point.normalized() * minf(1.0, to_point.length() / 0.6)
			return to_point.normalized()
		_path_index += 1
	_has_move_target = false
	return Vector3.ZERO


func _remaining_path() -> PackedVector3Array:
	var rest := PackedVector3Array([global_position])
	for i: int in range(_path_index, _path.size()):
		rest.append(_path[i])
	return rest


func _update_facing(delta: float) -> void:
	var look := Vector3.ZERO
	if _attacking:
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
	if _attacking:
		return
	var moving: bool = Vector2(velocity.x, velocity.z).length() > RUN_THRESHOLD
	var wanted: StringName = ANIM_RUN if moving else ANIM_IDLE
	if _anim.current_animation != wanted:
		_anim.play(wanted, ANIM_BLEND)


# ---------------------------------------------------------------- ground visuals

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


func _set_ring_radius(mesh: TorusMesh, radius: float) -> void:
	if absf(mesh.outer_radius - (radius + 0.06)) > 0.001:
		mesh.outer_radius = radius + 0.06
		mesh.inner_radius = maxf(radius - 0.06, 0.01)


## Small ring under the member: green when selected outside combat, gold
## on its combat turn. Blue ring: how far it can still walk on its turn
## (movement budget plus all AP). Orange ring:
## range of the chosen ability.
func _update_rings() -> void:
	var dead: bool = is_dead()
	_select_ring.visible = not dead and ((selected and not in_combat) or (in_combat and my_turn))
	_select_material.albedo_color = ACTIVE_COLOR if in_combat else SELECT_COLOR
	var show_move: bool = in_combat and my_turn and ap.can_move() and not dead
	_move_ring.visible = show_move
	if show_move:
		_set_ring_radius(_move_ring_mesh, ap.meters_available())
	var show_range: bool = selected_ability != NO_ABILITY and not dead
	_range_ring.visible = show_range
	if show_range:
		_set_ring_radius(_range_ring_mesh, float(abilities[selected_ability]["range"]))


func _build_path_line() -> void:
	_path_mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	_path_line = MeshInstance3D.new()
	_path_line.mesh = _path_mesh
	_path_line.material_override = material
	_path_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path_line.top_level = true
	_path_line.visible = false
	add_child(_path_line)
	var marker_mesh := TorusMesh.new()
	marker_mesh.inner_radius = 0.28
	marker_mesh.outer_radius = 0.4
	marker_mesh.rings = 24
	marker_mesh.ring_segments = 4
	var marker_material := StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color(0.6, 0.9, 1.0)
	marker_mesh.material = marker_material
	_marker = MeshInstance3D.new()
	_marker.mesh = marker_mesh
	_marker.top_level = true
	_marker.scale = Vector3(1.0, 0.1, 1.0)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visible = false
	add_child(_marker)


## Draws the path being walked (with a marker at the end) or, on this
## member's turn, the preview path. In combat the part that can be walked
## this turn is blue, the rest red.
func _draw_path() -> void:
	# The preview is only updated for the member being controlled; once this
	# member's turn is over (or outside combat) drop it so no stale line stays.
	if not (in_combat and my_turn and _combat != null and _combat.current == self):
		move_preview["visible"] = false
	var path := PackedVector3Array()
	if _has_move_target:
		path = _remaining_path()
	elif move_preview["visible"]:
		path = _preview_path
	_path_line.visible = path.size() >= 2
	_marker.visible = _has_move_target and path.size() >= 2
	_path_mesh.clear_surfaces()
	if path.size() < 2:
		return
	_marker.global_position = Vector3(path[path.size() - 1].x, 0.05, path[path.size() - 1].z)
	var budget: float = ap.meters_available() if in_combat else INF
	_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var walked: float = 0.0
	for i: int in range(1, path.size()):
		var a := Vector3(path[i - 1].x, 0.06, path[i - 1].z)
		var b := Vector3(path[i].x, 0.06, path[i].z)
		var length: float = Vector2(b.x - a.x, b.z - a.z).length()
		if length < 0.001:
			continue
		if walked < budget and walked + length > budget:
			var cut: Vector3 = a.lerp(b, (budget - walked) / length)
			_add_path_segment(a, cut, MOVE_COLOR)
			_add_path_segment(cut, b, TOO_FAR_COLOR)
		else:
			_add_path_segment(a, b, MOVE_COLOR if walked < budget else TOO_FAR_COLOR)
		walked += length
	_path_mesh.surface_end()


func _add_path_segment(a: Vector3, b: Vector3, color: Color) -> void:
	var side: Vector3 = (b - a).cross(Vector3.UP).normalized() * 0.07
	if side == Vector3.ZERO:
		return
	for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
		_path_mesh.surface_set_color(color)
		_path_mesh.surface_add_vertex(v)
