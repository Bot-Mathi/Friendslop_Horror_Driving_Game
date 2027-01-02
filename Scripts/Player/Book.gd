extends Node3D

# The book you hold in the car, while you hold Ctrl. It shows what is left of the car, and what Don pays for it.
# Look at a switch and press E to turn it on or off. Look at a part and hold E to eject it.
# The book sits still in your lap, so you can look over it and still see the road.
# Every vehicle has the same pages. A part it doesn't have is just an empty place on the paper

# The boxes on the right page, and the names of the parts in them (CarParts.gd). There is room for 15
const PART_BOXES = {
	"Engine": ["Engine"], "Battery": ["Battery"], "Wheels": ["Wheel"],
	"Doors": ["Door_L", "Door_R", "Back_Door_L", "Back_Door_R"], "Steering wheel": ["SteeringWheel"], "Radiator": ["Radiator"],
	"Headlights": ["Headlight"], "Hood": ["Hood"], "Side mirrors": ["Side_Mirror"],
	"Horn": ["Horn"], "Wiper": ["Wiper"], "Number plate": ["Number_Plate"],
	"Light bar": ["Lightbar"],
}
const PICTURES = "res://Models/Book/" # The picture of a part has the same name as its model
const PART_BOX = preload("res://Scenes/Player/PartBox.tscn")
const SWITCH_BOX = preload("res://Scenes/Player/SwitchBox.tscn")

const GONE = Color(0.5, 0.5, 0.5, 0.35) # The color of a picture when the part is gone
const FADED = Color(1, 1, 1, 0.4)

const BOOK_SIZE = Vector2(0.472, 0.303) # Both pages, in meters
const SHARPNESS = 0.83 # Pixels on the pages for each pixel the window is high. Higher is sharper, but then the text flickers
const RAISE_TIME = 0.25 # Seconds it takes to get the book up
const EJECT_TIME = 1.0 # Seconds you hold E to eject a part

var raised : float = 0.0 # 0 is hidden, and 1 is in front of you. The arms follow it (PlayerAnimation.gd)
var help_text : String = "" # What E does with the box you look at

var _car : RigidBody3D # The car the pages are about
var _missing = [] # The parts that were missing when we took the picture of the car
var _box : Control # The box you look at
var _is_pressing : bool = false # You pressed E on the box, and still hold it
var _eject_timer : float = 0.0
var _is_honking : bool = false

@onready var PLAYER = get_parent()
@onready var PLACE = position
@onready var PAGES = $Pages
@onready var PICTURE = $Picture
@onready var PAPER = $Pages/Paper
@onready var TITLE = $Pages/Paper/Title
@onready var CAR_PICTURE = $Pages/Paper/Picture
@onready var PARTS_LEFT = $Pages/Paper/PartsLeft
@onready var FULL_PRICE = $Pages/Paper/FullPrice
@onready var PRICE = $Pages/Paper/Price
@onready var SWITCHES = $Pages/Paper/Switches
@onready var PARTS = $Pages/Paper/Parts
@onready var CHOICE = $Pages/Paper/Choice # The small paper where you choose which wheel
@onready var CHOICE_TITLE = $Pages/Paper/Choice/Title
@onready var CHOICES = $Pages/Paper/Choice/Boxes

func _ready():
	# The pages are drawn flat, and then put on the model of the book
	var paper = StandardMaterial3D.new()
	paper.albedo_texture = PAGES.get_texture()
	paper.albedo_color = Color(0.7, 0.7, 0.7) # Otherwise it is too bright in daylight
	paper.roughness = 1.0
	$Model/Pages.material_override = paper
	CAR_PICTURE.texture = PICTURE.get_texture()
	for model in $Model.get_children():
		model.layers = 2 # The lights on the police car don't shine on layer 2 (PoliceLights.gd)

func _process(delta: float) -> void:
	raised = move_toward(raised, 1.0 if PLAYER.is_reading else 0.0, delta / RAISE_TIME)
	position = PLACE + Vector3.DOWN * 0.4 * (1 - raised)
	visible = raised > 0
	PAGES.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED

	if PLAYER.is_reading:
		if _car != PLAYER.car:
			_car = PLAYER.car
			make_pages()
		var height = get_window().size.y * SHARPNESS
		PAGES.size = Vector2(height * PAPER.size.x / PAPER.size.y, height)
		update_pages()
	if PLAYER.is_multiplayer_authority():
		use_book(delta)

