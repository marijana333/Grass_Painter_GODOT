@tool
extends EditorPlugin

func _enter_tree():
	# Register our custom node type
	add_custom_type("GrassPainter", "Node", preload("grass_painter_node.gd"), null)
	add_custom_type("GrassPainter_Range", "Node", preload("grass_painter_range.gd"), null)
	print("Grass Painter Plugin Loaded - Add 'GrassPainter' node to your scene")

func _exit_tree():
	remove_custom_type("GrassPainter")
	remove_custom_type("GrassPainter_Range")
	print("Grass Painter Plugin Unloaded")
