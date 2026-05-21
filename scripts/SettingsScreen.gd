extends Control

@onready var music_slider: HSlider = $VBox/MusicRow/MusicSlider
@onready var sfx_slider:   HSlider = $VBox/SFXRow/SFXSlider
@onready var btn_back:     Button  = $VBox/BtnBack

func _ready() -> void:
	var game: Node = get_node("/root/Game")
	music_slider.value = game.music_volume * 100.0
	sfx_slider.value   = game.sfx_volume   * 100.0

	music_slider.value_changed.connect(func(v: float) -> void:
		game.music_volume = v / 100.0
		game.save_settings()
	)
	sfx_slider.value_changed.connect(func(v: float) -> void:
		game.sfx_volume = v / 100.0
		game.save_settings()
	)
	btn_back.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/HomeScreen.tscn")
	)
