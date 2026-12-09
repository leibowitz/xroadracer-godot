extends Node
## Application entry. Mirrors main.c: SDL_Init, then loadGame() which shows
## the splash for 2 seconds (or until any key is pressed) and then shows the
## game menu. Launching with the editor scene (-scene) opens the editor.

const SPLASH_TIME_MS := 2000

@onready var _splash: TextureRect = $Splash
@onready var _splash_label: Label = $SplashLabel

var _splash_ms := 0
var _splash_active := true


func _ready() -> void:
	_splash.texture = load("res://assets/images/xrr_splash.png") as Texture2D
	_splash_label.text = ""
	_splash_label.hide()


func _physics_process(delta: float) -> void:
	if not _splash_active:
		return
	_splash_ms += int(delta * 1000.0)
	if _splash_ms >= SPLASH_TIME_MS:
		_show_menu()


func _show_menu() -> void:
	_splash_active = false
	var menu_scene: PackedScene = load("res://scenes/menu.tscn")
	var menu: Node = menu_scene.instantiate()
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	queue_free()


func _input(event: InputEvent) -> void:
	if _splash_active and event is InputEventKey and (event as InputEventKey).pressed:
		_show_menu()
