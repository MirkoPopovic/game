extends CanvasLayer
## Shown when the player dies: pauses the game, shows the level reached and
## the kill count, and restarts the scene from the Restart button (also Enter
## or Space, since the button gets focus). Runs while the tree is paused.

@export var player: Player
## Seconds between the death and the menu, so the death animation can play.
@export var show_delay: float = 0.8

@onready var _stats_label: Label = $Center/Panel/Margin/VBox/Stats
@onready var _restart_button: Button = $Center/Panel/Margin/VBox/RestartButton


func _ready() -> void:
	visible = false
	_restart_button.pressed.connect(_on_restart_pressed)
	if player != null:
		player.died.connect(_on_player_died)


func _on_player_died() -> void:
	await get_tree().create_timer(show_delay).timeout
	_stats_label.text = "Level %d   •   %d kills" % [player.level, player.kills]
	visible = true
	# Free the mouse from the third-person camera so the button can be clicked.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_restart_button.grab_focus()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
