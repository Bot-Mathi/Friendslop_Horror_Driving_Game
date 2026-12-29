extends CanvasLayer

# What everyone sees when the first car is sold (SellPlace.gd). The game stands still behind it.
# The host takes everyone back to the lobby, so you can play again together

@onready var LOBBY_BUTTON = $Background/Center/Box/LobbyButton

func _ready():
	get_tree().paused = true # This screen still works, because its process mode is Always
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not multiplayer.is_server():
		LOBBY_BUTTON.disabled = true
		LOBBY_BUTTON.text = "Waiting for the host"

# Also when the host leaves the game
func _exit_tree():
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		get_tree().quit()

func _on_lobby_button_pressed():
	Network.back_to_lobby.rpc(false)
