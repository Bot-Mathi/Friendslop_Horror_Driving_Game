extends ColorRect

# Opens when you press Escape (PlayerMovement.gd). The game doesn't stop behind it, because your friends still play.
# The footage and the lobby are for everyone at once, so only the host can choose them

const GAME_COMPLETE = preload("res://Scenes/Menu/GameComplete.tscn")

@onready var FOOTAGE_BUTTON = $Center/Box/FootageButton
@onready var LOBBY_BUTTON = $Center/Box/LobbyButton
@onready var HOST_TEXT = $Center/Box/HostText

func open():
	show()
	var recorder = get_tree().get_first_node_in_group("Recorder") # The test map has none
	var has_footage = recorder != null and recorder.has_footage()
	var is_host = multiplayer.is_server()
	FOOTAGE_BUTTON.disabled = not is_host or not has_footage
	FOOTAGE_BUTTON.text = "No wildlife footage yet" if is_host and not has_footage else "Show wildlife footage"
	LOBBY_BUTTON.disabled = not is_host
	HOST_TEXT.visible = not is_host

func _on_footage_button_pressed():
	get_tree().get_first_node_in_group("Recorder").finish_all_moments()
	end_game.rpc()

# Runs for everyone. It is the same screen as when a car is sold
@rpc("call_local")
func end_game():
	hide()
	var screen = GAME_COMPLETE.instantiate()
	screen.ended_early = true
	get_tree().current_scene.add_child(screen)

func _on_lobby_button_pressed():
	Network.back_to_lobby.rpc(false)

func _on_exit_button_pressed():
	get_tree().quit()
