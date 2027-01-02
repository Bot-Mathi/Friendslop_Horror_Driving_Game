extends Node

# While the doll sits on your own face, everything you hear is muffled. Your friends still hear everything like normal.
# All sounds in the game go through the Master bus, so one filter on it is enough

const MUFFLED = 500.0 # The filter takes away the sounds above this, in Hz. Lower is more muffled
const NORMAL = 20000.0 # Nobody can hear sounds above this
const MUFFLE_TIME = 0.25 # Seconds from she lands on your face until it is fully muffled
const CLEAR_TIME = 0.15 # And from she is gone until you hear everything again

var _filter = AudioEffectLowPassFilter.new()
var _amount : float = 0.0 # 0 is normal, and 1 is fully muffled

@onready var PLAYER = get_parent()

func _ready():
	process_mode = PROCESS_MODE_ALWAYS # Also when the game is over, so the clips are never muffled
	set_process(PLAYER.is_multiplayer_authority())
	_filter.resonance = 0.7 # So it only takes away what is above MUFFLED, and not so much below it
	if PLAYER.is_multiplayer_authority():
		AudioServer.add_bus_effect(0, _filter) # 0 is the Master bus

func _exit_tree():
	if is_processing(): # Only your own player. When you leave the game, nobody has the same id as before
		AudioServer.remove_bus_effect(0, 0)

func _process(delta: float) -> void:
	if PLAYER.doll != null and not get_tree().paused:
		_amount = move_toward(_amount, 1.0, delta / MUFFLE_TIME)
	else:
		_amount = move_toward(_amount, 0.0, delta / CLEAR_TIME)
	_filter.cutoff_hz = NORMAL * pow(MUFFLED / NORMAL, _amount) # Our ears hear it as an even fade this way
	AudioServer.set_bus_effect_enabled(0, 0, _amount > 0)
