extends CanvasLayer
## Combat UI, built in code:
## - top center: turn order for the current round (the active one
##   highlighted) and whose turn it is;
## - bottom center: the action bar. Attack buttons (Sword, Fireball; keys 1
##   and 2) are always there, and hovering one shows its damage, cost, range
##   and hit bonus. On the player's turn the bar also shows the action (a
##   pip) and the movement left (a bar with the meters). What a hovered or
##   chosen attack, a hovered path or the walk in progress will use is shown
##   in yellow on them: the pip blinks, the bar marks the meters it costs;
## - middle of the screen: short messages, e.g. why an attack can't happen;
## - top right: the dice of the last attack roll (the d20 spins, lands on the
##   natural roll, then shows the total, hit or miss, and the damage);
## - bottom left: the combat log with every roll;
## - next to the mouse: the hovered enemy's health and armor class and the
##   hit chance of the chosen attack, or the length of the path preview.

@export var player: Player
@export var combat: CombatManager

const PANEL_COLOR := Color(0.06, 0.07, 0.1, 0.8)
const ACTIVE_COLOR := Color(0.95, 0.78, 0.3)
const HIT_COLOR := Color(0.45, 0.95, 0.5)
const MISS_COLOR := Color(1.0, 0.45, 0.4)
const LOG_LINES: int = 9
const MOVE_COLOR := Color(0.45, 0.8, 1.0)
const COST_COLOR := Color(1.0, 0.82, 0.25)
const SPENT_COLOR := Color(0.25, 0.27, 0.33)

var _order_box: HBoxContainer
var _turn_label: Label
var _round_label: Label
var _top: VBoxContainer
var _bar: PanelContainer
var _sword_button: Button
var _fire_button: Button
var _turn_info: HBoxContainer
var _move_bar: Control
var _move_label: Label
var _move_cost_label: Label
var _action_pip: Control
var _action_label: Label
var _ability_tip: PanelContainer
var _ability_tip_label: RichTextLabel
var _blink: float = 0.0
var _end_button: Button
var _log: RichTextLabel
var _log_panel: PanelContainer
var _lines: Array[String] = []
var _tooltip: PanelContainer
var _tooltip_label: RichTextLabel
var _hint: Label
var _toast: Label
var _toast_tween: Tween
var _dice_panel: PanelContainer
var _dice_face: Control
var _dice_number: Label
var _dice_title: Label
var _dice_total: Label
var _dice_result: Label
var _dice_damage: Label
var _dice_color: Color = Color.WHITE
var _dice_tween: Tween
var _dice_serial: int = 0


func _ready() -> void:
	_build()
	if combat != null:
		combat.logged.connect(_on_logged)
		combat.notified.connect(_on_notified)
		combat.attack_rolled.connect(_on_attack_rolled)
		combat.combat_started.connect(_refresh)
		combat.combat_ended.connect(_refresh)
		combat.turn_started.connect(func(_c: Node3D) -> void: _refresh())
		combat.order_changed.connect(_refresh)
	if player != null:
		player.turn_state_changed.connect(_refresh_bar)
	_refresh()


func _process(delta: float) -> void:
	_update_tooltip()
	_blink += delta
	if _turn_info.visible:
		_update_costs()


