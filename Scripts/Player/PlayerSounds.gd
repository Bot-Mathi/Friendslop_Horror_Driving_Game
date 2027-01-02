extends Node3D

# Plays the sounds of the player. Your friends' computers also do this for your player, so everyone can hear you.
# The Synchronizer node sends them everything this script needs

const HIT_DAMAGE = 2.0 # HP lost at once. The doll and the Thin One only take a tiny bit each frame, so they make no sound
const SNEAK_VOLUME = 0.3 # How loud your steps are when you crouch. 1 is normal
const SLIDE_SPEED = 1.0 # You don't hear it when you slide slower than this, in m/s
const LOUD_SLIDE_SPEED = 8.0 # This fast has full volume
const DRAG_VOLUME = 0.5 # When the Thin One drags you. He is slow, so it always has the same volume

var _step_count : int = 0
var _was_in_air : bool = false
var _old_health : float = 100.0

@onready var PLAYER = get_parent()
@onready var FOOTSTEPS = $Footsteps
@onready var JUMP = $Jump
@onready var LAND = $Land
@onready var HURT = $Hurt # Picks a random one of four
@onready var OUT_OF_BREATH = $OutOfBreath
@onready var SLIDE = $Slide
@onready var PUT_ON_LOOP = $PutOnLoop # While you hold E to put a part on a car
@onready var PULL_LOOP = $PullLoop # While you hold E to pull the doll off

func _physics_process(_delta: float) -> void:
	# One step each time the head bobs. On the rollerblades _walk_distance stands still
	var step_count = int(PLAYER._walk_distance * PLAYER.BOB_PER_METER / TAU)
	if step_count != _step_count:
		FOOTSTEPS.play_step(SNEAK_VOLUME if PLAYER._is_crouching else 1.0)
	_step_count = step_count

	var on_foot = not PLAYER.driving and not PLAYER.is_down and PLAYER.caught_by == null
	var is_in_air = on_foot and PLAYER._floor_timer < 0
	if on_foot and _was_in_air and not is_in_air:
		LAND.play()
	_was_in_air = is_in_air

	if _old_health - PLAYER.health > HIT_DAMAGE and PLAYER.BODY.visible: # When the policeman eats you, you only hear his ribs
		HURT.play()
	_old_health = PLAYER.health

	play_loop(OUT_OF_BREATH, PLAYER._is_breathless and not PLAYER.is_dead)
	play_loop(PUT_ON_LOOP, PLAYER._is_putting_on)
	play_loop(PULL_LOOP, PLAYER._pull_timer > 0)

	var slide_speed = PLAYER.velocity.length()
	var is_sliding = PLAYER.is_down and PLAYER._has_landed and slide_speed > SLIDE_SPEED
	var is_dragged = PLAYER.is_dragged and not PLAYER.caught_by.is_grabbing() # First he only holds you
	play_loop(SLIDE, is_sliding or is_dragged)
	SLIDE.volume_linear = DRAG_VOLUME if is_dragged else min(slide_speed / LOUD_SLIDE_SPEED, 1.0)

# PlayerMovement.gd calls this on everyone's computer
@rpc("call_local")
func jump():
	JUMP.play()

func play_loop(sound : AudioStreamPlayer3D, on : bool):
	if sound.playing != on:
		sound.playing = on
