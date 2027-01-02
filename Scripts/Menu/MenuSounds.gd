extends Node

# The sounds of all the buttons in the game, the music from the lobby, and the horn when the host starts the game.
# This is an autoload like Network.gd, so a sound keeps playing when the menu changes to the lobby or the forest

@onready var BUTTON_POINT = $ButtonPoint
@onready var BUTTON_CLICK = $ButtonClick
@onready var TWO_HONKS = $TwoHonks
@onready var LOBBY_MUSIC = $LobbyMusic

func _enter_tree():
	get_tree().node_added.connect(add_button_sounds)

func _ready():
	Network.everyone_loaded.connect(end_music)

# Runs for every new node in the game, so a new button always gets the sounds by itself
func add_button_sounds(node : Node):
	if node is BaseButton: # Also the checkboxes
		node.mouse_entered.connect(point_at.bind(node))
		node.pressed.connect(click)

func point_at(button : BaseButton):
	if not button.disabled:
		BUTTON_POINT.play()

func click():
	BUTTON_CLICK.play()

# ---- The music ----

# It starts in the lobby, and keeps playing while the forest loads. It ends when everyone is there.
# The file is first the part that repeats, and then the ending. The import settings of the file know where it has to go back to the start
func start_music():
	LOBBY_MUSIC.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	LOBBY_MUSIC.play()

func stop_music():
	LOBBY_MUSIC.stop()

# It doesn't go back to the start anymore, so it finishes this round and plays the ending in the next one. The last chord fades out, and then you only hear the forest
func end_music():
	LOBBY_MUSIC.stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
