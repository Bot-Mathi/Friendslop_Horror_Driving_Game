extends Area3D

# The yellow lines in Don's garage. When a car stands here, you can sell it at the cash register (PlayerMovement.gd).
# The game is complete for everyone when the first car is sold

const GAME_COMPLETE = preload("res://Scenes/Menu/GameComplete.tscn")

@export var can_sell_start_cars : bool = false # The cars you chose in the lobby. When it is off, you have to find one in the forest

var is_sold : bool = false

@onready var CANT_SELL = $CantSell
@onready var SELL_CAR = $SellCar # It also plays while the game stands still, because its process mode is Always

# The car you can sell. It is null if there is none here
func get_car() -> RigidBody3D:
	for body in get_overlapping_bodies():
		if body.is_in_group("Car") and (can_sell_start_cars or not body.name.begins_with("PlayerVehicle")):
			return body
	return null

func get_text() -> String:
	return "PRESS (E) TO SELL THE CAR" if get_car() != null else "PARK A CAR FROM THE FOREST ON THE YELLOW LINES"

# Only the host answers this, so it is only sold once
@rpc("any_peer", "call_local")
func ask_to_sell():
	if is_sold:
		return
	if get_car() != null:
		sell.rpc()
	else:
		cant_sell.rpc()

@rpc("call_local")
func cant_sell():
	CANT_SELL.play()

@rpc("call_local")
func sell():
	is_sold = true
	SELL_CAR.play()
	add_child(GAME_COMPLETE.instantiate())
