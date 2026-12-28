@tool
extends EditorPlugin

# Adds a button at the top of the editor. It switches all the models between low poly and high poly.
# Every model is in both Models/LowPoly and Models/HighPoly, with the same name.
# The button changes which of the two folders the scenes use. A model that is only in one of them is not changed

const LOW = "res://Models/LowPoly/"
const HIGH = "res://Models/HighPoly/"
const SCENES = "res://Scenes/"
const FOREST = "res://Scenes/Forest/Forest.tscn" # The button looks in this scene to see what is used now

var _button : Button

func _enter_tree():
	_button = Button.new()
	_button.tooltip_text = "Switch all the models between low poly and high poly"
	_button.pressed.connect(switch_models)
	add_control_to_container(CONTAINER_TOOLBAR, _button)
	update_text()

func _exit_tree():
	remove_control_from_container(CONTAINER_TOOLBAR, _button)
	_button.queue_free()

func is_high_poly() -> bool:
	return FileAccess.get_file_as_string(FOREST).contains(HIGH)

func update_text():
	_button.text = "Models: High Poly" if is_high_poly() else "Models: Low Poly"

func switch_models():
	# A model that Godot has not imported yet can't be loaded, so wait for that first
	var files = EditorInterface.get_resource_filesystem()
	if files.is_scanning() or files.is_importing():
		print("Godot is still importing files. Press the button again when it is done")
		return

	EditorInterface.save_all_scenes()

	if is_high_poly():
		switch_folder(SCENES, HIGH, LOW)
	else:
		switch_folder(SCENES, LOW, HIGH)

	# Show the new models in the scenes that are open right now
	for scene in EditorInterface.get_open_scenes():
		EditorInterface.reload_scene_from_path(scene)
	update_text()

# Goes through all the scenes in a folder, and all the folders inside it
func switch_folder(folder : String, from : String, to : String):
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			switch_scene(folder + file, from, to)
	for inside in DirAccess.get_directories_at(folder):
		switch_folder(folder + inside + "/", from, to)

func switch_scene(path : String, from : String, to : String):
	var old_text = FileAccess.get_file_as_string(path)
	var lines = old_text.split("\n")
	for i in lines.size():
		# A line with a model looks like this: [ext_resource type="..." uid="..." path="..." id="..."]
		if not lines[i].contains(from):
			continue
		var model = lines[i].get_slice("path=\"", 1).get_slice("\"", 0)
		if not FileAccess.file_exists(model.replace(from, to)):
			continue
		lines[i] = lines[i].replace(from, to)
		# The uid belongs to the old model, so remove it. Godot makes a new one when the scene is saved
		var uid = lines[i].get_slice("uid=\"", 1).get_slice("\"", 0)
		lines[i] = lines[i].replace(" uid=\"" + uid + "\"", "")

	var new_text = "\n".join(lines)
	if new_text != old_text:
		var file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(new_text)
		file.close()
		ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) # Godot remembers the old scene without this
