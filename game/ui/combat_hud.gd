extends CanvasLayer
## Combat UI, built in code:
## - top center: turn order for the current round (the active one
##   highlighted) and whose turn it is;
## - bottom center: the action bar of the member being controlled (the
##   leader of the selection, or in combat the member whose turn it is): its
##   ability buttons (keys 1, 2) with their AP (and mana) cost, greyed out
##   when not affordable; hovering one shows its damage, cost, range, weight
##   and hit bonus. On a member's turn the bar also shows the action points
##   (6 pips, filled = available) and the meters already paid for this turn.
##   What a hovered or chosen attack, a hovered path or the walk in progress
##   will cost blinks yellow on the pips;
## - middle of the screen: short messages, e.g. why an attack can't happen;
## - top right: the dice of the last attack roll (the d20 spins, lands on the
##   natural roll, then shows the total, hit or miss, and the damage);
## - bottom left: the combat log with every roll;
## - next to the mouse: the hovered enemy's health and armor class and the
##   hit chance of the chosen attack (against AC or MR), or the length and
##   AP cost of the path preview.

@export var party: Party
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
## The member the bar shows (the one being controlled).
var player: PartyMember
var _ability_row: HBoxContainer
var _ability_buttons: Array[Button] = []
var _name_label: Label
var _turn_info: HBoxContainer
var _ap_pips: Control
var _ap_label: Label
var _move_label: Label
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
		combat.turn_started.connect(func(_c: Node3D) -> void: _rebind())
		combat.combat_ended.connect(_rebind)
	if party != null:
		party.selection_changed.connect(_rebind)
	_rebind()
	_refresh()


