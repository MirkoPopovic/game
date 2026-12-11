class_name Party
extends Node3D
## The party: the player's chosen class plus the three other classes as
## companions. Spawns the members, owns all player input, and keeps track
## of which members are selected.
##
## Outside combat:
## - selection: click a portrait (or F1-F4) to control one member; Shift or
##   Ctrl adds or removes members; Ctrl+A (or the "All" button) selects the
##   whole party. The camera follows the first selected member (the leader).
## - right click the ground: every selected member walks there, keeping a
##   small formation around the clicked point. WASD moves them too.
## - choose an ability (1 / 2 or the action bar) and left-click an enemy:
##   the leader attacks and the fight starts with the party going first.
## In combat the member whose turn it is is the one controlled; the others
## wait. Right click walks, abilities and End turn work as before.

## Emitted when the selection or the controlled member changes.
signal selection_changed
## Emitted when every member has fallen.
signal wiped

const MEMBER_SCENE: PackedScene = preload("res://entities/party/party_member.tscn")
## Offsets (x to the right, z backward from the walking direction) for up
## to four members walking together.
const FORMATION: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(-1.3, 1.2), Vector2(1.3, 1.2), Vector2(0.0, 2.4)]

## Node the camera follows; it is pointed at the leader.
@export var camera: FollowCamera

var members: Array[PartyMember] = []
## Member under the mouse cursor's enemy, if any.
var hovered_enemy: Enemy
var _combat: CombatManager
var _mouse_ground: Vector3
var _mouse_on_ground: bool = false


func _ready() -> void:
	_combat = get_tree().get_first_node_in_group(&"combat") as CombatManager
	var order: Array[String] = [GameState.chosen_class]
	for class_id: String in HeroClasses.ORDER:
		if class_id != GameState.chosen_class:
			order.append(class_id)
	for i: int in order.size():
		var member := MEMBER_SCENE.instantiate() as PartyMember
		member.setup(order[i], i == 0)
		member.name = HeroClasses.get_data(order[i])["name"]
		var spot: Vector2 = FORMATION[i]
		member.position = Vector3(spot.x, 0.0, spot.y)
		add_child(member)
		member.died.connect(_on_member_died)
		members.append(member)
	select_only(members[0])


func _process(_delta: float) -> void:
	_update_mouse()
	var controlled: PartyMember = controlled_member()
	for member: PartyMember in members:
		if member == controlled:
			member.update_preview(_mouse_on_ground, _mouse_ground, hovered_enemy != null)
		else:
			# Only the controlled member may show the line to the mouse.
			member.update_preview(false, Vector3.ZERO, false)
		if camera != null and camera.target != controlled:
			camera.target = controlled
	_update_wasd()


func _unhandled_input(event: InputEvent) -> void:
	var controlled: PartyMember = controlled_member()
	if controlled == null:
		return
	if event.is_action_pressed(&"click"):
		if controlled.selected_ability != PartyMember.NO_ABILITY and hovered_enemy != null:
			controlled.try_attack(hovered_enemy, controlled.selected_ability)
		elif hovered_enemy != null and _combat != null:
			_combat.notify("Choose an ability first: the buttons below, or 1 / 2")
	elif event.is_action_pressed(&"move_to"):
		if _mouse_on_ground and hovered_enemy == null:
			_order_walk(_mouse_ground)
	elif event.is_action_pressed(&"ui_cancel"):
		controlled.select_ability(PartyMember.NO_ABILITY)
	elif event.is_action_pressed(&"end_turn"):
		controlled.end_turn()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key_event := event as InputEventKey
		var key: Key = key_event.physical_keycode
		if key == KEY_1 or key == KEY_2 or key == KEY_3:
			controlled.select_ability(key - KEY_1)
		elif key >= KEY_F1 and key <= KEY_F4:
			var index: int = key - KEY_F1
			if index < members.size():
				click_member(members[index], key_event.shift_pressed or key_event.ctrl_pressed)
		elif key == KEY_A and (key_event.ctrl_pressed or key_event.meta_pressed):
			select_all()


# ---------------------------------------------------------------- selection

## The member the player is acting with: the one whose turn it is in
## combat, otherwise the leader (first selected).
func controlled_member() -> PartyMember:
	if _combat != null and _combat.in_combat:
		return _combat.current as PartyMember
	for member: PartyMember in members:
		if member.selected and not member.is_dead():
			return member
	return null


