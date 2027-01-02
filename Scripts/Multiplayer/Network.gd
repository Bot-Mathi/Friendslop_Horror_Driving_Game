extends Node

# Connects the players to each other. This is an autoload, so it is still here when the menu changes to the lobby and the forest.
# One player hosts the game, and the others join. Every player has an id number, and the host is always number 1.
#
# @rpc above a function means that it can be called on the other computers.
# load_forest.rpc() runs load_forest for everyone, and rpc_id(1) only runs it for the host

signal everyone_loaded
signal choices_changed # Someone chose another vehicle or color, is ready, or got a person

const VehicleChoices = preload("res://Scripts/Multiplayer/VehicleChoices.gd")

const PORT = 7777 # The "door" on the host's computer that the others connect through
const MAX_PLAYERS = 8
const SEARCH_PORT = 7778 # Here the host hears the players on the same network who look for a game
const PEOPLE = ["Beanie", "Raincoat", "Worker"] # The people in Player.glb. Each one has a body and a head, like Beanie_Body and Beanie_Head
const SEARCH_TEXT = "Driving Horror" # What they send, so the host knows that it comes from this game

var map_seed : int = randi() # The host sends this to everyone, so they all make the same map
var maps_were_different : bool = false # The lobby tells you why you came back
var show_monsters : bool = true # The checkbox in the lobby. Shows the monsters on your own map, for debugging

# What each player chose in the lobby: The number of the vehicle, the number of the color, and if they are ready.
# The numbers are places in the lists in VehicleChoices.gd
var choices = {1: [0, 0, false]}

# Which of the PEOPLE each player is. The host picks it, and sends it to everyone
var people = {1: PEOPLE.pick_random()}
var _free_people = [] # The people that nobody is yet, in random order. Only the host uses this

var _map_checks = {} # The map check from each player that is done making the map. Only the host uses this

var _searches = PacketPeerUDP.new() # The messages from players who look for a game. Only the host uses this
var _game_number : int # Tells this game apart from the others on the network

func _ready():
	multiplayer.peer_connected.connect(player_joined)
	multiplayer.peer_disconnected.connect(player_left)
	multiplayer.connected_to_server.connect(open_lobby)
	multiplayer.server_disconnected.connect(leave_game) # The host closed the game

func _process(_delta: float) -> void:
	answer_searches()

# These two return OK (which is 0) if it worked
func host_game() -> Error:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(PORT, MAX_PLAYERS - 1) # The host is a player too
	if error == OK:
		multiplayer.multiplayer_peer = peer
		_searches.bind(SEARCH_PORT, "0.0.0.0") # Hears all networks this computer is on
		_game_number = randi()
		give_person(1)
		open_lobby()
	return error

func join_game(address : String) -> Error:
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(address, PORT)
	if error == OK:
		multiplayer.multiplayer_peer = peer
	return error

func open_lobby():
	MenuSounds.start_music()
	get_tree().change_scene_to_file("res://Scenes/Menu/Lobby.tscn")

func leave_game():
	MenuSounds.stop_music()
	_map_checks.clear()
	choices.clear()
	people.clear()
	_free_people.clear()
	maps_were_different = false
	_searches.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://Scenes/Menu/Menu.tscn")

# The ids of everyone in the game, also yourself. The order is the same for everyone, with the host first
func get_players() -> Array:
	var ids = Array(multiplayer.get_peers())
	ids.append(multiplayer.get_unique_id())
	ids.sort()
	return ids

func player_joined(id : int):
	send_choice(id)
	if multiplayer.is_server():
		give_person(id)

func player_left(id : int):
	check_loaded() # Maybe they were the last one we waited for
	if multiplayer.is_server() and id in people:
		_free_people.append(people[id]) # So the next one who joins can be this person
		people.erase(id)

# ---- Who the players look like ----

# Everyone is a different person, until all the people are taken. Then it starts over
func give_person(id : int):
	if _free_people.is_empty():
		_free_people = PEOPLE.duplicate()
		_free_people.shuffle()
	people[id] = _free_people.pop_back()
	set_people.rpc(people)

@rpc("call_local")
func set_people(all_people : Dictionary):
	people = all_people
	choices_changed.emit()

# The first person is only used in the short moment before the host has told us
func get_person(id : int) -> String:
	return people.get(id, PEOPLE[0])

# ---- Games on the same network ----

# The menu sends SEARCH_TEXT to everyone on the network (Menu.gd), and every host answers with what the menu shows.
# A game that is full or has started doesn't answer, because you can't join it
func answer_searches():
	while _searches.get_available_packet_count() > 0:
		var text = _searches.get_packet().get_string_from_utf8()
		var player_count = get_players().size()
		if text != SEARCH_TEXT or player_count == MAX_PLAYERS or multiplayer.multiplayer_peer.refuse_new_connections:
			continue
		_searches.set_dest_address(_searches.get_packet_ip(), _searches.get_packet_port())
		_searches.put_var([_game_number, OS.get_environment("USERNAME"), player_count])

# ---- The lobby ----

# Before we hear from a player, they have the first vehicle. The color comes from their id, so it is the same for everyone
func get_choice(id : int) -> Array:
	return choices.get(id, [0, id % VehicleChoices.COLORS.size(), false])

func choose(vehicle : int, color : int, is_ready : bool):
	set_choice.rpc(vehicle, color, is_ready)

@rpc("any_peer", "call_local")
func set_choice(vehicle : int, color : int, is_ready : bool):
	choices[multiplayer.get_remote_sender_id()] = [vehicle, color, is_ready]
	choices_changed.emit()

# Someone new has joined, so tell them what you chose
func send_choice(id : int):
	var choice = get_choice(multiplayer.get_unique_id())
	set_choice.rpc_id(id, choice[0], choice[1], choice[2])

# The host doesn't need to be ready, because the host starts the game
func is_everyone_ready() -> bool:
	return get_players().all(func(id): return id == 1 or get_choice(id)[2])

# ---- Starting the game ----

# Only the host calls this
func start_game():
	multiplayer.multiplayer_peer.refuse_new_connections = true # You can't join in the middle of a game
	var all_choices = {}
	for id in get_players():
		all_choices[id] = get_choice(id)
	load_forest.rpc(randi(), all_choices)

@rpc("call_local")
func load_forest(host_seed : int, all_choices : Dictionary):
	map_seed = host_seed
	choices = all_choices # So everyone gets the same vehicles, even if someone changed theirs in the last moment
	MenuSounds.TWO_HONKS.play()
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
		back_to_lobby.rpc(true)

@rpc("call_local")
func start_playing():
	everyone_loaded.emit()

# You are still connected, so the host can start again
@rpc("call_local")
func back_to_lobby(different_maps : bool):
	multiplayer.multiplayer_peer.refuse_new_connections = false
	maps_were_different = different_maps
	for id in choices:
		choices[id][2] = false # Nobody is ready anymore
	open_lobby()
