extends Area3D

# The bush doesn't look for the car, because thousands of bushes looking all the time is slow.
# The car has a BushDetector that looks for bushes, and calls hit_by_car. Only bushes and fences are on
# collision layer 5, and the player can walk through them

@export var models : Array[PackedScene] # Each bush picks a random one
@export var view_distance : float = 150.0 # The map sets this to the same as the trees
@export var is_fence : bool = false # A fence sounds different when it breaks

@export_group("Breaking")
@export var slow_down : float = 0.05 # How much speed the car loses. 0 is nothing, 1 is a full stop
@export var branch : PackedScene
@export var branch_amount : int = 10
@export var side_speed : float = 5.0 # How fast the branches fly to the sides
@export var up_speed : float = 4.0
@export var branch_lifetime : float = 6.0 # Seconds before the branches disappear

func _ready():
	var model = models.pick_random().instantiate()
	model.get_child(0).visibility_range_end = view_distance
	add_child(model)

func hit_by_car(car : RigidBody3D):
	for i in branch_amount:
		throw_branch(car)
	car.linear_velocity *= 1.0 - slow_down
	if is_fence:
		car.CRASH_SOUNDS.FENCE_BREAKS.play()
	else:
		car.CRASH_SOUNDS.BUSH_BREAKS.play()
	queue_free()

func throw_branch(car : RigidBody3D):
	var new_branch = branch.instantiate()
	new_branch.position = position + Vector3(randf_range(-0.7, 0.7), randf_range(0.4, 1.2), randf_range(-0.7, 0.7))
	new_branch.rotation = Vector3(randf_range(0, TAU), randf_range(0, TAU), 0)
	new_branch.add_collision_exception_with(car)

	# Branches on the left side of the car fly to the left, and the others fly to the right
	var side = car.global_basis.x
	if car.to_local(new_branch.position).x < 0:
		side = -side
	new_branch.linear_velocity = car.linear_velocity * randf_range(0.3, 0.8)
	new_branch.linear_velocity += side * side_speed * randf_range(0.5, 1.5)
	new_branch.linear_velocity += Vector3.UP * up_speed * randf_range(0.5, 1.5)
	new_branch.angular_velocity = Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10))

	add_sibling(new_branch)
	get_tree().create_timer(branch_lifetime).timeout.connect(new_branch.queue_free)
