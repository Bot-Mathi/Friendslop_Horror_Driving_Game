extends Control

# The first thing you see. You host or join a game here, and wait until the host starts it

@onready var CONNECT_BUTTONS = $Center/Box/Connect
@onready var ADDRESS = $Center/Box/Connect/Address
@onready var START_BUTTON = $Center/Box/StartButton
@onready var INFO_TEXT = $Center/Box/InfoText

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	multiplayer.peer_connected.connect(show_players)
	multiplayer.peer_disconnected.connect(show_players)
	multiplayer.connection_failed.connect(show_connection_failed)
	if Network.get_players().size() > 1: # You came back from the forest together
		show_players()
		INFO_TEXT.text += "\nYour maps were not the same. Everyone needs the same version of the game"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

func _on_host_button_pressed():
	if Network.host_game() == OK:
		show_players()
	else:
		INFO_TEXT.text = "Could not host. Maybe you already host a game in another window"

func _on_join_button_pressed():
	if Network.join_game(ADDRESS.text) == OK:
		CONNECT_BUTTONS.hide()
		INFO_TEXT.text = "Connecting..."
	else:
		show_connection_failed()

func _on_start_button_pressed():
	Network.start_game()

# Runs every time someone joins or leaves. The id is not used here, but the signals send it
func show_players(_id : int = 0):
	CONNECT_BUTTONS.hide()
	START_BUTTON.visible = multiplayer.is_server()
	INFO_TEXT.text = "Players: " + str(Network.get_players().size())
	if not multiplayer.is_server():
		INFO_TEXT.text += "\nWaiting for the host to start"

func show_connection_failed():
	CONNECT_BUTTONS.show()
	INFO_TEXT.text = "Could not find a game there"
