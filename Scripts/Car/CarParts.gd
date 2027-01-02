extends Node

# The parts on the car, the Vespa and the police car. A crash throws some of them off.
# A part that is gone is only hidden, and a copy of it lies on the ground (Part.gd).
# When someone puts a part back, the hidden one is shown again. That way every part always fits the vehicle it is put on

# The parts are found by their name in the vehicle's scene.
# speed: It can fall off in crashes faster than this (km/h). Small parts are the first to fall off
# score: How important the part is. Don pays more for a high score
# throw: How much of the car's speed it flies away with. Heavy parts land close to the car
# time: Seconds you hold E to put it back on
const PARTS = {
	"Engine": {"speed": 70, "score": 50, "throw": 0.15, "time": 6.0},
	"Battery": {"speed": 70, "score": 20, "throw": 0.3, "time": 2.0},
	"Wheel": {"speed": 70, "score": 15, "throw": 0.7, "time": 3.0},
	"Door_L": {"speed": 40, "score": 10, "throw": 0.4, "time": 2.0},
	"Door_R": {"speed": 40, "score": 10, "throw": 0.4, "time": 2.0},
	"Back_Door_L": {"speed": 40, "score": 10, "throw": 0.4, "time": 2.0},
	"Back_Door_R": {"speed": 40, "score": 10, "throw": 0.4, "time": 2.0},
	"SteeringWheel": {"speed": 40, "score": 10, "throw": 0.5, "time": 2.0},
	"Radiator": {"speed": 40, "score": 10, "throw": 0.3, "time": 2.0},
	"Hood": {"speed": 40, "score": 5, "throw": 0.4, "time": 2.0},
	"Headlight": {"speed": 20, "score": 5, "throw": 0.6, "time": 1.0},
	"Side_Mirror": {"speed": 20, "score": 3, "throw": 0.6, "time": 1.0},
	"Horn": {"speed": 20, "score": 3, "throw": 0.6, "time": 1.0},
	"Lightbar": {"speed": 20, "score": 3, "throw": 0.5, "time": 1.0},
	"Wiper": {"speed": 20, "score": 2, "throw": 0.6, "time": 1.0},
	"Number_Plate": {"speed": 20, "score": 1, "throw": 0.6, "time": 1.0},
}
const PRICE_PER_SCORE = 5 # Don pays this many dollars for each score
const LOOSE_PART = preload("res://Scenes/Car/Part.tscn")
const OUTLINE = preload("res://Scenes/Car/Part_Outline.tres")

@export var sure_speed : float = 180.0 # A part always falls off when the crash is this many km/h faster than its speed. Lower means more lost parts
@export var side_speed : float = 3.0 # How fast the parts fly away from the car
@export var up_speed : float = 3.0
@export var body_price : int = 215 # What Don pays for the car when all the parts are gone
@export var reach : float = 1.5 # How many meters from its place you can look, and still put a part on

var parts : Array[Node3D] = [] # Every part the vehicle is built with. The order is the same for everyone
var missing : Array[Node3D] = [] # The parts that are gone
var battery_is_dead : bool = false

@onready var CAR = get_parent()
@onready var PART_IS_ON = $"../PartSounds/PartIsOn"
@onready var PART_IS_EJECTED = $"../PartSounds/PartIsEjected"
@onready var CABLES_CLAMP_ON = $"../PartSounds/CablesClampOn" # Cables.gd plays these two
@onready var JUMP_START_WORKS = $"../PartSounds/JumpStartWorks"

func _ready():
	for model in CAR.find_children("*", "Node3D"):
		# The model inside a part can have the same name as the part
		if model.name in PARTS and not model.get_parent() in parts:
			parts.append(model)

func has_part(part_name : String) -> bool:
	if part_name == "Battery" and battery_is_dead:
		return false
	return parts.any(func(part): return part.name == part_name and not part in missing)

func get_battery() -> Node3D:
	for part in parts:
		if part.name == "Battery":
			return part
	return null

# The battery, if you can reach it. It is null if the hood is closed, or if the battery is gone
func get_open_battery() -> Node3D:
	var battery = get_battery()
	var is_closed = has_part("Hood") and not CAR.switches["Open hood"]
	return null if is_closed or battery in missing else battery