# ---------------------------------------------------------------- building

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Turn order (top center)
	_top = VBoxContainer.new()
	_top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top.offset_top = 10.0
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top)
	_round_label = _label("", 13, Color(0.8, 0.82, 0.9))
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top.add_child(_round_label)
	_order_box = HBoxContainer.new()
	_order_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_order_box.add_theme_constant_override("separation", 6)
	_top.add_child(_order_box)
	_turn_label = _label("", 22, ACTIVE_COLOR)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_top.add_child(_turn_label)

	# Action bar (bottom center)
	_bar = _panel()
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_bottom = -14.0
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_bar.add_child(row)
	_sword_button = _attack_button("1  Sword", Player.Attack.MELEE)
	row.add_child(_sword_button)
	_fire_button = _attack_button("2  Fireball", Player.Attack.FIREBALL)
	row.add_child(_fire_button)
	_turn_info = HBoxContainer.new()
	_turn_info.add_theme_constant_override("separation", 12)
	row.add_child(_turn_info)
	_turn_info.add_child(VSeparator.new())
	var action_col := VBoxContainer.new()
	action_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_turn_info.add_child(action_col)
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	action_col.add_child(action_row)
	_action_pip = Control.new()
	_action_pip.custom_minimum_size = Vector2(20, 20)
	_action_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action_pip.draw.connect(_draw_action_pip)
	action_row.add_child(_action_pip)
	_action_label = _label("", 13, Color.WHITE)
	_action_label.custom_minimum_size = Vector2(92, 0)
	action_row.add_child(_action_label)
	var move_col := VBoxContainer.new()
	_turn_info.add_child(move_col)
	var move_row := HBoxContainer.new()
	move_col.add_child(move_row)
	_move_label = _label("", 13, Color.WHITE)
	_move_label.custom_minimum_size = Vector2(110, 0)
	move_row.add_child(_move_label)
	_move_cost_label = _label("", 13, COST_COLOR)
	move_row.add_child(_move_cost_label)
	_move_bar = Control.new()
	_move_bar.custom_minimum_size = Vector2(170, 12)
	_move_bar.draw.connect(_draw_move_bar)
	move_col.add_child(_move_bar)
	_end_button = Button.new()
	_end_button.text = "End turn (Space)"
	_end_button.focus_mode = Control.FOCUS_NONE
	_end_button.pressed.connect(func() -> void: player.end_turn())
	_turn_info.add_child(_end_button)

	# Controls hint (just above the bar)
	_hint = _label("Right click: walk · choose an attack (1 / 2), then left click an enemy · Esc: cancel · Q/E: turn camera · wheel: zoom",
			12, Color(0.9, 0.9, 0.95, 0.85))
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_bottom = -64.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_hint)

	# Messages (middle of the screen, a bit above center)
	_toast = _label("", 18, Color(1.0, 0.9, 0.6))
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.offset_top = -150.0
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	root.add_child(_toast)

	_build_dice(root)

	# Attack details, shown above the bar while a button is hovered.
	_ability_tip = _panel()
	_ability_tip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ability_tip.offset_bottom = -78.0
	_ability_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ability_tip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ability_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_tip.visible = false
	root.add_child(_ability_tip)
	_ability_tip_label = RichTextLabel.new()
	_ability_tip_label.bbcode_enabled = true
	_ability_tip_label.fit_content = true
	_ability_tip_label.scroll_active = false
	_ability_tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_ability_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_tip_label.add_theme_font_size_override("normal_font_size", 13)
	_ability_tip_label.add_theme_font_size_override("bold_font_size", 15)
	_ability_tip.add_child(_ability_tip_label)

	# Combat log (bottom left)
	_log_panel = _panel()
	_log_panel.visible = false
	_log_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_log_panel.offset_left = 12.0
	_log_panel.offset_bottom = -12.0
	_log_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log_panel)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.fit_content = true
	_log.scroll_active = false
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size = Vector2(225, 0)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 12)
	_log.add_theme_font_size_override("bold_font_size", 12)
	_log_panel.add_child(_log)

	# Hover tooltip
	_tooltip = _panel()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	root.add_child(_tooltip)
	_tooltip_label = RichTextLabel.new()
	_tooltip_label.bbcode_enabled = true
	_tooltip_label.fit_content = true
	_tooltip_label.scroll_active = false
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label.add_theme_font_size_override("normal_font_size", 13)
	_tooltip_label.add_theme_font_size_override("bold_font_size", 13)
	_tooltip.add_child(_tooltip_label)


