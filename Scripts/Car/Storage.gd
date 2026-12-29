extends StaticBody3D

# The room for things in a vehicle: The trunk in the car, and the crate on the Vespa.
# The things lie there for real, so you put them where you look, and everyone can take them again.
# This node is in the middle of the floor. The players look at it with their own raycast (StorageRay in Player.tscn),
# because the car's big collision box is around it

const LID_SPEED = 160.0 # Degrees per second
const LONGEST = 1.0 # Meters. The doors and the hood are longer than this, so they don't fit in the trunk

@export var title : String = "trunk" # What it is called on the screen
@export var size : Vector3 = Vector3(1.3, 0.4, 0.84) # The room inside it, in meters
@export var room : int = 6 # How many things there is room for
@export var only_small : bool = false # Only things that fit on the belt. They stand up, so there is room for more of them

@export_group("Lid")
@export var lid : Node3D # It is empty if there is no lid, and then it is always open
@export var lid_angle : float = 82.0

@export_group("When the game starts")
@export var tools : Array[PackedScene] # It begins with random tools from this list
@export var tool_count : int = 3

var is_open : bool: # E on the trunk, or the switch in the book
	get: return lid == null or CAR.switches["Open trunk"]

@onready var CAR = get_parent()

func _ready():
	if lid != null:
		CAR.switches["Open trunk"] = false # Now the book has a switch for it
	add_tools()

func _physics_process(delta: float) -> void:
	if lid != null:
		lid.rotation_degrees.x = move_toward(lid.rotation_degrees.x, lid_angle if is_open else 0.0, LID_SPEED * delta)

# Everyone has the same seed and the same name for the car, so all players get the same tools
func add_tools():
	var random = RandomNumberGenerator.new()
	random.seed = hash(str(CAR.name) + str(Network.map_seed))
	var left = tools.duplicate()
	for i in min(tool_count, left.size()):
		var tool = left.pop_at(random.randi() % left.size()).instantiate()
		tool.name = str(CAR.name) + tool.type # The name has to be different from the tools in all the other cars
		add_child(tool)
		var side = (i - (tool_count - 1) / 2.0) / tool_count # From the left to the right
		tool.store(self, get_place(tool, Vector3(side * size.x, 0, 0)))

func get_things() -> Array:
	return get_children().filter(func(thing): return thing.is_in_group("Part"))

func has_room_for(thing : RigidBody3D) -> bool:
	if get_things().size() >= room:
		return false
	return thing.is_small if only_small else thing.get_length() < LONGEST

# Where a thing lies when you put it down on a point. The point and the place are seen from this node
func get_place(thing : RigidBody3D, point : Vector3) -> Transform3D:
	var turn = thing.get_turn(Vector3.RIGHT, Vector3.UP) # Flat on the floor
	if only_small:
		turn = thing.get_turn(Vector3.UP, Vector3.RIGHT)
	var half = (turn * thing.SHAPE.shape.size).abs() / 2

	# Keep it inside the walls
	var free = (size / 2 - half).max(Vector3.ZERO)
	point.x = clamp(point.x, -free.x, free.x)
	point.z = clamp(point.z, -free.z, free.z)
	point.y += half.y
	return Transform3D(turn, point)

# The point right under where you look. It is on the floor, or on top of a thing that already lies there
func get_floor_point(point : Vector3) -> Vector3:
	point.y = 0.0
	if only_small:
		return point
	var above = to_global(point + Vector3.UP)
	var ray = PhysicsRayQueryParameters3D.create(above, to_global(point), collision_layer)
	var hit = get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		point.y = max(to_local(hit.position).y, 0.0)
	return point

# Everything falls out. It runs on everyone's computer
func spill(velocity : Vector3):
	for thing in get_things():
		thing.let_go(CAR.get_parent(), velocity + Vector3.UP * 2)
		thing.add_collision_exception_with(CAR)
