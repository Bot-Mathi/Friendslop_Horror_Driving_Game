extends Node3D

# A swarm of moths under a streetlight. PlaceMoths.gd chooses which streetlights have one. They love light, but they are not dangerous themselves.
# When a player drives past with the headlights on, moths fly over and sit down on them (CarMoths.gd).
# The moths here are only particles and they always stay, so the next car gets moths too.
# They don't care about flashlights, the cabin light or the police. The host decides who gets moths

@export var attach_distance : float = 4.5 # How close to the lamp a car has to drive

@onready var MAP_MARKER = $MapMarker

func _ready():
	MAP_MARKER.view_distance = attach_distance
	set_physics_process(false) # They wait until everyone is here
	Network.everyone_loaded.connect(set_physics_process.bind(true))

func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	for car in get_tree().get_nodes_in_group("Car"):
		if can_attach(car):
			car.MOTHS.attach.rpc(global_position)

# The police have the number -1, and they get no moths
func can_attach(car : RigidBody3D) -> bool:
	var way = car.global_position - global_position
	way.y = 0 # The lamp hangs high above the road
	return way.length() < attach_distance and car.driver > 0 and car.is_on("Lights") and not car.MOTHS.is_attached
