class_name CombatManager
extends Node
## Runs turn-based combat. Outside combat everything moves in real time.
##
## Combat starts when an enemy notices the player or the player attacks one
## (`start_combat`). Every living enemy within `join_radius` of the ones that
## started it joins, so a whole group fights together. Everyone rolls
## initiative (d20 + bonus) once, and turns go in that order, round after
## round, until all enemies in the fight are dead (back to exploring) or the
## player dies. An enemy that notices the player during a fight joins at the
## end of the order.

signal combat_started
signal combat_ended
## Emitted when a new turn begins; `combatant` is the Player or an Enemy.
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

@export var player: Player
## Enemies this close (in meters) to one that starts a fight join it.
@export var join_radius: float = 12.0

var in_combat: bool = false
var current: Node3D
var round_number: int = 0
## Combatants in turn order.
var order: Array[Node3D] = []
var _initiative: Dictionary = {}
var _turn_index: int = 0


func _ready() -> void:
	add_to_group(&"combat")
	if player != null:
		player.died.connect(_on_player_died)


## Starts a fight with `triggers` and their nearby allies. If combat is
## already running, they join it instead. `player_first` gives the player the
## first turn (they started the fight).
func start_combat(triggers: Array[Enemy], player_first: bool) -> void:
	if in_combat:
		for enemy: Enemy in triggers:
			join(enemy)
		return
	if player == null or player.is_dead():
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

	log_line("[b]Combat![/b]" + (" You strike first." if player_first else " You have been spotted."))
	_add_combatant(player, player.initiative_bonus, 100 if player_first else 0)
	for enemy: Enemy in enemies:
		_add_combatant(enemy, enemy.initiative_bonus, 0)
		enemy.enter_combat()
	player.enter_combat()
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


func is_players_turn() -> bool:
	return in_combat and current == player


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


## The first thing between `from` and `to` other than `shooter` and
## `target`: an enemy, the player or an obstacle. Returns null when the shot
## is clear.
static func shot_blocker(world: World3D, from: Vector3, to: Vector3, shooter: CollisionObject3D,
		target: CollisionObject3D) -> Object:
	var exclude: Array[RID] = [shooter.get_rid(), target.get_rid()]
	var hit: Dictionary = world.direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude))
	if hit.is_empty():
		return null
	return hit["collider"]


## How to name a blocker in a message.
static func describe_blocker(blocker: Object) -> String:
	if blocker is Enemy:
		return (blocker as Enemy).display_name
	if blocker is Player:
		return "you"
	return "an obstacle"


## True if nothing but characters is between `from` and `to`. Characters
## (the player, enemies) never block line of sight.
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
	visual.reset_physics_interpolation()
	var duration: float = maxf(from.distance_to(to) / maxf(speed, 0.1), 0.05)
	var tween: Tween = visual.create_tween()
	tween.tween_property(visual, "global_position", to, duration)
	await tween.finished
	visual.queue_free()


func _add_combatant(combatant: Node3D, bonus: int, extra: int) -> void:
	var roll: Dictionary = Dice.roll("1d20+%d" % bonus)
	var name_text: String = "You" if combatant == player else (combatant as Enemy).display_name
	log_line("  %s: initiative %s = %d" % [name_text, roll["text"], roll["total"]])
	_initiative[combatant] = int(roll["total"]) + extra
	order.append(combatant)
	# Highest first; on a tie the player goes first.
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var ia: int = _initiative[a]
		var ib: int = _initiative[b]
		if ia == ib:
			return a == player
		return ia > ib)


## The turn loop. Each combatant's turn is awaited: the player ends theirs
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
		if combatant == player:
			player.begin_turn()
			await player.turn_ended
		else:
			await (combatant as Enemy).take_turn(player)
		_check_victory()
	current = null


func _is_dead(combatant: Node3D) -> bool:
	if combatant == player:
		return player.is_dead()
	return (combatant as Enemy).is_dead()


## Ends the fight once every enemy in it is dead.
func _check_victory() -> void:
	if not in_combat:
		return
	for combatant: Node3D in order:
		if combatant != player and is_instance_valid(combatant) and not _is_dead(combatant):
			return
	in_combat = false
	log_line("[color=#8fd18f][b]Victory.[/b][/color] Back to exploring.")
	player.exit_combat()
	combat_ended.emit()


## Called by an enemy when it dies, so the fight can end mid-turn.
func on_enemy_died() -> void:
	_check_victory()


func _on_player_died() -> void:
	if in_combat:
		log_line("[color=#ff7070][b]You died.[/b][/color]")
	in_combat = false
	combat_ended.emit()
