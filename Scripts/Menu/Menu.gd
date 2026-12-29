extends Control

# The first thing you see. You host or join a game here, and then the lobby opens (Lobby.gd).
# It shows all the games on the same network. For a friend somewhere else, you write the IP address

const GAME_BUTTON = preload("res://Scenes/Menu/GameButton.tscn")

var _search = PacketPeerUDP.new() # Asks for games, and gets the answers from the hosts (Network.gd)

@onready var CONNECT_BUTTONS = $Center/Box/Connect
@onready var GAMES = $Center/Box/Connect/Games
@onready var SEARCH_TEXT = $Center/Box/Connect/SearchText
@onready var ADDRESS = $Center/Box/Connect/Internet/Address
@onready var INFO_TEXT = $Center/Box/InfoText

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	multiplayer.connection_failed.connect(show_connection_failed)
	_search.set_broadcast_enabled(true)
	search_for_games()

func _process(_delta: float) -> void:
	while _search.get_available_packet_count() > 0:
		var game = _search.get_var()
		show_game(game[0], _search.get_packet_ip(), game[1], game[2])
	SEARCH_TEXT.visible = GAMES.get_child_count() == 0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

# ---- Games on the same network ----

# The timer calls this every second. A computer can be on more than one network, so it asks on all of them.
# The last address on a network goes to everyone there. For 192.168.68.61 it is 192.168.68.255 on a small network,
# but 192.168.71.255 on a bigger one. Godot can't tell how big the network is, so it tries the normal sizes
func search_for_games():
	for address in IP.get_local_addresses():
		if "." in address: # The other kind of address has : in it
			var numbers = address.split(".")
			for size in [1, 2, 4, 8, 16, 256]:
				var last = int(numbers[2]) / size * size + size - 1
				ask_for_games("%s.%s.%d.255" % [numbers[0], numbers[1], last])

func ask_for_games(address : String):
	_search.set_dest_address(address, Network.SEARCH_PORT)
	_search.put_packet(Network.SEARCH_TEXT.to_utf8_buffer())

# The same game can answer more than once, so its button is named after its number
func show_game(number : int, address : String, host_name : String, player_count : int):
	var button = GAMES.get_node_or_null(str(number))
	if button == null:
		button = GAME_BUTTON.instantiate()
		button.name = str(number)
		button.pressed.connect(join.bind(address))
		GAMES.add_child(button)
	button.show_game(host_name, player_count)

# ---- The buttons ----

func _on_host_button_pressed():
	if Network.host_game() != OK:
		INFO_TEXT.text = "Could not host. Maybe you already host a game in another window"

func _on_join_button_pressed():
	join(ADDRESS.text)

func join(address : String):
	if Network.join_game(address) == OK:
		CONNECT_BUTTONS.hide()
		INFO_TEXT.text = "Connecting..."
	else:
		show_connection_failed()

func show_connection_failed():
	CONNECT_BUTTONS.show()
	INFO_TEXT.text = "Could not find a game there"
