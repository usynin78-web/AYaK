extends Node2D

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

	# Временные тестовые предметы добавляются только в тестовую комнату.
	_add_inventory_test_items()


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


# Добавляет тестовые ресурсы разных габаритов в инвентарь тестовой комнаты.
# Проверка item_id не позволяет дублировать их при повторном открытии сцены.
func _add_inventory_test_items() -> void:
	var inventory := get_node_or_null("UI/Inventory")
	if inventory == null or not inventory.has_method("add_item"):
		return

	var test_items: Array[ItemData] = [
		preload("res://UI/invetory/item/test_item_1x1.tres"),
		preload("res://UI/invetory/item/test_item_2x1.tres"),
		preload("res://UI/invetory/item/test_item_3x1.tres"),
		preload("res://UI/invetory/item/test_item_2x2.tres")
	]

	for test_item in test_items:
		var already_added := false
		for slot in inventory.slots:
			if slot.item != null and slot.item.item_id == test_item.item_id:
				already_added = true
				break
		if not already_added:
			inventory.add_item(test_item)
