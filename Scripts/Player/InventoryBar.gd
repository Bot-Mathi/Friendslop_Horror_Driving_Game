extends Control

# The paper that comes up from the bottom of the screen when you press 1, 2 or 3. It shows the things on your belt.
# When you are close to a car, there is one more paper with the things in the trunk

const PICTURES = "res://Models/Book/" # Every thing knows the name of its picture (Part.gd)
const ITEM_BOX = preload("res://Scenes/Player/ItemBox.tscn")
const IN_HAND = Color(1, 1, 1, 0.35) # The picture is faded when the thing is not on the belt right now
const GREEN = Color(0.25, 0.5, 0.2) # The battery in the flashlight. It is red when it is almost empty
const SHOW_TIME = 2.0 # Seconds before it goes down again
const SLIDE_TIME = 0.2
const TRUNK_BOX = Vector2(78, 94) # The boxes for the trunk are smaller, so there is room for all of them
const TRUNK_DISTANCE = 3.0 # How many meters from the trunk you can be, and still see what is in it

var _timer : float = 0.0 # Seconds left
var _raised : float = 0.0 # 0 is below the screen, and 1 is all the way up
var _was_up : bool = false

@onready var PLAYER = owner # The player scene this bar is inside
@onready var PAPER_UP = $PaperUp # Only you can hear it
@onready var PAPER_DOWN = $PaperDown
@onready var PAPERS = $Papers
@onready var BELT_BOXES = $Papers/Belt/Boxes
@onready var TRUNK = $Papers/Trunk
@onready var TRUNK_TITLE = $Papers/Trunk/Title
@onready var TRUNK_BOXES = $Papers/Trunk/Boxes

func _ready():
	for slot in PLAYER.belt.size():
		var box = ITEM_BOX.instantiate()
		box.get_node("Number").text = str(slot + 1)
		BELT_BOXES.add_child(box)

func pop_up():
	_timer = SHOW_TIME

func _process(delta: float) -> void:
	if not PLAYER.is_multiplayer_authority():
		return
	_timer -= delta
	if PLAYER.get_storage() != null and PLAYER.get_storage().is_open: # It stays while you look into the trunk
		pop_up()
	var is_up = _timer > 0 and not PLAYER.is_dead
	if is_up != _was_up:
		var sound = PAPER_UP if is_up else PAPER_DOWN
		sound.play()
	_was_up = is_up
	_raised = move_toward(_raised, 1.0 if is_up else 0.0, delta / SLIDE_TIME)
	visible = _raised > 0
	PAPERS.position.y = size.y * (1 - _raised)
	if visible:
		show_belt()
		show_trunk()

func show_belt():
	for slot in PLAYER.belt.size():
		var box = BELT_BOXES.get_child(slot)
		var thing = PLAYER.belt[slot]
		var in_hand = thing != null and thing == PLAYER.carried
		show_thing(box, thing)
		box.get_node("Picture").modulate = IN_HAND if in_hand else Color.WHITE
		box.get_node("Circle").visible = in_hand
		box.get_node("InHand").visible = in_hand

func show_trunk():
	var storage = get_close_storage()
	TRUNK.visible = storage != null
	if storage == null:
		return
	TRUNK_TITLE.text = "In the " + storage.title
	var things = storage.get_things()
	while TRUNK_BOXES.get_child_count() < storage.room:
		var box = ITEM_BOX.instantiate()
		box.custom_minimum_size = TRUNK_BOX
		box.get_node("Name").hide() # There is no room for it. You can see what it is
		TRUNK_BOXES.add_child(box)
	for i in TRUNK_BOXES.get_child_count():
		var box = TRUNK_BOXES.get_child(i)
		box.visible = i < storage.room
		show_thing(box, things[i] if i < things.size() else null)

# An empty box is gray with a dashed line, just like a missing part in the book
func show_thing(box : Control, thing : RigidBody3D):
	box.is_dead = thing == null
	box.get_node("Picture").texture = null if thing == null else load(PICTURES + thing.picture + ".png")
	box.get_node("Name").text = "" if thing == null else thing.type.capitalize()

	var battery = box.get_node("Battery") # Only the flashlight has one
	battery.visible = thing != null and thing.type == "Flashlight"
	if battery.visible:
		battery.value = thing.battery / thing.BATTERY_TIME * 100
		battery.self_modulate = box.RED if thing.battery < thing.LOW_BATTERY else GREEN

# The closest trunk or crate. It is null if you are too far away from all of them
func get_close_storage() -> Node3D:
	var closest = null
	var distance = TRUNK_DISTANCE
	for car in get_tree().get_nodes_in_group("Car"):
		if car.STORAGE.global_position.distance_to(PLAYER.global_position) < distance:
			closest = car.STORAGE
			distance = car.STORAGE.global_position.distance_to(PLAYER.global_position)
	return closest
