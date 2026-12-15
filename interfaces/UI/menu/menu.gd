extends Control


@onready var menu_panel := $PanelContainer as PanelContainer
@onready var how_to_play := $HowToPlay as Panel


func _ready() -> void:
	_ready_map_select()
	# Upstream HowToPlay shows desktop mouse instructions; on touch devices
	# swap them for the mobile control scheme (drag pan, button zoom, pause).
	if DisplayServer.is_touchscreen_available():
		$HowToPlay/Sections/Controls/Description/MouseImg.hide()
		$HowToPlay/Sections/Controls/Description/Labels/Select.text = "Tap: select / build"
		$HowToPlay/Sections/Controls/Description/Labels/MoveCamera.text = "Drag: move camera"
		$HowToPlay/Sections/Controls/Description/Labels/Zoom.text = "+ / - buttons: zoom"
		$HowToPlay/Sections/Controls/Description/Labels/Esc.text = "II or back: pause"


func _on_start_pressed() -> void:
	var target := Scenes.selected_map if Scenes.selected_map != "" \
			else Scenes.MAP_TEMPLATE
	Scenes.change_scene(target)


## Map select: remember the choice and restyle the three buttons.
func _on_map_pressed(map_key: String) -> void:
	Scenes.selected_map = Scenes.MAP_PATHS[map_key]
	for b in $PanelContainer/Sections/MapSelect.get_children():
		if b is Button:
			# Button names are "Field"/"Dunes"/"Grove" but map_key is lowercased
			# at connect time; normalize both sides or the highlight never sticks.
			b.modulate = Color(1.0, 0.85, 0.4, 1.0) if b.name.to_lower() == map_key \
					else Color.WHITE


func _ready_map_select() -> void:
	var sel := $PanelContainer/Sections/MapSelect
	if sel == null:
		return
	for b in sel.get_children():
		if b is Button:
			var key := b.name.to_lower()
			b.pressed.connect(_on_map_pressed.bind(key))
	if Scenes.selected_map == "":
		Scenes.selected_map = Scenes.MAP_TEMPLATE
	_on_map_pressed("field")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_how_to_play_pressed() -> void:
	how_to_play.show()
	menu_panel.hide()


func _on_back_pressed() -> void:
	how_to_play.hide()
	menu_panel.show()
