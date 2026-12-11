extends CanvasLayer
## Shown when the whole party has fallen: pauses the game, shows each
## member's level and the party's kills, and restarts the level with the same
## class from the Restart button (also Enter or Space, since the button gets
## focus). Runs while the tree is paused.

@export var party: Party
## Seconds between the death and the menu, so the death animation can play.
@export var show_delay: float = 0.8

@onready var _stats_label: Label = $Center/Panel/Margin/VBox/Stats
@onready var _restart_button: Button = $Center/Panel/Margin/VBox/RestartButton


func _ready() -> void:
	visible = false
	_restart_button.pressed.connect(_on_restart_pressed)
	if party != null:
		party.wiped.connect(_on_party_wiped)


func _on_party_wiped() -> void:
	await get_tree().create_timer(show_delay).timeout
	var kills: int = 0
	var levels: Array[String] = []
	for member: PartyMember in party.members:
		kills += member.kills
		levels.append("%s %d" % [member.display_name, member.level])
	_stats_label.text = "The whole party has fallen\n%s   •   %d kills" % ["  ".join(levels), kills]
	visible = true
	get_tree().paused = true
	_restart_button.grab_focus()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