## Points the bar at the member being controlled now, and rebuilds its
## ability buttons when that changes.
func _rebind() -> void:
	var member: PartyMember = party.controlled_member() if party != null else null
	if member == player:
		_refresh_bar()
		return
	if player != null and is_instance_valid(player) and player.turn_state_changed.is_connected(_refresh_bar):
		player.turn_state_changed.disconnect(_refresh_bar)
	player = member
	if player != null:
		player.turn_state_changed.connect(_refresh_bar)
	for button: Button in _ability_buttons:
		button.queue_free()
	_ability_buttons.clear()
	_ability_tip.visible = false
	if player != null:
		_name_label.text = player.display_name
		for i: int in player.abilities.size():
			var ability: Dictionary = player.abilities[i]
			var cost: String = "%d AP" % player.ability_ap(i)
			if int(ability["mana"]) > 0:
				cost += " · %d mana" % ability["mana"]
			var button: Button = _attack_button("%d  %s\n%s" % [i + 1, ability["name"], cost], i)
			_ability_row.add_child(button)
			_ability_buttons.append(button)
	_refresh_bar()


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
	_name_label = _label("", 15, ACTIVE_COLOR)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_name_label)
	_ability_row = HBoxContainer.new()
	_ability_row.add_theme_constant_override("separation", 8)
	row.add_child(_ability_row)
	_turn_info = HBoxContainer.new()
	_turn_info.add_theme_constant_override("separation", 12)
	row.add_child(_turn_info)
	_turn_info.add_child(VSeparator.new())
	var ap_col := VBoxContainer.new()
	ap_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_turn_info.add_child(ap_col)
	_ap_pips = Control.new()
	_ap_pips.custom_minimum_size = Vector2(ActionPoints.MAX * 24, 22)
	_ap_pips.draw.connect(_draw_ap_pips)
	ap_col.add_child(_ap_pips)
	var ap_row := HBoxContainer.new()
	ap_row.add_theme_constant_override("separation", 10)
	ap_col.add_child(ap_row)
	_ap_label = _label("", 13, Color.WHITE)
	_ap_label.custom_minimum_size = Vector2(70, 0)
	ap_row.add_child(_ap_label)
	_move_label = _label("", 12, MOVE_COLOR)
	_move_label.custom_minimum_size = Vector2(110, 0)
	ap_row.add_child(_move_label)
	_end_button = Button.new()
	_end_button.text = "End turn (Space)"
	_end_button.focus_mode = Control.FOCUS_NONE
	_end_button.pressed.connect(func() -> void:
		if player != null:
			player.end_turn())
	_turn_info.add_child(_end_button)

	# Controls hint (just above the bar)
	_hint = _label("Portraits / F1-F4: choose who you control (Shift: add, Ctrl+A: all) · Right click: walk · 1 / 2 then left click an enemy: attack · Esc: cancel · Q/E, wheel: camera",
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
	button.custom_minimum_size = Vector2(130, 40)
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(func() -> void:
		if player != null:
			player.select_ability(kind)
		_refresh_bar())
	button.mouse_entered.connect(func() -> void: _show_ability_tip(kind))
	button.mouse_exited.connect(func() -> void:
		_ability_tip.visible = false
		if player != null:
			player.hovered_ability = PartyMember.NO_ABILITY)
	return button


## Damage (with its range of results), cost, reach and hit bonus of an ability.
func _show_ability_tip(kind: int) -> void:
	if player == null or kind >= player.abilities.size():
		return
	player.hovered_ability = kind
	var ability: Dictionary = player.abilities[kind]
	var numbers: Dictionary = player.ability_numbers(kind)
	var span: Vector2i = _dice_span(numbers["damage"])
	var spell: bool = numbers["spell"]
	var kind_text: String = ability["kind"]
	if not spell:
		kind_text = "%s %s" % [String(Gear.weapon(ability["weight"])["name"]).to_lower(), kind_text]
	var text: String = "[b]%s[/b]  (%s, %s)\n" % [ability["name"], kind_text, ability["stat"]]
	text += "Damage: [color=#ffd080]%s[/color]  (%d–%d, x2 dice on a critical)\n" % [numbers["damage"], span.x, span.y]
	if spell:
		text += "Ignores armor (DR); at least 1 on a hit\n"
	else:
		text += "Minus the target's DR%s; at least 1 on a hit\n" % (
				" − %d penetration" % numbers["penetration"] if int(numbers["penetration"]) > 0 else "")
	var cost: String = "%d AP" % numbers["ap"]
	if player.in_combat:
		cost += " (you have %d)" % player.ap.ap
	if int(ability["mana"]) > 0:
		cost += " + %d mana (you have %d)" % [ability["mana"], int(player.mana)]
	text += "Cost: [color=#ffd25a]%s[/color]\n" % cost
	text += "Range: %.1f m%s\n" % [float(ability["range"]),
			"" if ability["kind"] == "melee" else ", needs a clear shot (enemies and obstacles block it)"]
	var modifier: int = Gear.hit_modifier(ability)
	text += "To hit: d20 + %d%s against the target's %s · critical on %d+" % [numbers["bonus"],
			" (weight %+d)" % modifier if modifier != 0 else "", "MR" if spell else "AC", numbers["crit_from"]]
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
			var dead: bool = (combatant as PartyMember).is_dead() if combatant is PartyMember else (combatant as Enemy).is_dead()
			var active: bool = combatant == combat.current
			var text: String = CombatManager.combatant_name(combatant)
			var color: Color = ACTIVE_COLOR if active else (Color(0.5, 0.5, 0.55) if dead
					else (Color(0.6, 0.85, 1.0) if combatant is PartyMember else Color(1.0, 0.7, 0.65)))
			var chip := _panel()
			chip.add_child(_label(text, 14, color))
			if active:
				var style := chip.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
				style.border_color = ACTIVE_COLOR
				style.set_border_width_all(2)
				chip.add_theme_stylebox_override("panel", style)
			_order_box.add_child(chip)
		if combat.current is PartyMember:
			_turn_label.text = "Your turn: %s" % (combat.current as PartyMember).display_name
		elif is_instance_valid(combat.current):
			_turn_label.text = "%s's turn" % CombatManager.combatant_name(combat.current)
		else:
			_turn_label.text = ""
	_refresh_bar()


func _refresh_bar() -> void:
	_bar.visible = player != null
	if player == null:
		return
	var my_turn: bool = player.in_combat and player.my_turn
	for i: int in _ability_buttons.size():
		var button: Button = _ability_buttons[i]
		button.disabled = not player.can_use(i)
		button.set_pressed_no_signal(player.selected_ability == i)
	_turn_info.visible = my_turn
	_hint.visible = not player.in_combat
	if my_turn:
		_update_costs()


## AP and the paid meters on the bar, with what the current choice would cost.
func _update_costs() -> void:
	var cost: int = player.pending_ap_cost()
	var have: int = player.ap.ap
	_ap_label.text = "AP %d / %d" % [have, ActionPoints.MAX]
	if cost > have:
		_ap_label.text += "  −%d!" % cost
		_ap_label.add_theme_color_override("font_color", MISS_COLOR)
	elif cost > 0:
		_ap_label.text += "  −%d" % cost
		_ap_label.add_theme_color_override("font_color", COST_COLOR)
	else:
		_ap_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if have > 0 else Color(0.65, 0.65, 0.7))
	var budget: float = player.ap.move_budget
	_move_label.text = "+%.1f m paid" % budget if budget > 0.05 else "%.1f m per AP" % player.ap.meters_per_ap
	_ap_pips.queue_redraw()