## The dice box on the right: who attacks whom, a d20 with the natural roll,
## the total against the armor class, hit or miss, and the damage roll.
func _build_dice(root: Control) -> void:
	_dice_panel = _panel()
	_dice_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_dice_panel.offset_right = -12.0
	_dice_panel.offset_top = 64.0
	_dice_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dice_panel.modulate.a = 0.0
	root.add_child(_dice_panel)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	col.custom_minimum_size = Vector2(210, 0)
	_dice_panel.add_child(col)
	_dice_title = _label("", 13, Color(0.85, 0.87, 0.95))
	_dice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_dice_title)

	_dice_face = Control.new()
	_dice_face.custom_minimum_size = Vector2(96, 96)
	_dice_face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dice_face.pivot_offset = Vector2(48, 48)
	_dice_face.draw.connect(_draw_d20)
	col.add_child(_dice_face)
	_dice_number = _label("20", 34, Color.WHITE)
	_dice_number.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dice_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dice_face.add_child(_dice_number)

	_dice_total = _label("", 14, Color.WHITE)
	_dice_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_dice_total)
	_dice_result = _label("", 22, Color.WHITE)
	_dice_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_dice_result)
	_dice_damage = _label("", 13, Color(1.0, 0.85, 0.55))
	_dice_damage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_dice_damage)


## A d20 seen from the front: a hexagon with a triangle inside.
func _draw_d20() -> void:
	var c := Vector2(48, 48)
	var r: float = 44.0
	var outer := PackedVector2Array()
	for i: int in 6:
		var a: float = PI / 6.0 + i * PI / 3.0
		outer.append(c + Vector2(cos(a), sin(a)) * r)
	_dice_face.draw_colored_polygon(outer, Color(0.16, 0.13, 0.28))
	var inner := PackedVector2Array([c + Vector2(0, -r * 0.62), c + Vector2(r * 0.6, r * 0.38), c + Vector2(-r * 0.6, r * 0.38)])
	_dice_face.draw_colored_polygon(inner, Color(0.24, 0.2, 0.4))
	outer.append(outer[0])
	_dice_face.draw_polyline(outer, _dice_color, 3.0, true)
	inner.append(inner[0])
	_dice_face.draw_polyline(inner, Color(_dice_color, 0.5), 1.5, true)


func _attack_button(text: String, kind: int) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(110, 40)
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(func() -> void:
		player.select_attack(kind)
		_refresh_bar())
	button.mouse_entered.connect(func() -> void: _show_ability_tip(kind))
	button.mouse_exited.connect(func() -> void:
		_ability_tip.visible = false
		player.hovered_attack = Player.NO_ATTACK)
	return button


## Damage (with its range of results), cost, reach and hit bonus of an attack.
func _show_ability_tip(kind: int) -> void:
	player.hovered_attack = kind
	var melee: bool = kind == Player.Attack.MELEE
	var dice: String = player.melee_damage if melee else player.fireball_damage
	var span: Vector2i = _dice_span(dice)
	var text: String = "[b]%s[/b]\n" % ("Sword" if melee else "Fireball")
	text += "Damage: [color=#ffd080]%s[/color]  (%d–%d, x2 dice on a critical)\n" % [dice, span.x, span.y]
	text += "Cost: [color=#ffd25a]1 action[/color]\n"
	text += "Range: %.1f m%s\n" % [player.melee_range if melee else player.fireball_range,
			"" if melee else ", needs a clear shot (enemies and obstacles block it)"]
	text += "To hit: d20 + %d against the target's AC" % player.attack_bonus
	_ability_tip_label.text = text
	_ability_tip.visible = true
	_ability_tip.reset_size()


## Lowest and highest result of a dice notation like "2d6+2".
func _dice_span(notation: String) -> Vector2i:
	var expr: String = notation.replace(" ", "").to_lower()
	var bonus: int = 0
	var plus: int = expr.find("+")
	if plus >= 0:
		bonus = int(expr.substr(plus + 1))
		expr = expr.substr(0, plus)
	var parts: PackedStringArray = expr.split("d")
	var count: int = 1 if parts[0] == "" else int(parts[0])
	return Vector2i(count + bonus, count * int(parts[1]) + bonus)


# ---------------------------------------------------------------- updates

