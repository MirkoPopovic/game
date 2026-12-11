extends CanvasLayer
## Party panel (left side): one card per member with its portrait, class,
## level, health and mana (bars with numbers) and XP to the next level.
##
## Outside combat the cards choose who is controlled: click a card (or F1-F4)
## to control that member alone; Shift- or Ctrl-click adds or removes it;
## "All" (or Ctrl+A) selects the whole party. Selected cards have a green
## frame. In combat the member whose turn it is has a gold frame, and the
## cards only show status. The player's own character is marked with a star.

@export var party: Party
@export var combat: CombatManager

const CARD_COLOR := Color(0.06, 0.07, 0.1, 0.82)
const SELECT_COLOR := Color(0.4, 1.0, 0.5)
const ACTIVE_COLOR := Color(0.95, 0.78, 0.3)
const HP_COLOR := Color(0.85, 0.22, 0.22)
const MANA_COLOR := Color(0.3, 0.5, 1.0)
const XP_COLOR := Color(0.95, 0.8, 0.35)

var _cards: Array[Dictionary] = []
var _all_button: Button


func _ready() -> void:
	var column := VBoxContainer.new()
	column.position = Vector2(12, 12)
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	for i: int in party.members.size():
		column.add_child(_make_card(party.members[i], i))
	_all_button = Button.new()
	_all_button.text = "All  (Ctrl+A)"
	_all_button.focus_mode = Control.FOCUS_NONE
	_all_button.custom_minimum_size = Vector2(230, 30)
	_all_button.pressed.connect(party.select_all)
	column.add_child(_all_button)
	party.selection_changed.connect(_refresh)
	if combat != null:
		combat.turn_started.connect(func(_c: Node3D) -> void: _refresh())
		combat.combat_started.connect(_refresh)
		combat.combat_ended.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	for card: Dictionary in _cards:
		_update_numbers(card)


func _make_card(member: PartyMember, index: int) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_COLOR
	style.set_corner_radius_all(6)
	style.set_border_width_all(2)
	style.border_color = Color(0, 0, 0, 0)
	style.content_margin_left = 6.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(230, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			party.click_member(member, click.shift_pressed or click.ctrl_pressed or click.meta_pressed)
			get_viewport().set_input_as_handled())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var portrait := TextureRect.new()
	portrait.texture = load(member.class_data["portrait"]) as Texture2D
	portrait.custom_minimum_size = Vector2(56, 56)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var title := Label.new()
	title.text = "%s%s   F%d" % ["★ " if member.is_main_character else "", member.display_name, index + 1]
	title.add_theme_font_size_override("font_size", 14)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)
	var hp: Dictionary = _bar(col, HP_COLOR)
	var mp: Dictionary = _bar(col, MANA_COLOR)
	var level := Label.new()
	level.add_theme_font_size_override("font_size", 11)
	level.add_theme_color_override("font_color", XP_COLOR)
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(level)

	var card: Dictionary = {"member": member, "panel": panel, "style": style, "hp": hp, "mp": mp,
		"level": level, "portrait": portrait, "title": title}
	_cards.append(card)
	return panel


## A thin bar with its numbers written on it. Returns {"bar", "label"}.
func _bar(parent: Control, color: Color) -> Dictionary:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(150, 14)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.15, 0.15, 0.18)
	back.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	parent.add_child(bar)
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(label)
	return {"bar": bar, "label": label}


func _update_numbers(card: Dictionary) -> void:
	var member: PartyMember = card["member"]
	var hp: Dictionary = card["hp"]
	(hp["bar"] as ProgressBar).max_value = member.max_health
	(hp["bar"] as ProgressBar).value = member.health
	(hp["label"] as Label).text = "HP %d / %d" % [ceili(member.health), ceili(member.max_health)]
	var mp: Dictionary = card["mp"]
	(mp["bar"] as ProgressBar).max_value = member.max_mana
	(mp["bar"] as ProgressBar).value = member.mana
	(mp["label"] as Label).text = "Mana %d / %d" % [floori(member.mana), ceili(member.max_mana)]
	(card["level"] as Label).text = "Level %d   ·   XP %d / %d   ·   AC %d" % [
		member.level, member.xp, member.xp_to_next_level, member.armor_class()]


## Frames: green for selected outside combat, gold for the member whose turn
## it is. Fallen members are grayed out.
func _refresh() -> void:
	var fighting: bool = combat != null and combat.in_combat
	for card: Dictionary in _cards:
		var member: PartyMember = card["member"]
		var style: StyleBoxFlat = card["style"]
		if fighting:
			style.border_color = ACTIVE_COLOR if combat.current == member else Color(0, 0, 0, 0)
		else:
			style.border_color = SELECT_COLOR if member.selected else Color(0, 0, 0, 0)
		var faded: float = 0.4 if member.is_dead() else 1.0
		(card["panel"] as Control).modulate = Color(1, 1, 1, faded)
	_all_button.disabled = fighting
