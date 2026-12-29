extends Button

# A game in the menu that you can join. The host answers every second.
# When the answers stop, the game is full, started or closed, so the button disappears

const MAX_SILENCE = 3.0 # Seconds. Sometimes an answer gets lost on the way

var _silence : float = 0.0

func _process(delta: float) -> void:
	_silence += delta
	if _silence > MAX_SILENCE:
		queue_free()

func show_game(host_name : String, player_count : int):
	_silence = 0.0
	text = "%s   %d / %d" % [host_name, player_count, Network.MAX_PLAYERS]