# What Don pays for the car. A part that is gone costs you its price
func get_price(with_every_part : bool) -> int:
	var price = body_price
	for part in parts:
		if with_every_part or not part in missing:
			price += PARTS[part.name].score * PRICE_PER_SCORE
	return price

# ---- Losing parts ----

# The Damage node calls this, only on the computer that moves the car.
# Every part rolls its own dice. The faster the crash, the bigger the chance that it falls off
func crash(crash_speed : float, car_velocity : Vector3):
	var lost_a_part = false
	for i in parts.size():
		var chance = (crash_speed * 3.6 - PARTS[parts[i].name].speed) / sure_speed
		if not parts[i] in missing and randf() < chance:
			throw_off.rpc(i, get_throw_velocity(parts[i], car_velocity), randi())
			lost_a_part = true
	if lost_a_part:
		CAR.CRASH_SOUNDS.part_breaks_off.rpc()

func get_throw_velocity(part : Node3D, car_velocity : Vector3) -> Vector3:
	var direction = CAR.global_position.direction_to(part.global_position)
	var velocity = car_velocity * PARTS[part.name].throw * randf_range(0.7, 1.3)
	velocity += Vector3(direction.x, 0, direction.z).normalized() * side_speed # Far enough away, so it doesn't land under the car
	velocity += Vector3.UP * up_speed * randf_range(0.5, 1.5)
	return velocity

# Someone ejected the part in the book. Everyone hears it, but only the computer that moves the car can throw it off
@rpc("any_peer", "call_local")
func ask_to_eject(part_index : int):
	var part = parts[part_index]
	if part in missing:
		return
	PART_IS_EJECTED.play()
	if is_multiplayer_authority():
		throw_off.rpc(part_index, get_throw_velocity(part, CAR.linear_velocity), randi())

# The number gives the loose part the same name on every computer
@rpc("call_local")
func throw_off(part_index : int, velocity : Vector3, number : int):
	var part = parts[part_index]
	if part in missing:
		return
	missing.append(part)
	part.hide()

	var loose_part = add_loose_part(part, str(number))
	loose_part.is_dead = part.name == "Battery" and battery_is_dead
	loose_part.add_collision_exception_with(CAR)
	loose_part.linear_velocity = velocity
	loose_part.angular_velocity = velocity.cross(Vector3.UP) + CAR.global_basis.x

# A copy of the part that you can pick up. It has to have the same name for everyone
func add_loose_part(part : Node3D, new_name : String) -> RigidBody3D:
	var loose_part = LOOSE_PART.instantiate()
	loose_part.name = "Part" + new_name
	loose_part.type = part.name
	CAR.add_sibling(loose_part, true)
	loose_part.copy_model(part)
	return loose_part

# The map calls this for the cars you find in the forest. The chance is from 0 to 1
func remove_random_parts(chance : float):
	for part in parts:
		if randf() < chance:
			missing.append(part)
			part.hide()

# ---- Putting parts back ----

# The empty place for a part that is closest to where you look. It is null if the part doesn't fit there
func get_free_place(part_name : String, look_at : Vector3) -> Node3D:
	var closest = null
	var distance = reach
	for part in parts:
		var is_free = part in missing or (part.name == "Battery" and battery_is_dead)
		if is_free and part.name == part_name and part.global_position.distance_to(look_at) < distance:
			closest = part
			distance = part.global_position.distance_to(look_at)
	return closest

# Shows where the part you carry belongs. Only you see it
func show_outline(part : Node3D, on : bool):
	part.visible = on or not part in missing
	for model in part.find_children("*", "MeshInstance3D", true, false):
		model.material_override = OUTLINE if on else null

# This runs for everyone
func put_on(part : Node3D, loose_part : RigidBody3D):
	PART_IS_ON.play()
	if not part in missing: # The dead battery falls out
		throw_off(parts.find(part), get_throw_velocity(part, Vector3.ZERO), loose_part.name.hash())
	missing.erase(part)
	show_outline(part, false)
	if part.name == "Battery":
		battery_is_dead = loose_part.is_dead
	# It keeps the color it had on the other car
	part.get_child(0).set_instance_shader_parameter("paint_color", loose_part.get_color())
	CAR.wake_up()

# The battery stays in the car, but it has no power left. Call it on everyone's computer
func kill_battery():
	battery_is_dead = has_part("Battery") or battery_is_dead
