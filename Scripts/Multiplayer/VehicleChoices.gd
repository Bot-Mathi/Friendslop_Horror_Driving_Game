extends Object

# The vehicles and the colors you can choose in the lobby.
# Add a new one to the lists, and then both the lobby and the forest know it

const ROLLERBLADES = preload("res://Scenes/Items/Rollerblades.tscn") # Not a real vehicle. You wear them on your feet (Skating.gd)

const VEHICLES = [
	preload("res://Scenes/Car/Car.tscn"),
	preload("res://Scenes/Car/Vespa.tscn"),
	preload("res://Scenes/Car/PoliceCar.tscn"), # Only the black part gets the color. The doors are always white
	ROLLERBLADES,
]

const COLORS = [
	Color(0.45, 0.06, 0.04), # Red
	Color(0.08, 0.2, 0.45), # Blue
	Color(0.62, 0.55, 0.38), # Cream
	Color(0.7, 0.4, 0.03), # Yellow
	Color(0.08, 0.2, 0.09), # Green
	Color(0.62, 0.2, 0.03), # Orange
	Color(0.75, 0.22, 0.42), # Pink
	Color(0.25, 0.08, 0.42), # Purple
	Color(0.3, 0.32, 0.33), # Gray
	Color(0.03, 0.03, 0.035), # Black
]