func _refresh() -> void:
	var fighting: bool = combat != null and combat.in_combat
	_top.visible = fighting
	for child: Node in _order_box.get_children():
		child.queue_free()
	if fighting:
		_round_label.text = "Round %d" % combat.round_number
		for combatant: Node3D in combat.order:
			if not is_instance_valid(combatant):
				continue
			var dead: bool = combatant != player and (combatant as Enemy).is_dead()
			var active: bool = combatant == combat.current
			var text: String = "You" if combatant == player else (combatant as Enemy).display_name
			var color: Color = ACTIVE_COLOR if active else (Color(0.5, 0.5, 0.55) if dead else Color.WHITE)
			var chip := _panel()
			chip.add_child(_label(text, 14, color))
			if active:
				var style := chip.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
				style.border_color = ACTIVE_COLOR
				style.set_border_width_all(2)
				chip.add_theme_stylebox_override("panel", style)
			_order_box.add_child(chip)
		if combat.current == player:
			_turn_label.text = "Your turn"
		elif is_instance_valid(combat.current):
			_turn_label.text = "%s's turn" % (combat.current as Enemy).display_name
		else:
			_turn_label.text = ""
	_refresh_bar()


func _refresh_bar() -> void:
	if player == null:
		return
	var my_turn: bool = player.in_combat and player.my_turn
	var can_choose: bool = not player.in_combat or (my_turn and player.action_left)
	_sword_button.disabled = not can_choose
	_fire_button.disabled = not can_choose
	_sword_button.set_pressed_no_signal(player.selected_attack == Player.Attack.MELEE)
	_fire_button.set_pressed_no_signal(player.selected_attack == Player.Attack.FIREBALL)
	_turn_info.visible = my_turn
	_hint.visible = not player.in_combat
	if my_turn:
		_update_costs()


## Movement and action on the bar, with what the current choice would use.
func _update_costs() -> void:
	var cost: float = player.pending_move_cost()
	_move_label.text = "Move: %.1f / %.0f m" % [player.move_left, player.move_range]
	_move_cost_label.text = "−%.1f m" % cost if cost > 0.05 else ""
	_move_bar.queue_redraw()
	var previewing: bool = player.action_left and (player.selected_attack != Player.NO_ATTACK
			or player.hovered_attack != Player.NO_ATTACK)
	if not player.action_left:
		_action_label.text = "Action 0 / 1"
		_action_label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.7))
	elif previewing:
		_action_label.text = "Action 1 / 1  −1"
		_action_label.add_theme_color_override("font_color", COST_COLOR)
	else:
		_action_label.text = "Action 1 / 1"
		_action_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	_action_pip.queue_redraw()


func _draw_move_bar() -> void:
	var size: Vector2 = _move_bar.size
	var full: float = maxf(player.move_range, 0.01)
	var left_w: float = size.x * clampf(player.move_left / full, 0.0, 1.0)
	var cost_w: float = size.x * clampf(player.pending_move_cost() / full, 0.0, 1.0)
	_move_bar.draw_rect(Rect2(Vector2.ZERO, size), SPENT_COLOR)
	_move_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(left_w, size.y)), MOVE_COLOR)
	if cost_w > 0.5:
		# The meters it would use: the right end of what is left.
		_move_bar.draw_rect(Rect2(Vector2(left_w - cost_w, 0.0), Vector2(cost_w, size.y)), COST_COLOR)
	for m: int in range(1, int(full)):
		var x: float = size.x * m / full
		_move_bar.draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(0, 0, 0, 0.35), 1.0)


## A green circle while the action is available, yellow and blinking while
## an attack would use it, gray when used.
func _draw_action_pip() -> void:
	var center := Vector2(10, 10)
	var previewing: bool = player.action_left and (player.selected_attack != Player.NO_ATTACK
			or player.hovered_attack != Player.NO_ATTACK)
	var color: Color = Color(0.35, 0.85, 0.45)
	if not player.action_left:
		color = SPENT_COLOR
	elif previewing:
		color = COST_COLOR.lerp(Color(0.35, 0.85, 0.45), 0.5 + 0.5 * sin(_blink * 8.0))
	_action_pip.draw_circle(center, 9.0, color)
	_action_pip.draw_arc(center, 9.0, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.5, true)


