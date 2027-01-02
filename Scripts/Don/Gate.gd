extends Node3D

# The gate at Don's Place. It is locked until someone uses the key (PlaceKey.gd) on it (PlayerMovement.gd).
# After that it opens by itself when a player is close, on foot or in a vehicle, and closes behind them.
# Everyone's computer does this by itself, because they all know where the players are.
# The MonsterWall is an invisible wall in the opening. Only the monsters can feel it, so they can't follow you in

@export var speed : float = 4.0 # How fast each half of the gate moves
@export var open_distance : float = 4.6 # How far to the side it moves

@export_group("Nodes")
@export var left : AnimatableBody3D
@export var right : AnimatableBody3D
@export var area : Area3D # Where the players have to be
@export var padlock : Node3D # The lock and the chain. They are gone when it is unlocked

var is_locked : bool = true
var _opened : float = 0.0 # How many meters it is open

@onready var CLOSED_X = left.position.x # The right half is just as far to the other side
@onready var LOCKED = $Locked # Picks a random one of two
@onready var UNLOCKS = $Unlocks
@onready var MOVES_LOOP = $MovesLoop
@onready var STOPS = $Stops

func _physics_process(delta: float) -> void:
	var goal = open_distance if not is_locked and is_player_close() else 0.0
	var old_opened = _opened
	_opened = move_toward(_opened, goal, speed * delta)
	left.position.x = CLOSED_X + _opened
	right.position.x = -CLOSED_X - _opened

	var is_moving = _opened != old_opened
	if MOVES_LOOP.playing and not is_moving: # It is all the way open or closed
		STOPS.play()
	if MOVES_LOOP.playing != is_moving:
		MOVES_LOOP.playing = is_moving

# It stays unlocked for the rest of the game
func unlock():
	is_locked = false
	padlock.hide()
	UNLOCKS.play()

# Someone tried to open it without the key
@rpc("call_local")
func rattle():
	LOCKED.play()

func is_player_close() -> bool:
	for body in area.get_overlapping_bodies():
		if body.is_in_group("Car") and body.driver > 0: # The police have the number -1
			return true
		if body.get_parent().name == "Players" and not body.is_dead:
			return true
	return false
