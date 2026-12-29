extends Node3D

# Add MapMarker.tscn as a child of a monster or NPC, and it shows up on the minimap. Hide it, and it is gone from the map.
# The view cone points the same way as the marker, which is forward (-Z).
# Turn on is_enemy for monsters. Look at the top of _ready in Policeman.gd to see how he tells it how far he can see

@export var color : Color = Color.RED
@export var is_enemy : bool = false # Enemies are only on the map when show_enemies is on in Minimap.gd
@export var view_angle : float = 90.0 # How wide it can see, in degrees. 360 is all the way around
@export var view_distance : float = 0.0 # How far it can see, in meters. 0 is no cone
@export var text : String = "" # For example what the monster is doing right now
@export var text_height : float = 5.0 # How many pixels the text is below the middle of the dot

func _ready():
	add_to_group("MapMarker")
