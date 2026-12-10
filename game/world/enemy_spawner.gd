class_name EnemySpawner
extends Node3D
## Spawns waves of enemies as children of this node. A new wave only comes
## once enough enemies have died since the last one (a share of that wave's
## size), and never pushes the number of living enemies above `max_alive`, to
## keep the frame rate up. Waves grow over time. Each enemy appears at a random
## spot around the player that the camera cannot currently see, so enemies
## never pop in on screen. Spawning stops when the player dies.
## After `ranged_start_time`, each enemy has a `ranged_chance` of being a
## ranged cultist instead of a melee brute.

const ENEMY_SCENE: PackedScene = preload("res://entities/enemy/enemy.tscn")
const RANGED_ENEMY_SCENE: PackedScene = preload("res://entities/enemy_ranged/ranged_enemy.tscn")
## Random spots tried per enemy before giving up on it for this wave.
const SPAWN_ATTEMPTS: int = 30
## Height of the box checked against the camera view (enemy + health bar), in m.
const ENEMY_HEIGHT: float = 3.0
## Seconds before trying again when a wave could not spawn anyone.
const RETRY_DELAY: float = 1.0

## Seconds before the first wave.
@export var first_wave_delay: float = 1.0
## Share of the last wave that has to die before the next one comes
## (0.7 = 70%, rounded up). Any enemy's death counts, not only that wave's.
@export_range(0.0, 1.0) var kill_share_for_next_wave: float = 0.7
## Seconds between the needed kills and the next wave.
@export var wave_delay: float = 1.5
## Enemies in the first wave.
@export var start_wave_size: int = 3
## Waves get one more enemy every this many seconds.
@export var extra_enemy_every: float = 20.0
## Waves never get bigger than this.
@export var max_wave_size: int = 12
## Hard limit on living enemies; a wave is cut short to stay under it.
@export var max_alive: int = 40
## Seconds into the run before ranged enemies start to appear.
@export var ranged_start_time: float = 15.0
## Share of spawned enemies that are ranged, once they appear (0.25 = 25%).
@export_range(0.0, 1.0) var ranged_chance: float = 0.25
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
## Enemy deaths still needed before the countdown to the next wave starts.
var _kills_needed: int = 0


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_next_wave_in = first_wave_delay


func _physics_process(delta: float) -> void:
	if _player == null or _player.is_dead():
		return
	_elapsed += delta
	if _kills_needed > 0:
		return
	_next_wave_in -= delta
	if _next_wave_in > 0.0:
		return

	var spawned: int = _spawn_wave()
	if spawned == 0:
		# At the limit, or no free off-screen spot: try again shortly.
		_next_wave_in = RETRY_DELAY
		return
	_kills_needed = ceili(spawned * kill_share_for_next_wave)
	_next_wave_in = wave_delay


## Spawns one wave and returns how many enemies were actually created.
func _spawn_wave() -> int:
	var wave_size: int = mini(start_wave_size + floori(_elapsed / extra_enemy_every), max_wave_size)
	var room: int = max_alive - get_tree().get_node_count_in_group(&"enemy")
	var spawned: int = 0
	for _i: int in mini(wave_size, room):
		var spot: Vector3 = _find_spawn_point()
		if not spot.is_finite():
			continue
		var scene: PackedScene = ENEMY_SCENE
		if _elapsed >= ranged_start_time and randf() < ranged_chance:
			scene = RANGED_ENEMY_SCENE
		var enemy := scene.instantiate() as Enemy
		enemy.died.connect(_on_enemy_died)
		# Place it before it enters the tree: added at the arena center first,
		# it could overlap the player for a tick and carry them along.
		enemy.transform = Transform3D(Basis.IDENTITY, to_local(spot))
		add_child(enemy)
		enemy.reset_physics_interpolation()
		spawned += 1
	return spawned


func _on_enemy_died() -> void:
	_kills_needed = maxi(_kills_needed - 1, 0)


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