## Six pips: green = AP available, yellow and blinking = what the hovered or
## chosen action would cost, gray = empty.
func _draw_ap_pips() -> void:
	if player == null:
		return
	var have: int = player.ap.ap
	var cost: int = mini(player.pending_ap_cost(), have)
	var blink: float = 0.5 + 0.5 * sin(_blink * 8.0)
	for i: int in ActionPoints.MAX:
		var center := Vector2(11 + i * 24, 11)
		var color: Color = SPENT_COLOR
		if i < have - cost:
			color = Color(0.35, 0.85, 0.45)
		elif i < have:
			color = COST_COLOR.lerp(Color(0.35, 0.85, 0.45), blink * 0.6)
		_ap_pips.draw_circle(center, 9.0, color)
		_ap_pips.draw_arc(center, 9.0, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.5, true)
	# A path too long for the AP: a red mark after the last pip.
	if player.pending_ap_cost() > have:
		_ap_pips.draw_circle(Vector2(11 + have * 24, 11), 4.0, Color(MISS_COLOR, blink))


func _update_tooltip() -> void:
	if player == null:
		_tooltip.visible = false
		return
	var text: String = ""
	var enemy: Enemy = party.hovered_enemy
	if enemy != null and is_instance_valid(enemy) and not enemy.is_dead():
		text = "[b]%s[/b]   HP %d / %d   AC %d · DR %d · MR %d" % [enemy.display_name, ceili(enemy.health),
				ceili(enemy.max_health), enemy.armor_class, enemy.damage_reduction, enemy.magic_resist]
		if player.selected_ability == PartyMember.NO_ABILITY:
			text += "\n[color=#b0b0bb]Choose an ability (1 / 2), then click[/color]"
		else:
			text += "\n" + _attack_line(player.describe_attack(enemy, player.selected_ability),
					"%s: %s" % [player.display_name, player.abilities[player.selected_ability]["name"]])
	elif player.move_preview["visible"]:
		var distance: float = player.move_preview["distance"]
		var cost: int = player.move_preview["ap"]
		if player.move_preview["reachable"]:
			text = "Walk %.1f m · %d AP" % [distance, cost]
		else:
			text = "[color=#ff8a80]%.1f m (%d AP): you can walk %.1f m of it[/color]" % [distance, cost,
					player.ap.meters_available()]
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
	if not info["mana_ok"]:
		return "[color=#ff8a80]%s: not enough mana[/color]" % title
	if not info["ap_ok"]:
		return "[color=#ff8a80]%s: not enough AP[/color]" % title
	if info["blocker"] != "":
		return "[color=#ff8a80]%s: blocked, %s is in the way[/color]" % [title, info["blocker"]]
	var damage: String = info["damage"]
	if int(info["reduction"]) > 0:
		damage += " − DR %d" % info["reduction"]
	return "%s: [color=#ffd080]%d%%[/color] to hit vs %s %d, %s" % [title, roundi(float(info["chance"]) * 100.0),
			info["defense_name"], info["defense"], damage]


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
	_dice_total.text = "%d + %d = %d   vs %s %d" % [natural, roll["bonus"], roll["total"], roll["defense_name"], roll["defense"]]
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
