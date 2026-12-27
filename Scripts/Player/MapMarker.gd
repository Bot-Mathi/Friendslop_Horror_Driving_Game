extends Node3D

# Add MapMarker.tscn as a child of a monster or NPC, and it shows up on the minimap.
# The view cone points the same way as the marker, which is forward (-Z)

@export var color : Color = Color.RED
@export var view_angle : float = 90.0 # How wide it can see, in degrees
@export var view_distance : float = 0.0 # How far it can see, in meters. 0 is no cone
@export var text : String = "" # For example what the monster is doing right now

func _ready():
	add_to_group("MapMarker")
