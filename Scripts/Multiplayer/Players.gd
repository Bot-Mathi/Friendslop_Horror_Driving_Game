extends Node3D

# Makes a player for everyone in the game. This node has to be the last one in the forest,
# so the whole map is done when _ready runs.
# Each player node is named after the id of the person who controls it

@export var map : Node3D
@export var player : PackedScene

@onready var WAITING_SCREEN = $WaitingScreen

func _ready():
	Network.everyone_loaded.connect(add_players)
	multiplayer.peer_disconnected.connect(remove_player)
	Network.finished_loading.rpc_id(1)

func add_players():
	var ids = Network.get_players()
	for i in ids.size():
		var new_player = player.instantiate()
		new_player.name = str(ids[i])
		new_player.set_multiplayer_authority(ids[i]) # This person controls it, and sends its position to the others
		new_player.position = map.get_player_start(i)
		add_child(new_player)
	WAITING_SCREEN.hide()

func remove_player(id : int):
	if has_node(str(id)):
		var old_player = get_node(str(id))
		old_player.let_go_of_door()
		old_player.drop_part()
		if old_player.driving:
			old_player.leave_car() # So someone else can take the seat
		old_player.queue_free()