# ---- The pages ----

func make_pages():
	for old_box in SWITCHES.get_children() + PARTS.get_children():
		old_box.free()
	TITLE.text = _car.scene_file_path.get_file().get_basename().capitalize().to_upper() # PoliceCar.tscn is POLICE CAR
	FULL_PRICE.text = "$%d with every part" % _car.PARTS.get_price(true)

	for switch_name in _car.SWITCH_PARTS: # They are in the right order there
		if switch_name not in _car.switches: # The Vespa has no trunk and no cabin light
			continue
		var box = SWITCH_BOX.instantiate()
		box.switch_name = switch_name
		box.get_node("Name").text = switch_name
		SWITCHES.add_child(box)
		if switch_name == "Horn": # It only makes a sound while you hold it
			box.get_node("On").hide()
			box.get_node("Off").hide()
			box.get_node("Circle").hide()
			box.get_node("Honk").show()

	# The police car has one more row of switches, so there is less room for the picture
	CAR_PICTURE.offset_top = 618 if SWITCHES.get_child_count() > 8 else 484

	for box_name in PART_BOXES:
		var parts = _car.PARTS.parts.filter(func(part): return part.name in PART_BOXES[box_name])
		parts.sort_custom(func(a, b): return get_place_number(a) < get_place_number(b))
		add_part_box(PARTS, box_name, parts)
	take_picture()

func add_part_box(page : Control, box_name : String, parts : Array):
	var box = PART_BOX.instantiate()
	box.parts = parts
	box.get_node("Name").text = box_name if parts.size() > 1 else box_name.trim_suffix("s") # The Vespa only has one headlight
	page.add_child(box)
	if parts.is_empty(): # The box is still there, so the next ones stay in their places
		box.modulate.a = 0

	var pictures = box.get_node("Pictures")
	pictures.columns = 2 if parts.size() > 1 else 1
	for part in parts:
		var picture = TextureRect.new()
		picture.texture = load(PICTURES + part.scene_file_path.get_file().get_basename() + ".png")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pictures.add_child(picture)

func take_picture():
	_missing = _car.PARTS.missing.duplicate()
	PICTURE.take_picture(_car)

func update_pages():
	if _missing != _car.PARTS.missing:
		take_picture()
	PARTS_LEFT.text = "%d of %d" % [_car.PARTS.parts.size() - _missing.size(), _car.PARTS.parts.size()]
	PRICE.text = "$" + str(_car.PARTS.get_price(false))

	for box in SWITCHES.get_children():
		box.is_dead = not _car.switch_works(box.switch_name)
		show_switch(box, _car.switches[box.switch_name])
	for box in PARTS.get_children() + CHOICES.get_children():
		show_parts(box)

# Moves the blue circle to ON or OFF
func show_switch(box : Control, on : bool):
	var on_text = box.get_node("On")
	var off_text = box.get_node("Off")
	box.get_node("Name").modulate = FADED if box.is_dead else Color.WHITE
	box.get_node("Honk").modulate = FADED if box.is_dead else Color.WHITE
	on_text.modulate = Color.WHITE if on and not box.is_dead else FADED
	off_text.modulate = FADED if on or box.is_dead else Color.WHITE
	var circled = on_text if on else off_text
	box.get_node("Circle").position = circled.position + (circled.size - box.get_node("Circle").size) / 2
	box.get_node("Circle").modulate = FADED if box.is_dead else Color.WHITE

func show_parts(box : Control):
	var left = 0
	for i in box.parts.size():
		var is_gone = box.parts[i] in _car.PARTS.missing
		box.get_node("Pictures").get_child(i).modulate = GONE if is_gone else Color.WHITE
		if not is_gone:
			left += 1

	box.is_dead = left == 0
	box.get_node("Name").modulate = FADED if box.is_dead else Color.WHITE
	var count = box.get_node("Count")
	count.text = "%d/%d" % [left, box.parts.size()]
	count.visible = left != 1 or box.parts.size() > 1 # You can see it is there when there is only one
	count.modulate = FADED if box.is_dead else Color.WHITE
	count.self_modulate = box.RED if left < box.parts.size() else box.INK
	if box.parts.size() == 1 and box.parts[0].name == "Battery" and _car.PARTS.battery_is_dead and left == 1:
		count.text = "Dead" # The police killed it. You can eject it and find a new one
		count.visible = true
		count.self_modulate = box.RED

