extends Node3D

# Two cables from the battery in one car to the battery in another. If one of the batteries works, the dead one gets its power back.
# A player with the cables in the hand puts one end on the first battery, carries the other end, and connects it to the second one.
# They fall off if the cars get too far apart, or if someone closes a hood

const LENGTH = 6.0 # Meters
const PIECES = 20 # Each cable is made of this many short, straight pieces
const SAG = 0.08 # How far down the middle hangs, for each meter between the batteries
const POLE = Vector3(0.08, 0.12, 0.04) # Where the poles are on the battery. The other one has a negative x
const HAND = Vector3(0.16, -0.3, -0.45) # Where the hands are, seen from the eyes

var car : RigidBody3D # The first car
var other_car : RigidBody3D # The second car. It is null while someone carries the cables
var carrier : CharacterBody3D # The player who carries them
var coil : RigidBody3D # The rolled up cables from the player's hand. They are hidden in here while they connect two cars

@onready var RED = $Red
@onready var BLACK = $Black

func _ready():
	RED.multimesh.instance_count = PIECES
	BLACK.multimesh.instance_count = PIECES

func take(new_car : RigidBody3D, player : CharacterBody3D):
	car = new_car
	car.cables = self
	carrier = player
	car.PARTS.CABLES_CLAMP_ON.play()

func connect_to(new_car : RigidBody3D):
	other_car = new_car
	other_car.cables = self
	other_car.PARTS.CABLES_CLAMP_ON.play()
	coil = carrier.carried
	carrier.lose_carried()
	coil.carrier = null
	coil.reparent(self)
	coil.hide()
	carrier.cables = null
	carrier = null
	if car.PARTS.has_part("Battery") or other_car.PARTS.has_part("Battery"): # A dead battery doesn't count
		for vehicle in [car, other_car]:
			if vehicle.PARTS.battery_is_dead:
				vehicle.PARTS.JUMP_START_WORKS.play()
			vehicle.PARTS.battery_is_dead = false

func remove():
	car.PARTS.PART_IS_EJECTED.play() # The cables sound like a part that comes off
	car.cables = null
	if other_car != null:
		other_car.cables = null
	if carrier != null:
		carrier.cables = null
	if coil != null: # They fall on the ground, so someone can take them again
		var battery = car.PARTS.get_battery()
		coil.show()
		coil.let_go(get_parent(), car.PARTS.get_throw_velocity(battery, Vector3.ZERO))
		coil.global_position = battery.global_position + Vector3.UP * 0.3
		coil.add_collision_exception_with(car)
	queue_free()

# Only the host decides when they fall off
func _physics_process(_delta: float) -> void:
	if multiplayer.is_server() and has_fallen_off():
		car.remove_cables.rpc()
		return
	draw_cable(RED, get_start(1), get_end(1))
	draw_cable(BLACK, get_start(-1), get_end(-1))

func has_fallen_off() -> bool:
	if car.PARTS.get_open_battery() == null:
		return true
	if other_car != null and other_car.PARTS.get_open_battery() == null:
		return true
	return get_start(1).distance_to(get_end(1)) > LENGTH

# The side is 1 for the red cable, and -1 for the black one
func get_start(side : int) -> Vector3:
	return get_pole(car, side)

func get_end(side : int) -> Vector3:
	if other_car != null:
		return get_pole(other_car, side)
	var view = Basis.from_euler(Vector3(carrier._relative_pitch, carrier._relative_yaw, 0))
	return carrier.CAMERA_POSITION.global_position + view * (HAND * Vector3(side, 1, 1))

func get_pole(of_car : RigidBody3D, side : int) -> Vector3:
	return of_car.PARTS.get_battery().to_global(POLE * Vector3(side, 1, 1))

func draw_cable(cable : MultiMeshInstance3D, start : Vector3, end : Vector3):
	cable.get_child(0).global_position = start # The clamps
	cable.get_child(1).global_position = end
	for i in PIECES:
		var from = get_point(start, end, float(i) / PIECES)
		var way = get_point(start, end, float(i + 1) / PIECES) - from
		# Each piece is 1 meter long, so it is stretched to fit
		var piece = Basis.looking_at(way).scaled_local(Vector3(1, 1, way.length()))
		cable.multimesh.set_instance_transform(i, Transform3D(piece, from + way / 2))

# A point on the cable. 0 is the start, and 1 is the end. It goes up over the edge of the car, and hangs down in the middle
func get_point(start : Vector3, end : Vector3, part : float) -> Vector3:
	return start.lerp(end, part) + Vector3.UP * sin(part * PI * 3) * SAG * start.distance_to(end)
