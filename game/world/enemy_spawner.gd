class_name EnemySpawner
extends Node3D
## Spawns waves of enemies as children of this node. Every `wave_interval`
## seconds it spawns a wave, and waves grow over time. Each enemy appears at a
## random spot around the player that the camera cannot currently see, so
## enemies never pop in on screen. Spawning stops when the player dies.

const ENEMY_SCENE: PackedScene = preload("res://entities/enemy/enemy.tscn")
## Random spots tried per enemy before giving up on it for this wave.
const SPAWN_ATTEMPTS: int = 30
## Height of the box checked against the camera view (enemy + health bar), in m.
const ENEMY_HEIGHT: float = 3.0

## Seconds before the first wave.
@export var first_wave_delay: float = 1.0
## Seconds between waves.
@export var wave_interval: float = 4.0
## Enemies in the first wave.
@export var start_wave_size: int = 3
## Waves get one more enemy every this many seconds.
@export var extra_enemy_every: float = 20.0
## Waves never get bigger than this.
@export var max_wave_size: int = 12
## No new enemies while this many are alive.
@export var max_alive: int = 60
## Enemies spawn within this distance of the center on X and Z (inside the walls), in m.
@export var arena_half_size: float = 48.0
## Distance range from the player where enemies may spawn, in m.
@export var min_spawn_distance: float = 20.0
@export var max_spawn_distance: float = 45.0
## Extra margin around the enemy that must also be off screen, in m.
## Covers the camera lagging slightly behind the player.
@export var view_padding: float = 2.0

var _player: Player
var _elapsed: float = 0.0
var _next_wave_in: float


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_next_wave_in = first_wave_delay


func _physics_process(delta: float) -> void:
	if _player == null or _player.is_dead():
		return
	_elapsed += delta
	_next_wave_in -= delta
	if _next_wave_in > 0.0:
		return
	_next_wave_in = wave_interval
	_spawn_wave()


func _spawn_wave() -> void:
	var wave_size: int = mini(start_wave_size + floori(_elapsed / extra_enemy_every), max_wave_size)
	var room: int = max_alive - get_tree().get_node_count_in_group(&"enemy")
	for _i: int in mini(wave_size, room):
		var spot: Vector3 = _find_spawn_point()
		if not spot.is_finite():
			continue
		var enemy := ENEMY_SCENE.instantiate() as Enemy
		add_child(enemy)
		enemy.global_position = spot
		enemy.reset_physics_interpolation()


## Returns a random off-screen point inside the arena around the player,
## or Vector3.INF if none was found.
func _find_spawn_point() -> Vector3:
	var center: Vector3 = _player.global_position
	for _attempt: int in SPAWN_ATTEMPTS:
		var angle: float = randf() * TAU
		var distance: float = randf_range(min_spawn_distance, max_spawn_distance)
		var point := Vector3(center.x + cos(angle) * distance, 0.0, center.z + sin(angle) * distance)
		if absf(point.x) > arena_half_size or absf(point.z) > arena_half_size:
			continue
		if _is_on_screen(point):
			continue
		return point
	return Vector3.INF


## True if any corner of the padded box around an enemy at `point` is in view.
func _is_on_screen(point: Vector3) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return false
	for dx: float in [-view_padding, view_padding]:
		for dz: float in [-view_padding, view_padding]:
			for dy: float in [0.0, ENEMY_HEIGHT]:
				if camera.is_position_in_frustum(point + Vector3(dx, dy, dz)):
					return true
	return false
