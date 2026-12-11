class_name CombatManager
extends Node
## Runs turn-based combat. Outside combat everything moves in real time.
##
## Combat starts when an enemy notices a party member or a member attacks one
## (`start_combat`). Every living enemy within `join_radius` of the ones that
## started it joins, so a whole group fights together. Of the party, only
## the members within `party_join_radius` of the member who started it (who
## attacked, or who was seen) join; the others stay out and join only if an
## enemy notices them during the fight. Everyone rolls initiative (d20 + bonus) once, and
## turns go in that order, round after round, until all enemies in the fight
## are dead (back to exploring) or the whole party has fallen. Fallen members
## are skipped. An enemy that notices the party during a fight joins at the
## end of the order.

signal combat_started
signal combat_ended
## Emitted when a new turn begins; `combatant` is a PartyMember or an Enemy.
signal turn_started(combatant: Node3D)
## Emitted when combatants are added or the round changes.
signal order_changed
## A line for the combat log (BBCode allowed).
signal logged(text: String)
## A short message for the middle of the screen (e.g. why an attack can't happen).
signal notified(text: String)
## An attack roll, for the dice display. `roll` is from Dice.attack, `damage`
## from Dice.roll (empty on a miss).
signal attack_rolled(attacker: String, target: String, roll: Dictionary, damage: Dictionary)

@export var party: Party
## Enemies this close (in meters) to one that starts a fight join it.
@export var join_radius: float = 12.0
## Party members this close (in meters) to the member who starts a fight join it.
@export var party_join_radius: float = 12.0

var in_combat: bool = false
var current: Node3D
var round_number: int = 0
## Combatants in turn order.
var order: Array[Node3D] = []
var _initiative: Dictionary = {}
var _turn_index: int = 0


func _ready() -> void:
	add_to_group(&"combat")
	if party != null:
		party.wiped.connect(_on_party_wiped)


## Starts a fight with `triggers` and their nearby allies. If combat is
## already running, they join it instead (with `spotted`). `first` is the
## party member who attacked first and gets the first turn, or null when the
## enemies started it; `spotted` is the member the enemy saw.
func start_combat(triggers: Array[Enemy], first: PartyMember, spotted: PartyMember = null) -> void:
	if in_combat:
		for enemy: Enemy in triggers:
			join(enemy)
		if spotted != null:
			join_member(spotted)
		return
	if party == null or party.living_members().is_empty():
		return
	in_combat = true
	round_number = 1
	order.clear()
	_initiative.clear()

	var enemies: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead():
			continue
		for trigger: Enemy in triggers:
			if enemy == trigger or enemy.global_position.distance_to(trigger.global_position) <= join_radius:
				enemies.append(enemy)
				break

	var anchor: PartyMember = first if first != null else spotted
	if anchor == null:
		anchor = party.nearest_member(triggers[0].global_position)
	log_line("[b]Combat![/b]" + (" %s strikes first." % first.display_name if first != null
			else " %s has been spotted." % anchor.display_name))
	for member: PartyMember in party.living_members():
		if member != anchor and member.global_position.distance_to(anchor.global_position) > party_join_radius:
			continue
		_add_combatant(member, member.initiative_bonus(), 100 if member == first else 0)
		member.enter_combat()
	for enemy: Enemy in enemies:
		_add_combatant(enemy, enemy.initiative_bonus, 0)
		enemy.enter_combat()
	combat_started.emit()
	order_changed.emit()
	_run()


## Adds `enemy` to a running fight, at the end of the turn order.
func join(enemy: Enemy) -> void:
	if not in_combat or enemy.is_dead() or order.has(enemy):
		return
	_initiative[enemy] = -1000 + order.size()
	order.append(enemy)
	enemy.enter_combat()
	log_line("%s joins the fight." % enemy.display_name)
	order_changed.emit()


## Adds a party member to a running fight, at the end of the turn order.
func join_member(member: PartyMember) -> void:
	if not in_combat or member.is_dead() or order.has(member):
		return
	_initiative[member] = -1000 + order.size()
	order.append(member)
	member.enter_combat()
	log_line("%s joins the fight." % member.display_name)
	order_changed.emit()


## True while a party member is taking its turn.
func is_party_turn() -> bool:
	return in_combat and current is PartyMember


func log_line(text: String) -> void:
	logged.emit(text)


func notify(text: String) -> void:
	notified.emit(text)


func report_attack(attacker: String, target: String, roll: Dictionary, damage: Dictionary) -> void:
	attack_rolled.emit(attacker, target, roll, damage)


## A walkable path from `from` to `to` on the navigation mesh, around walls
## and obstacles. Falls back to a straight line before the mesh is ready.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map: RID = get_viewport().find_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
	if path.size() < 2:
		path = PackedVector3Array([from, to])
	return path


