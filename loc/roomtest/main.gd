extends Node2D

const PSEUDO_3D_ROOM := preload("res://loc/roomtest/pseudo_3d_room_layers.gd")

@onready var fade_anim: AnimationPlayer = $FadeLayer/AnimationPlayer
@onready var player: Node = $c3
@onready var player_health: Node = $c3/HealthComponent
@onready var notification: Control = $UI/Notification
@onready var game_over: Control = $UI/GameOver
@onready var day_manager: Node = $DayManager


func _ready() -> void:
	# Подключаем сигналы здоровья к обработчикам интерфейса.
	player_health.health_amount_changed.connect(_on_health_amount_changed)
	player_health.died.connect(_on_player_died)

	# Восстанавливаем торты, выброшенные в предыдущие игровые дни.
	CheckpointManager.restore_dropped_cakes(self)

	# Псевдо-3D для фона комнаты. Включается в настройках графики.
	var room_background := get_node_or_null("Node2D/TextureRect") as Control
	if room_background != null:
		# Контроллер уже находится в сцене, чтобы его @export-параметры
		# можно было настраивать в инспекторе. В режиме 2D он фон не меняет.
		var pseudo_3d := get_node_or_null("Pseudo3DController") as Node
		if pseudo_3d != null:
			pseudo_3d.setup(room_background)
		else:
			push_warning("Не найден узел Pseudo3DController в сцене комнаты.")


func _process(_delta: float) -> void:
	# Ловим ESC и Select через InputMap (ui_cancel).
	if Input.is_action_just_pressed("ui_cancel"):
		# Открытый инвентарь поглощает Esc/Select: закрывается он, а не игра.
		var inventory: Node = get_tree().get_first_node_in_group("inventory")
		if inventory != null and inventory.has_method("handle_cancel") and inventory.handle_cancel():
			return

		start_exit_to_menu()


func start_exit_to_menu() -> void:
	# Останавливаем управление игроком.
	if player:
		player.set_physics_process(false)

	# Запускаем анимацию fade out.
	if fade_anim:
		fade_anim.play("fade_out")


# Переход в меню после завершения анимации.
func _on_FadeLayer_AnimationPlayer_animation_finished(anim_name: String) -> void:
	if anim_name == "fade_out":
		get_tree().change_scene_to_file("res://UI/main menu/main menu.tscn")


func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	if anim_name == "fade_out":
		get_tree().change_scene_to_file("res://UI/main menu/main menu.tscn")


# Получаем информацию об изменении HP.
func _on_health_amount_changed(amount: int) -> void:
	notification.notify_hp_changed(amount)


# Получаем сигнал о смерти Кира.
func _on_player_died() -> void:
	notification.notify_death()
	day_manager.stop_day_cycle()

	# Ставим игру на паузу до показа экрана проигрыша.
	get_tree().paused = true
	game_over.show_screen()
