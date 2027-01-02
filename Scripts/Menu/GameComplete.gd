extends CanvasLayer

# What everyone sees when the first car is sold (SellPlace.gd), or when the host ends the game early (EscapeMenu.gd).
# The game stands still behind it.
# After a few seconds, everyone watches the funny moments (Replay.gd), and then this screen comes back.
# The host takes everyone back to the lobby, so you can play again together

const TITLE_TIME = 4.0 # Seconds before the clips start

var ended_early : bool = false

@onready var BACKGROUND = $Background
@onready var REPLAY = $Replay
@onready var TITLE = $Background/Center/Box/Title
@onready var TEXT = $Background/Center/Box/Text
@onready var LOBBY_BUTTON = $Background/Center/Box/LobbyButton

func _ready():
	get_tree().paused = true # This screen still works, because its process mode is Always
	MenuSounds.stop_music() # If the game ends before the music does
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if ended_early:
		TITLE.text = "Game over"
		TEXT.text = "The host ended the game"
	if not multiplayer.is_server():
		LOBBY_BUTTON.disabled = true
		LOBBY_BUTTON.text = "Waiting for the host"

	await get_tree().create_timer(TITLE_TIME).timeout
	var recorder = get_tree().get_first_node_in_group("Recorder") # The test map has none
	if recorder != null:
		BACKGROUND.hide()
		REPLAY.play(recorder)

func _on_replay_finished():
	BACKGROUND.show()

# Also when the host leaves the game
func _exit_tree():
	get_tree().paused = false

func _on_lobby_button_pressed():
	Network.back_to_lobby.rpc(false)

func _on_exit_button_pressed():
	get_tree().quit()
