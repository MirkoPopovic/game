class_name GameState
extends RefCounted
## Choices that survive a scene change (static variables keep their value
## for the whole run of the game).

## The class the player picked on the class select screen. The other three
## classes join as companions.
static var chosen_class: String = "warrior"
