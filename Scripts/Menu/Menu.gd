extends Control

# The first thing you see. You host or join a game here, and then the lobby opens (Lobby.gd)

@onready var CONNECT_BUTTONS = $Center/Box/Connect
@onready var ADDRESS = $Center/Box/Connect/Address
@onready var INFO_TEXT = $Center/Box/InfoText

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	multiplayer.connection_failed.connect(show_connection_failed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

func _on_host_button_pressed():
	if Network.host_game() != OK:
		INFO_TEXT.text = "Could not host. Maybe you already host a game in another window"

func _on_join_button_pressed():
	if Network.join_game(ADDRESS.text) == OK:
		CONNECT_BUTTONS.hide()
		INFO_TEXT.text = "Connecting..."
	else:
		show_connection_failed()

func show_connection_failed():
	CONNECT_BUTTONS.show()
	INFO_TEXT.text = "Could not find a game there"