func _update_tooltip() -> void:
	if player == null:
		return
	var text: String = ""
	var enemy: Enemy = player.hovered_enemy
	if enemy != null and is_instance_valid(enemy) and not enemy.is_dead():
		text = "[b]%s[/b]   HP %d / %d   AC %d" % [enemy.display_name, ceili(enemy.health),
				ceili(enemy.max_health), enemy.armor_class]
		if player.selected_attack == Player.NO_ATTACK:
			text += "\n[color=#b0b0bb]Choose an attack (1 / 2), then click[/color]"
		else:
			text += "\n" + _attack_line(player.describe_attack(enemy, player.selected_attack),
					"Sword" if player.selected_attack == Player.Attack.MELEE else "Fireball")
	elif player.move_preview["visible"]:
		var distance: float = player.move_preview["distance"]
		if player.move_preview["reachable"]:
			text = "Walk %.1f m" % distance
		else:
			text = "[color=#ff8a80]%.1f m: you can walk %.1f m of it[/color]" % [distance, player.move_left]
	if text == "":
		_tooltip.visible = false
		return
	_tooltip_label.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var view: Vector2 = get_viewport().get_visible_rect().size
	var pos: Vector2 = mouse + Vector2(18, 18)
	pos.x = minf(pos.x, view.x - _tooltip.size.x - 4.0)
	pos.y = minf(pos.y, view.y - _tooltip.size.y - 4.0)
	_tooltip.position = pos


func _attack_line(info: Dictionary, title: String) -> String:
	if not info["in_range"]:
		return "[color=#ff8a80]%s: out of range (%.1f / %.0f m)[/color]" % [title, info["distance"], info["range"]]
	if info["blocker"] != "":
		return "[color=#ff8a80]%s: blocked, %s is in the way[/color]" % [title, info["blocker"]]
	return "%s: [color=#ffd080]%d%%[/color] to hit, %s" % [title, roundi(float(info["chance"]) * 100.0), info["damage"]]


# ---------------------------------------------------------------- events

func _on_logged(text: String) -> void:
	_lines.append(text)
	while _lines.size() > LOG_LINES:
		_lines.pop_front()
	_log.text = "\n".join(_lines)
	_log_panel.visible = true


func _on_notified(text: String) -> void:
	_toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


## Spins the d20 for a moment, lands on the natural roll, then shows the
## total, the result and the damage. Fades out after a few seconds.
func _on_attack_rolled(attacker: String, target: String, roll: Dictionary, damage: Dictionary) -> void:
	_dice_serial += 1
	var serial: int = _dice_serial
	if _dice_tween:
		_dice_tween.kill()
	_dice_panel.modulate.a = 1.0
	_dice_title.text = "%s → %s" % [attacker, target]
	_dice_total.text = ""
	_dice_result.text = ""
	_dice_damage.text = ""
	_dice_color = Color.WHITE
	_dice_number.add_theme_color_override("font_color", Color.WHITE)
	_dice_face.queue_redraw()

	# Spin: random faces, slowing down.
	var step: float = 0.04
	var spun: float = 0.0
	while spun < 0.6:
		if serial != _dice_serial:
			return
		_dice_number.text = str(randi_range(1, 20))
		_dice_face.rotation = randf_range(-0.35, 0.35)
		await get_tree().create_timer(step, true).timeout
		spun += step
		step *= 1.15
	if serial != _dice_serial:
		return

	var natural: int = roll["natural"]
	var hit: bool = roll["hit"]
	_dice_face.rotation = 0.0
	_dice_number.text = str(natural)
	_dice_color = HIT_COLOR if hit else MISS_COLOR
	if natural == 20:
		_dice_color = ACTIVE_COLOR
	_dice_number.add_theme_color_override("font_color", _dice_color)
	_dice_face.queue_redraw()
	_dice_total.text = "%d + %d = %d   vs AC %d" % [natural, roll["bonus"], roll["total"], roll["ac"]]
	if natural == 20:
		_dice_result.text = "CRITICAL HIT"
	elif natural == 1:
		_dice_result.text = "NATURAL 1, MISS"
	else:
		_dice_result.text = "HIT" if hit else "MISS"
	_dice_result.add_theme_color_override("font_color", _dice_color)
	if hit and not damage.is_empty():
		_dice_damage.text = "Damage %s = %d" % [damage["text"], damage["total"]]
	var pop := create_tween()
	_dice_face.scale = Vector2(1.25, 1.25)
	pop.tween_property(_dice_face, "scale", Vector2.ONE, 0.15)

	_dice_tween = create_tween()
	_dice_tween.tween_interval(3.0)
	_dice_tween.tween_property(_dice_panel, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- helpers

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	return panel
