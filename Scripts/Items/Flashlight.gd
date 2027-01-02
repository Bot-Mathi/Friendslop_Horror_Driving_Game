extends "res://Scripts/Car/Part.gd"

# F turns it on and off, but it only shines while someone holds it. On the belt and on the ground it is dark.
# The battery runs out while it shines. It charges when you sit in a vehicle with the engine on.
# Everyone counts the battery on their own computer, so nothing is sent

const BATTERY_TIME = 240.0 # Seconds it can shine
const CHARGE_SPEED = 4.0 # Seconds of light it gets back for each second in the car
const LOW_BATTERY = 30.0 # It blinks when there are this many seconds left
const BRIGHTNESS = 7.0

var is_on : bool = true # Then it shines as soon as you take it from the belt
var battery : float = BATTERY_TIME
var _was_blinking : bool = false

@onready var LIGHT = $Light # The Thin One is only afraid of it when it is visible
@onready var FLICKER = $Flicker # Picks a random one of two

func _process(delta: float) -> void:
	LIGHT.visible = is_on and battery > 0 and carrier != null and carrier.carried == self
	if LIGHT.visible:
		battery = max(battery - delta, 0.0)
		var is_blinking = battery < LOW_BATTERY and fmod(battery, 2.0) < 0.15
		LIGHT.light_energy = 1.0 if is_blinking else BRIGHTNESS
		if is_blinking and not _was_blinking:
			FLICKER.play()
		_was_blinking = is_blinking
		# It shines where you look, also for your friends
		LIGHT.global_basis = Basis.from_euler(Vector3(carrier._relative_pitch, carrier._relative_yaw, 0))
	elif carrier != null and carrier.driving and carrier.car.is_on("Engine"):
		battery = min(battery + CHARGE_SPEED * delta, BATTERY_TIME)
