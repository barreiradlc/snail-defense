extends Control

@onready var btn_play:     Button = $CenterCol/VBox/BtnPlay
@onready var btn_settings: Button = $CenterCol/VBox/BtnSettings
@onready var lettuce_icon: Label  = $LettuceAnim

var _bounce_t: float = 0.0

func _ready() -> void:
	btn_play.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/Main.tscn")
	)
	btn_settings.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/SettingsScreen.tscn")
	)

func _process(delta: float) -> void:
	_bounce_t += delta * 3.0
	lettuce_icon.position.y = 300.0 + sin(_bounce_t) * 18.0
