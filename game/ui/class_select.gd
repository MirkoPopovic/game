extends Control
## First screen: the player picks one of the four classes. The picked class
## is the player's own character; the other three join as companions. Each
## card shows the portrait, a short description, the six stats, health,
## mana, armor class, DR, MR, starting armor and abilities (AP, to-hit and damage).
## Clicking a card highlights it; "Start" (or double-clicking a card, or
## Enter) loads the level.

const MAIN_SCENE: String = "res://world/main.tscn"
const SELECT_COLOR := Color(0.95, 0.78, 0.3)

var _chosen: String = ""
var _cards: Dictionary = {}
var _start: Button
var _party_label: Label


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color(0.07, 0.08, 0.11)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	var title := Label.new()
	title.text = "Choose your class"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	root.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "The other three classes join your party as companions."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.77, 0.85))
	root.add_child(subtitle)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	root.add_child(row)
	for class_id: String in HeroClasses.ORDER:
		row.add_child(_make_card(class_id))

	_party_label = Label.new()
	_party_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_party_label.add_theme_color_override("font_color", Color(0.75, 0.77, 0.85))
	root.add_child(_party_label)

	_start = Button.new()
	_start.text = "Start"
	_start.custom_minimum_size = Vector2(220, 48)
	_start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_start.add_theme_font_size_override("font_size", 20)
	_start.pressed.connect(_on_start)
	root.add_child(_start)

	_choose(GameState.chosen_class)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_accept"):
		_on_start()


func _make_card(class_id: String) -> Control:
	var data: Dictionary = HeroClasses.get_data(class_id)
	var stats := CharacterStats.from_dict(data["stats"], data["armor"])
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.13, 0.18)
	style.set_corner_radius_all(10)
	style.set_border_width_all(3)
	style.border_color = Color(0, 0, 0, 0)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(250, 0)
	panel.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_choose(class_id)
			if click.double_click:
				_on_start())

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var portrait := TextureRect.new()
	portrait.texture = load(data["portrait"]) as Texture2D
	portrait.custom_minimum_size = Vector2(150, 150)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(portrait)
	var name_label := Label.new()
	name_label.text = data["name"]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 22)
	col.add_child(name_label)
	var blurb := Label.new()
	blurb.text = data["blurb"]
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(222, 60)
	blurb.add_theme_font_size_override("font_size", 12)
	blurb.add_theme_color_override("font_color", Color(0.8, 0.82, 0.88))
	col.add_child(blurb)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(grid)
	for stat_name: String in CharacterStats.STAT_NAMES:
		var head := Label.new()
		head.text = stat_name
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_theme_font_size_override("font_size", 11)
		head.add_theme_color_override("font_color", Color(0.65, 0.67, 0.75))
		grid.add_child(head)
	for stat_name: String in CharacterStats.STAT_NAMES:
		var value := Label.new()
		value.text = str(stats.get_stat(stat_name))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_size_override("font_size", 16)
		if stats.get_stat(stat_name) >= 9:
			value.add_theme_color_override("font_color", SELECT_COLOR)
		grid.add_child(value)

	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.custom_minimum_size = Vector2(222, 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_font_size_override("normal_font_size", 12)
	info.add_theme_font_size_override("bold_font_size", 12)
	var text: String = "HP [b]%d[/b] · Mana [b]%d[/b] · AC [b]%d[/b] · DR [b]%d[/b] · MR [b]%d[/b]\n" % [
		stats.max_health(), stats.max_mana(), stats.armor_class(), stats.damage_reduction(), stats.magic_resist()]
	text += "%s (%s): %.1f m per AP\n" % [data["armor_name"], String(Gear.armor(data["armor"])["name"]).to_lower(),
		stats.meters_per_ap()]
	for ability: Dictionary in data["abilities"]:
		var damage: String = stats.damage_notation(ability["dice"], ability["base"], ability["stat"], ability["factor"])
		text += "[color=#ffd080]%s[/color]: %d AP, d20+%d vs %s, %s damage, %.0f m%s\n" % [
			ability["name"], Gear.ap_cost(ability), stats.attack_bonus(ability["stat"]) + Gear.hit_modifier(ability),
			"MR" if Gear.is_spell(ability) else "AC", damage, float(ability["range"]),
			", %d mana" % ability["mana"] if int(ability["mana"]) > 0 else ""]
	text += "Critical on %d+" % stats.crit_threshold()
	info.text = text
	col.add_child(info)

	_cards[class_id] = style
	return panel


func _choose(class_id: String) -> void:
	_chosen = class_id
	for other: String in _cards:
		(_cards[other] as StyleBoxFlat).border_color = SELECT_COLOR if other == class_id else Color(0, 0, 0, 0)
	var companions: Array[String] = []
	for other: String in HeroClasses.ORDER:
		if other != class_id:
			companions.append(HeroClasses.get_data(other)["name"])
	_party_label.text = "You play the %s. Companions: %s." % [
		HeroClasses.get_data(class_id)["name"], ", ".join(companions)]


func _on_start() -> void:
	if _chosen == "":
		return
	GameState.chosen_class = _chosen
	get_tree().change_scene_to_file(MAIN_SCENE)
