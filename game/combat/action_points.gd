class_name ActionPoints
extends RefCounted
## Action points (AP) of one combatant, used by party members and enemies.
##
## - Combat starts with `PER_TURN` (4) AP; every later turn adds 4, up to
##   `MAX` (6). Unused AP carries over.
## - Walking costs AP: 1 AP buys `meters_per_ap` meters. Meters are bought in
##   whole AP when a walk needs more than the turn's movement budget holds;
##   meters left in the budget can still be walked this turn and are lost
##   when the turn ends.
## - Attacks and spells cost their AP (see Gear.ap_cost).

const PER_TURN: int = 4
const MAX: int = 6
## Small slack so float rounding never charges an extra AP.
const EPSILON: float = 0.01

var ap: int = 0
## Meters already paid for this turn and not walked yet.
var move_budget: float = 0.0
var meters_per_ap: float = 3.0
var _first_turn: bool = true


func _init(meters: float = 3.0) -> void:
	meters_per_ap = meters


## Called when the combatant enters a fight: 4 AP for the first turn.
func start_combat() -> void:
	ap = PER_TURN
	move_budget = 0.0
	_first_turn = true


func begin_turn() -> void:
	if _first_turn:
		_first_turn = false
	else:
		ap = mini(ap + PER_TURN, MAX)
	move_budget = 0.0


## Leftover meters are lost; AP stays for the next turn.
func end_turn() -> void:
	move_budget = 0.0


## Meters that can still be walked this turn (the budget plus every AP).
func meters_available() -> float:
	return move_budget + ap * meters_per_ap


## AP a walk of `meters` would cost now (may be more than `ap`).
func ap_for_meters(meters: float) -> int:
	var extra: float = meters - move_budget
	if extra <= EPSILON:
		return 0
	return ceili(extra / meters_per_ap - EPSILON)


## Pays for `meters` of walking: buys whole AP into the budget when needed
## (as many as there are), then takes the meters from the budget.
func spend_meters(meters: float) -> void:
	if meters <= 0.0:
		return
	if meters > move_budget:
		var needed: int = mini(ap_for_meters(meters), ap)
		ap -= needed
		move_budget += needed * meters_per_ap
	move_budget = maxf(move_budget - meters, 0.0)


func can_afford(cost: int) -> bool:
	return ap >= cost


func spend(cost: int) -> void:
	ap = maxi(ap - cost, 0)


func can_move() -> bool:
	return meters_available() > 0.05
