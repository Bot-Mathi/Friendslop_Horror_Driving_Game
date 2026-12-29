extends Node3D

# Makes a player for everyone in the game. This node has to be the last one in the forest,
# so the whole map is done when _ready runs.
# Each player node is named after the id of the person who controls it

const VehicleChoices = preload("res://Scripts/Multiplayer/VehicleChoices.gd")

@export var map : Node3D
@export var player : PackedScene

@onready var WAITING_SCREEN = $WaitingScreen

func _ready():
	Network.everyone_loaded.connect(add_players)
	multiplayer.peer_disconnected.connect(remove_player)
	Network.finished_loading.rpc_id(1, get_map_check())

# A number that is only the same if everyone has the same trees and cars.
# The height of the trees is not used, because it can be a tiny bit different on another computer
func get_map_check() -> int:
	var things = []
	for tree in get_tree().get_nodes_in_group("Tree"):
		things.append(Vector2(tree.position.x, tree.position.z))
	for car in get_tree().get_nodes_in_group("Car"):
		things.append(car.scene_file_path) # Which kind of car it is
	return hash(things)

func add_players():
	var ids = Network.get_players()
	for i in ids.size():
		var new_player = player.instantiate()
		new_player.name = str(ids[i])
		new_player.set_multiplayer_authority(ids[i]) # This person controls it, and sends its position to the others
		new_player.position = map.get_player_start(i)
		add_child(new_player)
		var choice = Network.get_choice(ids[i])
		if VehicleChoices.VEHICLES[choice[0]] == VehicleChoices.ROLLERBLADES:
			give_rollerblades(new_player, VehicleChoices.COLORS[choice[1]])
			new_player.SKATING.put_on()
	WAITING_SCREEN.hide()

# If you chose them in the lobby, you wear them from the start. You also get a pair each time you respawn
func give_rollerblades(new_player : CharacterBody3D, color : Color):
	var rollerblades = VehicleChoices.ROLLERBLADES.instantiate()
	new_player.SKATING.pairs += 1
	rollerblades.name = "Rollerblades%s_%s" % [new_player.name, new_player.SKATING.pairs] # The same name for everyone, so they can share it
	rollerblades.get_node("Rollerblades_Model").color = color
	map.add_child(rollerblades)
	new_player.take_part(rollerblades.get_path())

func get_random_color() -> Color:
	return VehicleChoices.COLORS.pick_random()

func remove_player(id : int):
	if has_node(str(id)):
		var old_player = get_node(str(id))
		old_player.let_go_of_door()
		old_player.drop_everything()
		if old_player.driving:
			old_player.leave_car() # So someone else can take the seat
		old_player.queue_free()
