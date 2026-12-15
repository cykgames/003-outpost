class_name Hud
extends CanvasLayer


@onready var healthbar := $Info/PanelContainer/Rows/Health/HealthBar as TextureProgressBar
@onready var money_label := $Info/PanelContainer/Rows/Money/Label as Label
@onready var gameover := $UI/GameOver as GameOver
@onready var pause := $UI/Pause as PanelContainer
@onready var wave_label := $Info/WaveLabel as Label
@onready var nextwave_panel := $Info/NextWave as PanelContainer
@onready var countdown_label := $Info/NextWave/Rows/Countdown as Label
@onready var nextwave_timer := $Info/NextWave/Timer as Timer

var _camera: Camera2D
var _last_money := -1
var _last_countdown_second := -1
var _money_tween: Tween


func _ready() -> void:
	# Sync the money baseline before the first _process tick, otherwise the
	# startup value reads as "income" and flashes the label green on frame 1.
	_last_money = Global.money
	money_label.text = str(Global.money)
	_build_touch_buttons()


# Called by the parent Camera2D once it is ready.
func bind_camera(cam: Camera2D) -> void:
	_camera = cam


# On-screen controls for touch devices: zoom +/- (bottom-right) and a pause
# button (top-left). Built in code so they adapt to any screen size. The layer
# is inserted at the bottom so the GameOver/Pause panels render above it.
func _build_touch_buttons() -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	move_child(layer, 0)

	var zoom_box := VBoxContainer.new()
	zoom_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	zoom_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	zoom_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	zoom_box.position = Vector2(-24, -24)
	zoom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(zoom_box)

	var zoom_in_btn := Button.new()
	zoom_in_btn.text = "+"
	zoom_in_btn.custom_minimum_size = Vector2(80, 80)
	zoom_in_btn.pressed.connect(func() -> void:
		if _camera:
			_camera.zoom_in())
	zoom_box.add_child(zoom_in_btn)

	var zoom_out_btn := Button.new()
	zoom_out_btn.text = "-"
	zoom_out_btn.custom_minimum_size = Vector2(80, 80)
	zoom_out_btn.pressed.connect(func() -> void:
		if _camera:
			_camera.zoom_out())
	zoom_box.add_child(zoom_out_btn)

	var pause_btn := Button.new()
	pause_btn.text = "II"
	pause_btn.custom_minimum_size = Vector2(72, 72)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pause_btn.position = Vector2(12, 80)
	pause_btn.pressed.connect(_on_pause_button_pressed)
	layer.add_child(pause_btn)


func _on_pause_button_pressed() -> void:
	if not Global.is_gameover and pause:
		pause._enable(not get_tree().paused)


func _process(_delta: float) -> void:
	# Money label only touches the Label (and flashes) when the value changes;
	# the old code rebuilt the string every frame.
	if Global.money != _last_money:
		_flash_money(Global.money > _last_money)
		_last_money = Global.money
		money_label.text = str(Global.money)
	if not nextwave_timer.is_stopped():
		# Cache the text: only touch the Label when the whole-second value
		# actually changes instead of rebuilding the string every frame.
		var sec := int(nextwave_timer.time_left) + 1
		if sec != _last_countdown_second:
			_last_countdown_second = sec
			countdown_label.text = str(sec)
	# Low-health pulse: cheap modulate alpha, no allocation.
	if healthbar.max_value > 0.0:
		var frac := healthbar.value / healthbar.max_value
		if frac < 0.3:
			healthbar.modulate.a = 0.6 + 0.4 * absf(
					sin(Time.get_ticks_msec() / 180.0))
		elif healthbar.modulate.a != 1.0:
			healthbar.modulate.a = 1.0


## Feedback flash on the money label: green-ish for income, red for spend.
func _flash_money(gained: bool) -> void:
	if _money_tween != null and _money_tween.is_valid():
		_money_tween.kill()
	money_label.modulate = Color(0.7, 1.3, 0.7, 1.0) if gained \
			else Color(1.5, 0.45, 0.35, 1.0)
	_money_tween = create_tween()
	_money_tween.tween_property(money_label, "modulate", Color.WHITE, 0.35)


## Pop the wave label when a new wave starts.
func _pulse_wave_label() -> void:
	wave_label.scale = Vector2(1.3, 1.3)
	var t := create_tween()
	t.tween_property(wave_label, "scale", Vector2.ONE, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Needed to set the healthbar's initial values
func initialize(max_health) -> void:
	healthbar.max_value = max_health
	healthbar.value = healthbar.max_value


# Used to update the objective's health
func _on_objective_health_changed(cur_health: int) -> void:
	healthbar.value = cur_health


func _on_objective_destroyed() -> void:
	gameover.enable(true)


func _on_spawner_countdown_started(seconds: float) -> void:
	nextwave_panel.show()
	nextwave_timer.start(seconds)


func _on_timer_timeout() -> void:
	nextwave_panel.hide()


# Here just in case a different gameover screen will be used in case of victory
func _on_spawner_enemies_defeated() -> void:
	gameover.enable(true)


func _on_spawner_wave_started(current_wave: int) -> void:
	wave_label.text = "Wave: %d" % current_wave
	_pulse_wave_label()
