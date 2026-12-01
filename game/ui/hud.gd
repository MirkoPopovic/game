extends CanvasLayer
## Top-left player HUD: health bar, blue XP bar with the current level below
## it, and a short red screen flash whenever the player takes damage.

@export var player: Player

var _health_tween: Tween
var _xp_tween: Tween
var _flash_tween: Tween
var _shown_health: float
var _shown_level: int

@onready var _health_bar: ProgressBar = $Bars/HealthBar
@onready var _health_label: Label = $Bars/HealthBar/Label
@onready var _xp_bar: ProgressBar = $Bars/XpBar
@onready var _xp_label: Label = $Bars/XpBar/Label
@onready var _damage_flash: ColorRect = $DamageFlash


func _ready() -> void:
	_damage_flash.modulate.a = 0.0
	if player == null:
		return
	# The player comes before the HUD in the scene, so its _ready has already
	# set its starting values.
	player.health_changed.connect(_on_health_changed)
	player.xp_changed.connect(_on_xp_changed)
	_shown_health = player.health
	_shown_level = player.level
	_health_bar.max_value = player.max_health
	_health_bar.value = player.health
	_xp_bar.max_value = player.xp_to_next_level
	_xp_bar.value = player.xp
	_update_labels(player.health, player.max_health, player.xp, player.xp_to_next_level, player.level)


func _on_health_changed(current: float, maximum: float) -> void:
	if current < _shown_health:
		_flash_damage()
	_shown_health = current
	_health_bar.max_value = maximum
	if _health_tween:
		_health_tween.kill()
	_health_tween = create_tween()
	_health_tween.tween_property(_health_bar, "value", current, 0.15)
	_update_labels(current, maximum, player.xp, player.xp_to_next_level, player.level)


func _on_xp_changed(current: int, required: int, level: int) -> void:
	if _xp_tween:
		_xp_tween.kill()
	if level != _shown_level:
		# Level up: start the new level's bar from empty instead of sliding back.
		_shown_level = level
		_xp_bar.value = 0.0
	_xp_bar.max_value = required
	_xp_tween = create_tween()
	_xp_tween.tween_property(_xp_bar, "value", float(current), 0.2)
	_update_labels(player.health, player.max_health, current, required, level)


func _update_labels(health: float, max_health: float, xp: int, xp_required: int, level: int) -> void:
	_health_label.text = "%d / %d" % [ceili(health), ceili(max_health)]
	_xp_label.text = "Lv %d   %d / %d XP" % [level, xp, xp_required]


func _flash_damage() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_damage_flash.modulate.a = 1.0
	_flash_tween = create_tween()
	_flash_tween.tween_property(_damage_flash, "modulate:a", 0.0, 0.35)