## Horizontal length of `path`, in m.
static func path_length(path: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	return total


## The first thing between `from` and `to` that blocks a shot by `shooter`
## at `target`: an obstacle or a character of the other side. The shooter's
## allies never block (party members shoot through each other, enemies
## through other enemies). Returns null when the shot is clear.
static func shot_blocker(world: World3D, from: Vector3, to: Vector3, shooter: CollisionObject3D,
		target: CollisionObject3D) -> Object:
	var exclude: Array[RID] = [shooter.get_rid(), target.get_rid()]
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	for _i: int in 8:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude))
		if hit.is_empty():
			return null
		var collider: Object = hit["collider"]
		if (shooter is PartyMember and collider is PartyMember) or (shooter is Enemy and collider is Enemy):
			exclude.append(hit["rid"] as RID)
			continue
		return collider
	return null


## How to name a blocker in a message.
static func describe_blocker(blocker: Object) -> String:
	if blocker is Enemy:
		return (blocker as Enemy).display_name
	if blocker is PartyMember:
		return (blocker as PartyMember).display_name
	return "an obstacle"


## True if nothing but characters is between `from` and `to`. Characters
## (party members, enemies) never block line of sight.
static func line_of_sight(world: World3D, from: Vector3, to: Vector3) -> bool:
	var exclude: Array[RID] = []
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	for _i: int in 8:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude))
		if hit.is_empty():
			return true
		if hit["collider"] is CharacterBody3D:
			exclude.append(hit["rid"] as RID)
			continue
		return false
	return true


## Flies a projectile scene (only its look; its own script is removed) from
## `from` to `to` at `speed` m/s. Returns when it arrives.
func fly_projectile(scene: PackedScene, from: Vector3, to: Vector3, speed: float) -> void:
	var visual: Node3D = scene.instantiate() as Node3D
	visual.set_script(null)
	get_parent().add_child(visual)
	visual.global_position = from
	if from.distance_squared_to(to) > 0.0001:
		visual.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD)
	visual.reset_physics_interpolation()
	var duration: float = maxf(from.distance_to(to) / maxf(speed, 0.1), 0.05)
	var tween: Tween = visual.create_tween()
	tween.tween_property(visual, "global_position", to, duration)
	await tween.finished
	visual.queue_free()


func _add_combatant(combatant: Node3D, bonus: int, extra: int) -> void:
	var roll: Dictionary = Dice.roll("1d20+%d" % bonus)
	var name_text: String = combatant_name(combatant)
	log_line("  %s: initiative %s = %d" % [name_text, roll["text"], roll["total"]])
	_initiative[combatant] = int(roll["total"]) + extra
	order.append(combatant)
	# Highest first; on a tie the party goes first.
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var ia: int = _initiative[a]
		var ib: int = _initiative[b]
		if ia == ib:
			return a is PartyMember and not b is PartyMember
		return ia > ib)


## Name of a combatant for the log and the HUD.
static func combatant_name(combatant: Node3D) -> String:
	if combatant is PartyMember:
		return (combatant as PartyMember).display_name
	if combatant is Enemy:
		return (combatant as Enemy).display_name
	return "?"


## The turn loop. Each combatant's turn is awaited: a party member ends its
## with `end_turn`, enemies return when their `take_turn` is done.
func _run() -> void:
	_turn_index = 0
	while in_combat:
		if _turn_index >= order.size():
			_turn_index = 0
			round_number += 1
			order_changed.emit()
		var combatant: Node3D = order[_turn_index]
		_turn_index += 1
		if not is_instance_valid(combatant) or _is_dead(combatant):
			continue
		current = combatant
		turn_started.emit(combatant)
		if combatant is PartyMember:
			var member := combatant as PartyMember
			member.begin_turn()
			await member.turn_ended
		else:
			await (combatant as Enemy).take_turn(party)
		_check_victory()
	current = null


func _is_dead(combatant: Node3D) -> bool:
	if combatant is PartyMember:
		return (combatant as PartyMember).is_dead()
	return (combatant as Enemy).is_dead()


## Ends the fight once every enemy in it is dead.
func _check_victory() -> void:
	if not in_combat:
		return
	for combatant: Node3D in order:
		# Dead enemies are freed a moment after they fall, so check validity
		# first: "is" on a freed object is an error and would stop this check.
		if not is_instance_valid(combatant):
			continue
		if combatant is Enemy and not _is_dead(combatant):
			return
	in_combat = false
	log_line("[color=#8fd18f][b]Victory.[/b][/color] Back to exploring.")
	for member: PartyMember in party.members:
		member.exit_combat()
	combat_ended.emit()


## Called by the party when a member falls. If every member in the fight
## has fallen but others are still alive, the fight ends: the enemies go
## back to standing guard and the run goes on.
func on_member_died() -> void:
	if not in_combat:
		return
	for combatant: Node3D in order:
		if is_instance_valid(combatant) and combatant is PartyMember and not _is_dead(combatant):
			return
	in_combat = false
	log_line("[color=#ff7070][b]Everyone in the fight has fallen.[/b][/color]")
	for combatant: Node3D in order:
		if is_instance_valid(combatant) and combatant is Enemy:
			(combatant as Enemy).exit_combat()
	for member: PartyMember in party.members:
		member.exit_combat()
	combat_ended.emit()


## Called by an enemy when it dies, so the fight can end mid-turn.
func on_enemy_died() -> void:
	_check_victory()


func _on_party_wiped() -> void:
	if in_combat:
		log_line("[color=#ff7070][b]The whole party has fallen.[/b][/color]")
	in_combat = false
	combat_ended.emit()
