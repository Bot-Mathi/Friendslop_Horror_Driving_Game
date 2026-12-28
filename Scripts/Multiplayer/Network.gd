extends Node

# Connects the players to each other. This is an autoload, so it is still here when the menu changes to the forest.
# One player hosts the game, and the others join. Every player has an id number, and the host is always number 1.
#
# @rpc above a function means that it can be called on the other computers.
# load_forest.rpc() runs load_forest for everyone, and rpc_id(1) only runs it for the host

signal everyone_loaded

const PORT = 7777 # The "door" on the host's computer that the others connect through
const MAX_PLAYERS = 8

var map_seed : int = randi() # The host sends this to everyone, so they all make the same map
var _map_checks = {} # The map check from each player that is done making the map. Only the host uses this

func _ready():
	multiplayer.peer_disconnected.connect(player_left)
	multiplayer.server_disconnected.connect(leave_game) # The host closed the game

# These two return OK (which is 0) if it worked
func host_game() -> Error:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(PORT, MAX_PLAYERS - 1) # The host is a player too
	if error == OK:
		multiplayer.multiplayer_peer = peer
	return error

func join_game(address : String) -> Error:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(address, PORT)
	if error == OK:
		multiplayer.multiplayer_peer = peer
	return error

func leave_game():
	_map_checks.clear()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://Scenes/Menu/Menu.tscn")

# The ids of everyone in the game, also yourself. The order is the same for everyone, with the host first
func get_players() -> Array:
	var ids = Array(multiplayer.get_peers())
	ids.append(multiplayer.get_unique_id())
	ids.sort()
	return ids

func player_left(_id : int):
	check_loaded() # Maybe they were the last one we waited for

# ---- Starting the game ----

# Only the host calls this
func start_game():
	multiplayer.multiplayer_peer.refuse_new_connections = true # You can't join in the middle of a game
	load_forest.rpc(randi())

@rpc("call_local")
func load_forest(host_seed : int):
	map_seed = host_seed
	get_tree().change_scene_to_file("res://Scenes/Forest/Forest.tscn")

# Everyone tells the host when their map is done.
# The map check is a number that is only the same if the maps are the same
@rpc("any_peer", "call_local")
func finished_loading(map_check : int):
	_map_checks[multiplayer.get_remote_sender_id()] = map_check
	check_loaded()

func check_loaded():
	var is_same_map = true
	for id in get_players():
		if not id in _map_checks:
			return
		if _map_checks[id] != _map_checks[1]:
			is_same_map = false
	_map_checks.clear()

	if is_same_map:
		start_playing.rpc()
	else:
		back_to_menu.rpc()

@rpc("call_local")
func start_playing():
	everyone_loaded.emit()

# You are still connected, so the host can start again
@rpc("call_local")
func back_to_menu():
	multiplayer.multiplayer_peer.refuse_new_connections = false
	get_tree().change_scene_to_file("res://Scenes/Menu/Menu.tscn")