func selected_members() -> Array[PartyMember]:
	var out: Array[PartyMember] = []
	for member: PartyMember in members:
		if member.selected and not member.is_dead():
			out.append(member)
	return out


## Portrait click: select only this member, or with `add` toggle it in the
## selection. Ignored in combat (turns decide who acts).
func click_member(member: PartyMember, add: bool) -> void:
	if member.is_dead() or (_combat != null and _combat.in_combat):
		return
	if add:
		if member.selected and selected_members().size() > 1:
			member.set_selected(false)
		else:
			member.set_selected(true)
	else:
		select_only(member)
		return
	selection_changed.emit()


func select_only(member: PartyMember) -> void:
	for other: PartyMember in members:
		other.set_selected(other == member)
	selection_changed.emit()


func select_all() -> void:
	if _combat != null and _combat.in_combat:
		return
	for member: PartyMember in members:
		member.set_selected(not member.is_dead())
	selection_changed.emit()


func living_members() -> Array[PartyMember]:
	var out: Array[PartyMember] = []
	for member: PartyMember in members:
		if not member.is_dead():
			out.append(member)
	return out


## The living member closest to `point`, or null. With `in_combat_only`
## only members taking part in the fight count.
func nearest_member(point: Vector3, in_combat_only: bool = false) -> PartyMember:
	var best: PartyMember = null
	var best_distance: float = INF
	for member: PartyMember in members:
		if member.is_dead() or (in_combat_only and not member.in_combat):
			continue
		var d: float = member.global_position.distance_squared_to(point)
		if d < best_distance:
			best_distance = d
			best = member
	return best


## Splits XP from a kill evenly among the living members.
func share_xp(amount: int) -> void:
	var alive: Array[PartyMember] = living_members()
	if alive.is_empty():
		return
	var each: int = maxi(roundi(float(amount) / alive.size()), 1)
	for member: PartyMember in alive:
		member.add_xp(each)


# ---------------------------------------------------------------- moving

## Sends the selected members (or, in combat, the one whose turn it is) to
## `point`. Several members spread into the formation, facing the way the
## leader walks.
func _order_walk(point: Vector3) -> void:
	if _combat != null and _combat.in_combat:
		var active := _combat.current as PartyMember
		if active != null and active.my_turn:
			active.walk_to(point)
		else:
			_combat.notify("Wait for your turn")
		return
	var group: Array[PartyMember] = selected_members()
	if group.is_empty():
		return
	var forward: Vector3 = point - group[0].global_position
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.01 else Vector3.FORWARD
	var right: Vector3 = forward.cross(Vector3.UP)
	for i: int in group.size():
		var offset: Vector2 = FORMATION[i]
		group[i].walk_to(point + right * offset.x - forward * offset.y)


## WASD moves every selected member the same way (only outside combat for
## companions; in combat, only the member whose turn it is).
func _update_wasd() -> void:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var direction := Vector3.ZERO
	if input != Vector2.ZERO:
		direction = Vector3(input.x, 0.0, input.y)
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			direction = direction.rotated(Vector3.UP, cam.global_rotation.y)
	var in_combat: bool = _combat != null and _combat.in_combat
	for member: PartyMember in members:
		var moves: bool = (in_combat and member == _combat.current) or (not in_combat and member.selected)
		member.set_walk_input(direction if moves else Vector3.ZERO)


# ---------------------------------------------------------------- mouse

## Finds the living enemy under the cursor (and highlights it) and the
## point on the ground under the cursor.
func _update_mouse() -> void:
	var found: Enemy = null
	_mouse_on_ground = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var mouse: Vector2 = get_viewport().get_mouse_position()
		var from: Vector3 = cam.project_ray_origin(mouse)
		var dir: Vector3 = cam.project_ray_normal(mouse)
		var exclude: Array[RID] = []
		for member: PartyMember in members:
			exclude.append(member.get_rid())
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0, 0xFFFFFFFF, exclude)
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


func _on_member_died() -> void:
	if living_members().is_empty():
		wiped.emit()
		return
	if _combat != null:
		_combat.on_member_died()
	# Keep at least one living member selected.
	if selected_members().is_empty():
		select_only(living_members()[0])
	selection_changed.emit()