# ---- Using the book ----

func use_book(delta : float):
	var box = get_box_you_look_at()
	if box != _box:
		if is_instance_valid(_box): # The choices are deleted when you have chosen
			_box.is_looked_at = false
		if box != null:
			box.is_looked_at = true
		_box = box
		_is_pressing = false

	if Input.is_action_just_pressed("interact"):
		_is_pressing = true
		press_box()
	if not Input.is_action_pressed("interact") or not PLAYER.is_reading:
		_is_pressing = false

	honk(_is_pressing and _box != null and _box.switch_name == "Horn")
	eject(delta)
	update_help_text()
	if not PLAYER.is_reading:
		CHOICE.hide()

# The box in the middle of the screen. It is null if there is none, or if it is dead
func get_box_you_look_at() -> Control:
	if not PLAYER.is_reading or raised < 1:
		return null

	# Where your eyes hit the book. The book is flat, with 0 in the middle
	var eyes = to_local(PLAYER.CAMERA.global_position)
	var direction = global_basis.inverse() * -PLAYER.CAMERA.global_basis.z
	var hit = Plane(Vector3.BACK, 0).intersects_ray(eyes, direction)
	if hit == null:
		return null
	var point = Vector2(hit.x / BOOK_SIZE.x + 0.5, 0.5 - hit.y / BOOK_SIZE.y) * PAPER.size

	var boxes = CHOICES.get_children() if CHOICE.visible else SWITCHES.get_children() + PARTS.get_children()
	for box in boxes:
		if box.get_global_rect().has_point(point) and not box.is_dead:
			return box
	return null

func press_box():
	if _box == null:
		CHOICE.hide()
	elif _box.parts.size() > 1:
		open_choice(_box)
	elif _box.switch_name != "" and _box.switch_name != "Horn":
		var on = not _car.switches[_box.switch_name]
		_car.turn_switch.rpc(_box.switch_name, on)
		PLAYER.HAND_SOUNDS.flip_switch.rpc(on)

# Only tells the others when it starts and stops
func honk(on : bool):
	if on != _is_honking:
		_is_honking = on
		_car.turn_switch.rpc("Horn", on)

func eject(delta : float):
	if not _is_pressing or _box == null or _box.parts.size() != 1:
		if _eject_timer > 0:
			PLAYER.RETICAL.fill = 0
		_eject_timer = 0.0
		return

	_eject_timer += delta
	PLAYER.RETICAL.fill = _eject_timer / EJECT_TIME
	if _eject_timer > EJECT_TIME:
		_is_pressing = false
		_car.PARTS.ask_to_eject.rpc(_car.PARTS.parts.find(_box.parts[0]))
		CHOICE.hide()

func update_help_text():
	help_text = ""
	if _box == null:
		return
	if _box.switch_name == "Horn":
		help_text = "HOLD (E) TO HONK"
	elif _box.parts.size() == 1:
		help_text = "HOLD (E) TO EJECT"
	else:
		help_text = "PRESS (E)"

# ---- Choosing between more of the same part ----

func open_choice(box : Control):
	for old_box in CHOICES.get_children():
		old_box.free()
	CHOICE_TITLE.text = "Eject which %s?" % box.get_node("Name").text.to_lower().trim_suffix("s")
	for part in box.parts:
		add_part_box(CHOICES, get_place_name(part, box.parts), [part])
	CHOICE.show()

# Front left is first, then front right, back left and back right
func get_place_number(part : Node3D) -> float:
	var place = _car.to_local(part.global_position)
	return round(place.z) * 10 + place.x

# The parts are in order, so the first is closest to the front of the car, and the last is closest to the back
func get_place_name(part : Node3D, all_parts : Array) -> String:
	var place = _car.to_local(part.global_position)
	var length = _car.to_local(all_parts[-1].global_position).z - _car.to_local(all_parts[0].global_position).z
	var side = "left" if place.x < 0 else "right"
	if length < 0.5: # They are next to each other
		return side.capitalize()
	var end = "Front" if place.z < 0 else "Back"
	if abs(place.x) < 0.1: # The wheels on the Vespa are in the middle
		return end
	return end + " " + side
