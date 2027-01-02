extends Node3D

# Where you wait until the host starts the game. You choose your vehicle and its color here.
# When you are ready, you sit in it and turn on the lights. Your own place is always the one in front

const VehicleChoices = preload("res://Scripts/Multiplayer/VehicleChoices.gd")
const COLOR_BUTTON = preload("res://Scenes/Menu/ColorButton.tscn")
const QUIET_TIME = 1.0 # Seconds. When you join, you first hear about everyone who is already here. That is silent

var _is_quiet : bool = true
var _old_choices = {} # What everyone had chosen before, so we can hear when someone changes it

@onready var SPOTS = $Spots.get_children() # The closest one is first
@onready var INFO_TEXT = $UserInterface/InfoText
@onready var MONSTER_CHECK_BOX = $UserInterface/MonsterCheckBox
@onready var LEFT_BUTTON = $UserInterface/Paper/LeftButton
@onready var RIGHT_BUTTON = $UserInterface/Paper/RightButton
@onready var VEHICLE_NAME = $UserInterface/Paper/VehicleName
@onready var COLORS = $UserInterface/Paper/Colors
@onready var READY_BUTTON = $UserInterface/Paper/ReadyButton
@onready var HELP_TEXT = $UserInterface/Paper/HelpText
@onready var POP_JOIN = $PopJoin
@onready var POP_LEAVE = $PopLeave

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	for i in VehicleChoices.COLORS.size():
		var button = COLOR_BUTTON.instantiate()
		button.self_modulate = VehicleChoices.COLORS[i].lightened(0.1) # The paint also looks lighter in the light
		button.pressed.connect(choose_color.bind(i))
		COLORS.add_child(button)

	MONSTER_CHECK_BOX.button_pressed = Network.show_monsters
	Network.choices_changed.connect(show_players)
	multiplayer.peer_connected.connect(player_joined)
	multiplayer.peer_disconnected.connect(player_left)
	show_players()
	await get_tree().create_timer(QUIET_TIME).timeout
	_is_quiet = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("exit"):
		Network.leave_game()

func get_my_choice() -> Array:
	return Network.get_choice(multiplayer.get_unique_id())

# The id is not used in these two, but the signals send it
func player_joined(_id : int):
	if not _is_quiet:
		POP_JOIN.play()
	show_players()

func player_left(_id : int):
	POP_LEAVE.play()
	show_players()

# ---- What you see ----

# Runs every time someone joins, leaves or chooses something
func show_players():
	var ids = Network.get_players()
	var my_id = multiplayer.get_unique_id()
	var names = {}
	for i in ids.size():
		names[ids[i]] = "Player " + str(i + 1) # Until we have the Steam names

	# You are always first, so you get the place in front
	ids.erase(my_id)
	ids.push_front(my_id)
	for i in SPOTS.size():
		if i < ids.size():
			show_player(SPOTS[i], ids[i], names[ids[i]])
			play_sounds(SPOTS[i], ids[i])
		else:
			SPOTS[i].clear()
	show_paper()
	show_info(ids.size())

func show_player(spot : Node3D, id : int, player_name : String):
	var choice = Network.get_choice(id).duplicate()
	var text = "Ready" if choice[2] else "Not ready"
	if id == 1: # The host is always ready to drive
		choice[2] = true
		text = "Host"
	if id == multiplayer.get_unique_id():
		player_name += " (you)"
	spot.show_player(player_name, Network.get_person(id), choice, text)

# Only when they have changed something
func play_sounds(spot : Node3D, id : int):
	var choice = Network.get_choice(id)
	var old_choice = _old_choices.get(id, choice)
	_old_choices[id] = choice
	if _is_quiet:
		return
	if choice[0] != old_choice[0] or choice[1] != old_choice[1]:
		spot.play_drop()
	if choice[2] and not old_choice[2]:
		spot.play_ready()

func show_paper():
	var choice = get_my_choice()
	VEHICLE_NAME.text = SPOTS[0].get_vehicle_name()
	for i in COLORS.get_child_count():
		COLORS.get_child(i).disabled = choice[2] # You can't change anything while you are ready
		COLORS.get_child(i).get_node("Circle").visible = i == choice[1]
	LEFT_BUTTON.disabled = choice[2]
	RIGHT_BUTTON.disabled = choice[2]

	if multiplayer.is_server():
		READY_BUTTON.text = "START"
		READY_BUTTON.disabled = not Network.is_everyone_ready()
		HELP_TEXT.text = "Everyone has to be ready first" if READY_BUTTON.disabled else "Drive into the forest"
	else:
		READY_BUTTON.text = "NOT READY" if choice[2] else "READY"
		HELP_TEXT.text = "Get out again" if choice[2] else "Get in and turn on the lights"
		if SPOTS[0].has_rollerblades():
			HELP_TEXT.text = "Take them off again" if choice[2] else "Put them on"

func show_info(player_count : int):
	INFO_TEXT.text = str(player_count) + " of " + str(Network.MAX_PLAYERS) + " players"
	if not multiplayer.is_server():
		INFO_TEXT.text += "\nWaiting for the host to start"
	if Network.maps_were_different:
		INFO_TEXT.text += "\nYour maps were not the same. Everyone needs the same version of the game"

# ---- The buttons ----

func _on_left_button_pressed():
	change_vehicle(-1)

func _on_right_button_pressed():
	change_vehicle(1)

# 1 is the next vehicle, and -1 is the one before. After the last one it starts over
func change_vehicle(step : int):
	var choice = get_my_choice()
	Network.choose(posmod(choice[0] + step, VehicleChoices.VEHICLES.size()), choice[1], false)

func choose_color(color : int):
	Network.choose(get_my_choice()[0], color, false)

# Only changes your own map, so the others can still see the monsters on theirs
func _on_monster_check_box_toggled(is_on : bool):
	Network.show_monsters = is_on

func _on_ready_button_pressed():
	if multiplayer.is_server():
		Network.start_game()
	else:
		var choice = get_my_choice()
		Network.choose(choice[0], choice[1], not choice[2])
