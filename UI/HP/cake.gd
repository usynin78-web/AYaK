extends Area2D

@onready var feer_marker: Marker2D = $"../Marker2D"

# Уникальный ID торта, чтобы сохранять факт его использования.
var unique_id := ""

# Сколько здоровья и мотивации восстанавливает торт.
@export var heal_amount: int = 25
@export var motivation_heal_amount: int = 15

# Удалять торт из мира после съедения или подбора.
@export var destroy_after_heal: bool = true

# Предмет для инвентаря.
@export var item_data: ItemData = preload("res://UI/invetory/item/cake_item.tres")

# Игрок, который сейчас находится рядом с тортом.
var player: CharacterBody2D = null
var player_inside := false
var _is_used := false
# Меню действий открывается ПКМ по торту рядом с игроком.
var action_menu_open := false

# Подсказки действий создаются кодом, чтобы не требовать ручной настройки узлов.
var prompt_layer: CanvasLayer
var eat_prompt: Control
var pickup_prompt: Control


func _ready() -> void:
	unique_id = str(_get_pickup_root().get_path())

	# Выброшенные торты не должны наследовать отметку удаления обычного объекта.
	if not _get_pickup_root().is_in_group("dropped_cake"):
		if CheckpointManager.removed_objects.has(unique_id):
			_get_pickup_root().queue_free()
			return

	_create_prompts()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	input_event.connect(_on_cake_input_event)


func _process(_delta: float) -> void:
	z_index = int(feer_marker.global_position.y)

	if not player_inside or not is_instance_valid(player):
		return

	# Подсказки располагаются рядом с игроком, одна под другой.
	var world_pos: Vector2 = player.global_position + Vector2(0, -150)
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
	eat_prompt.position = screen_pos + Vector2(-100, -40)
	pickup_prompt.position = screen_pos + Vector2(-100, 40)

	var hp: Node = _find_health_component(player)
	# Явно указываем bool, чтобы Godot не пытался вывести тип из выражения.
	var can_eat: bool = hp != null and hp.current_health < hp.max_health
	eat_prompt.visible = can_eat
	pickup_prompt.visible = true

	# Пока открыт инвентарь, A/X/Y управляют им и не должны действовать на торт в мире.
	if _is_inventory_open():
		return

	# Подсказки и действия доступны сразу при нахождении рядом с тортом.
	# E — съесть, Q — подобрать. ПКМ больше не блокирует взаимодействие.
	if can_eat and Input.is_action_just_pressed("interact"):
		_eat_cake(player)
	elif Input.is_action_just_pressed("pickup_item"):
		_pick_up_to_inventory()


func _is_inventory_open() -> bool:
	var inventory := get_tree().get_first_node_in_group("inventory") as Control
	return inventory != null and inventory.visible


# ПКМ по торту открывает меню действий, если игрок находится рядом.
func _on_cake_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if player_inside and not _is_used:
			action_menu_open = not action_menu_open
			get_viewport().set_input_as_handled()


func _on_body_entered(body: Node2D) -> void:
	if _is_used or not body.is_in_group("player"):
		return

	player = body as CharacterBody2D
	player_inside = player != null
	if player_inside:
		pickup_prompt.visible = true
		var hp: Node = _find_health_component(player)
		eat_prompt.visible = hp != null and hp.current_health < hp.max_health


func _on_body_exited(body: Node2D) -> void:
	if body == player:
		player_inside = false
		player = null
		action_menu_open = false
		eat_prompt.visible = false
		pickup_prompt.visible = false


# Съедает торт и восстанавливает показатели персонажа.
func _eat_cake(body: Node2D) -> void:
	var health_component: Node = _find_health_component(body)
	var motivation_component: Node = _find_motivation_component(body)

	# По условию действие доступно только при неполном HP.
	if health_component == null or health_component.current_health >= health_component.max_health:
		return

	var health_before: int = health_component.current_health
	health_component.heal(heal_amount)

	if motivation_component != null:
		motivation_component.change_motivation(motivation_heal_amount)

	print("Кир восстановил ", health_component.current_health - health_before, " HP")

	if destroy_after_heal:
		_remove_cake()


# Подбирает торт в инвентарь по Q.
func _pick_up_to_inventory() -> void:
	var inventory := get_tree().get_first_node_in_group("inventory")
	if inventory == null or item_data == null:
		return

	# Если инвентарь полон, торт остаётся в мире.
	if not inventory.add_item(item_data):
		print("Инвентарь полон, торт остался на месте")
		return

	print("Торт добавлен в инвентарь")
	_remove_cake()


# Сохраняет факт использования и удаляет торт из сцены.
func _remove_cake() -> void:
	_is_used = true

	# Выброшенный торт удаляем из списка предметов мира, но не записываем
	# общий путь сцены в removed_objects: иначе новый выброшенный торт пропадёт.
	if _get_pickup_root().is_in_group("dropped_cake"):
		CheckpointManager.unregister_dropped_cake(_get_pickup_root().global_position)
	else:
		CheckpointManager.removed_objects[unique_id] = true

	_get_pickup_root().queue_free()


# Создаёт экранные подсказки в стиле чекпоинта.
func _create_prompts() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.name = "ActionPrompts"
	add_child(prompt_layer)

	eat_prompt = _create_prompt(
		preload("res://Gameplay object button/Ebutton.svg"),
		"Съесть"
	)
	pickup_prompt = _create_prompt(
		preload("res://Gameplay object button/Qbutton.svg"),
		"Взять"
	)

	prompt_layer.add_child(eat_prompt)
	prompt_layer.add_child(pickup_prompt)
	eat_prompt.visible = false
	pickup_prompt.visible = false


func _create_prompt(icon_texture: Texture2D, action_text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := TextureRect.new()
	icon.texture = icon_texture
	icon.custom_minimum_size = Vector2(70, 70)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	var label := Label.new()
	label.text = tr(action_text)
	label.add_theme_font_override(
		"font",
		preload("res://font/Neucha forayak/Neucha-Regular.ttf")
	)
	label.add_theme_font_size_override("font_size", 48)
	row.add_child(label)

	return row


# Поиск компонента здоровья игрока.
func _find_health_component(body: Node2D) -> Node:
	var component := body.get_node_or_null("HealthComponent")
	if component != null:
		return component

	for child in body.get_children():
		if child.is_in_group("hp") and child.has_method("heal"):
			return child

	return null


# Поиск компонента мотивации игрока.
func _find_motivation_component(body: Node2D) -> Node:
	var component := body.get_node_or_null("MotivationComponent")
	if component != null:
		return component

	for child in body.get_children():
		if child.has_method("change_motivation"):
			return child

	return null


func _get_pickup_root() -> Node:
	if get_parent() != null:
		return get_parent()
	return self
