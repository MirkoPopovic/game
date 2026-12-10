extends NavigationRegion3D
## Bakes the walkable area when the level starts, from the static colliders
## of every node in the "navigation_geometry" group (the arena and the
## obstacles). Characters walk along paths on this mesh, around obstacles.
## Re-bake (call bake_navigation_mesh) if the level geometry changes.


func _ready() -> void:
	bake_navigation_mesh(false)
