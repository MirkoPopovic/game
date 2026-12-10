extends CanvasLayer
## Combat UI, built in code:
## - top center: turn order for the current round (the active one highlighted)
##   and whose turn it is;
## - bottom center, on the player's turn: movement left, whether the action
##   is still available, and an End turn button;
## - bottom left: the combat log with every dice roll;
## - next to the mouse: the hovered enemy's health and armor class, and the
##   hit chance and damage of the sword and the fireball;
## - bottom center outside combat: a short controls hint.

@export var player: Player
@export var combat: CombatManager

const PANEL_COLOR := Color(0.06, 0.07, 0.1, 0.78)
const ACTIVE_COLOR := Color(0.95, 0.78, 0.3)
const LOG_LINES: int = 9

var _order_box: HBoxContainer
var _turn_label: Label
var _round_label: Label
var _top: VBoxContainer
var _turn_panel: PanelContainer
var _move_bar: ProgressBar
var _move_label: Label
var _action_label: Label
var _end_button: Button
var _log: RichTextLabel
var _log_panel: PanelContainer
var _lines: Array[String] = []
var _tooltip: PanelContainer
var _tooltip_label: RichTextLabel
var _hint: Label


func _ready() -> void:
	_build()
	if combat != null:
		combat.logged.connect(_on_logged)
		combat.combat_started.connect(_refresh)
		combat.combat_ended.connect(_refresh)
		combat.turn_started.connect(func(_c: Node3D) -> void: _refresh())
		combat.order_changed.connect(_refresh)
	if player != null:
		player.turn_state_changed.connect(_refresh_turn_panel)
	_refresh()


func _process(_delta: float) -> void:
	_update_tooltip()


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
	_top.alignment = BoxContainer.ALIGNMENT_CENTER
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

	# Player turn panel (bottom center)
	_turn_panel = _panel()
	_turn_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_turn_panel.offset_bottom = -14.0
	_turn_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_turn_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_turn_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_turn_panel.add_child(row)
	var move_col := VBoxContainer.new()
	row.add_child(move_col)
	_move_label = _label("", 13, Color.WHITE)
	move_col.add_child(_move_label)
	_move_bar = ProgressBar.new()
	_move_bar.custom_minimum_size = Vector2(160, 10)
	_move_bar.show_percentage = false
	move_col.add_child(_move_bar)
	_action_label = _label("", 13, Color.WHITE)
	_action_label.custom_minimum_size = Vector2(150, 0)
	_action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_action_label)
	_end_button = Button.new()
	_end_button.text = "End turn (Space)"
	_end_button.focus_mode = Control.FOCUS_NONE
	_end_button.pressed.connect(func() -> void: player.end_turn())
	row.add_child(_end_button)

	# Combat log (bottom left)
	var log_panel := _panel()
	_log_panel = log_panel
	log_panel.visible = false
	log_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_panel.offset_left = 12.0
	log_panel.offset_bottom = -12.0
	log_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(log_panel)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.fit_content = true
	_log.scroll_active = false
	_log.custom_minimum_size = Vector2(330, 0)
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 12)
	_log.add_theme_font_size_override("bold_font_size", 12)
	log_panel.add_child(_log)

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

	# Controls hint (outside combat)
	_hint = _label("WASD move · Q/E turn camera · mouse wheel zoom · left click: sword · right click: fireball",
			13, Color(0.9, 0.9, 0.95, 0.85))
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_bottom = -14.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_hint)


func _refresh() -> void:
	var fighting: bool = combat != null and combat.in_combat
	_top.visible = fighting
	_hint.visible = not fighting
	for child: Node in _order_box.get_children():
		child.queue_free()
	if fighting:
		_round_label.text = "Round %d" % combat.round_number
		for combatant: Node3D in combat.order:
			if not is_instance_valid(combatant):
				continue
			var dead: bool = combatant != player and (combatant as Enemy).is_dead()
			var chip := _panel()
			var active: bool = combatant == combat.current
			var text: String = "You" if combatant == player else (combatant as Enemy).display_name
			var color: Color = ACTIVE_COLOR if active else (Color(0.5, 0.5, 0.55) if dead else Color.WHITE)
			var chip_label := _label(text, 14, color)
			chip.add_child(chip_label)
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
	_refresh_turn_panel()


func _refresh_turn_panel() -> void:
	var show: bool = player != null and player.in_combat and player.my_turn
	_turn_panel.visible = show
	if not show:
		return
	_move_bar.max_value = player.move_range
	_move_bar.value = player.move_left
	_move_label.text = "Movement: %.1f / %.0f m" % [player.move_left, player.move_range]
	_action_label.text = "Action: ready" if player.action_left else "Action: used"
	_action_label.add_theme_color_override("font_color",
			Color(0.6, 1.0, 0.6) if player.action_left else Color(0.65, 0.65, 0.7))


func _update_tooltip() -> void:
	var enemy: Enemy = player.hovered_enemy if player != null else null
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead():
		_tooltip.visible = false
		return
	var melee: Dictionary = player.describe_attack(enemy, Player.Attack.MELEE)
	var fire: Dictionary = player.describe_attack(enemy, Player.Attack.FIREBALL)
	var text: String = "[b]%s[/b]   HP %d / %d   AC %d\n" % [
		enemy.display_name, ceili(enemy.health), ceili(enemy.max_health), enemy.armor_class]
	text += _attack_line("Left click, sword", melee) + "\n"
	text += _attack_line("Right click, fireball", fire)
	_tooltip_label.text = text
	_tooltip.visible = true
	_tooltip.reset_size()
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var view: Vector2 = get_viewport().get_visible_rect().size
	var pos: Vector2 = mouse + Vector2(18, 18)
	pos.x = minf(pos.x, view.x - _tooltip.size.x - 4.0)
	pos.y = minf(pos.y, view.y - _tooltip.size.y - 4.0)
	_tooltip.position = pos


func _attack_line(title: String, info: Dictionary) -> String:
	if not info["in_range"]:
		return "[color=#9a9aa5]%s: out of range (%.1f / %.0f m)[/color]" % [title, info["distance"], info["range"]]
	return "%s: [color=#ffd080]%d%%[/color] to hit, %s" % [title, roundi(float(info["chance"]) * 100.0), info["damage"]]


func _on_logged(text: String) -> void:
	_lines.append(text)
	while _lines.size() > LOG_LINES:
		_lines.pop_front()
	_log.text = "\n".join(_lines)
	_log_panel.visible = true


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
