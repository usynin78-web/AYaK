extends Area2D
class_name WorldInventoryItem

# Данные предмета: иконка, характеристики и назначенное поведение.
@export var item_data: ItemData
# Исходный путь ItemData для сохранения выброшенного предмета.
@export var item_resource_path: String = ""
# Выброшенный предмет удаляется из списка выброшенных, но не из сюжетных объектов.
@export var is_dropped_inventory_item: bool = true
# Постоянный ID сюжетного объекта, не зависящий от NodePath сцены.
@export var persistent_world_id: String = ""

var player: Node2D
var player_inside := false
var unique_id := ""
var prompt_layer: CanvasLayer
var pickup_prompt: Control
var use_prompt: Control


func _ready() -> void:
	add_to_group("world_inventory_item")
	unique_id = persistent_world_id if not persistent_world_id.is_empty() else str(get_path())

	# Не восстанавливаем сюжетный предмет, если он уже был подобран или использован.
	# Удаляем весь объект сцены (тело, спрайт, коллизию), а не только эту область:
	# иначе торт остаётся виден и непроходим, но подобрать его уже нельзя.
	if not _is_dropped() and CheckpointManager.removed_objects.has(unique_id):
		_get_world_root().queue_free()
		return

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_create_prompts()
	_update_icon()


func _process(_delta: float) -> void:
	if not player_inside or not is_instance_valid(player):
		return

	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * (player.global_position + Vector2(0, -130))
	pickup_prompt.position = screen_pos + Vector2(-90, 30)
	pickup_prompt.visible = true

	# E использует поведение предмета, если оно назначено в ItemData.
	if use_prompt != null:
		use_prompt.position = screen_pos + Vector2(-90, -50)
		use_prompt.visible = item_data != null and item_data.behavior != null

	# Пока открыт инвентарь, взаимодействие с предметом мира не срабатывает.
	if _is_inventory_open():
		return

	if Input.is_action_just_pressed("interact"):
		_use_world_item()
	elif Input.is_action_just_pressed("pickup_item"):
		_pick_up()


# Показывает иконку ItemData как мировой спрайт, если сцена не задала свою графику.
func _update_icon() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite != null and item_data != null and sprite.texture == null:
		sprite.texture = item_data.icon


func _is_inventory_open() -> bool:
	var inventory := get_tree().get_first_node_in_group("inventory") as Control
	return inventory != null and inventory.visible


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player = body
		player_inside = true
		pickup_prompt.visible = true
		if use_prompt != null:
			use_prompt.visible = item_data != null and item_data.behavior != null


func _on_body_exited(body: Node2D) -> void:
	if body == player:
		player = null
		player_inside = false
		pickup_prompt.visible = false
		if use_prompt != null:
			use_prompt.visible = false


# Вызывает эффект ItemBehavior. Объект исчезает только после успешного применения.
func _use_world_item() -> void:
	if item_data == null or item_data.behavior == null or not is_instance_valid(player):
		return
	if item_data.behavior.use_item(player, item_data):
		_remove_from_world()


# Подбор универсален: Inventory получает ItemData и сам решает, есть ли место.
func _pick_up() -> void:
	var inventory := get_tree().get_first_node_in_group("inventory")
	if inventory == null or item_data == null or not inventory.has_method("add_item"):
		return
	if not inventory.add_item(item_data):
		return
	_remove_from_world()


# Корневой узел объекта: для торта из cake.tscn это StaticBody2D вокруг Area2D,
# для отдельной сцены world_inventory_item.tscn — сам предмет.
# Корень сцены уровня сюда не попадает, чтобы случайно не удалить всю локацию.
func _get_world_root() -> Node:
	if owner != null and owner != get_tree().current_scene:
		return owner
	return self


# Выброшенный предмет: помечен флагом или лежит в корне с группой dropped_cake
# (так восстанавливаются торты из старых сохранений).
func _is_dropped() -> bool:
	return is_dropped_inventory_item or _get_world_root().is_in_group("dropped_cake")


# Убирает предмет из мира. Исходный сюжетный предмет записывается в removed_objects,
# выброшенный — убирается из списка выброшенных предметов.
func _remove_from_world() -> void:
	var world_root := _get_world_root()
	if _is_dropped():
		var resource_path := item_resource_path if not item_resource_path.is_empty() else item_data.resource_path
		CheckpointManager.unregister_dropped_item(resource_path, global_position)
		# Старые выброшенные торты хранятся по позиции корня cake.tscn.
		if world_root is Node2D:
			CheckpointManager.unregister_dropped_cake((world_root as Node2D).global_position)
	else:
		CheckpointManager.save_removed_object(unique_id)
	world_root.queue_free()


# Создаёт экранные подсказки взаимодействия.
func _create_prompts() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.name = "ActionPrompts"
	add_child(prompt_layer)

	use_prompt = _create_prompt(preload("res://Gameplay object button/Ebutton.svg"), "Использовать", 70, 48)
	pickup_prompt = _create_prompt(preload("res://Gameplay object button/Qbutton.svg"), "Взять", 60, 42)
	prompt_layer.add_child(use_prompt)
	prompt_layer.add_child(pickup_prompt)
	use_prompt.hide()
	pickup_prompt.hide()


func _create_prompt(icon_texture: Texture2D, action_text: String, icon_size: float, font_size: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = icon_texture
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var label := Label.new()
	label.text = tr(action_text)
	label.add_theme_font_override("font", preload("res://font/Neucha forayak/Neucha-Regular.ttf"))
	label.add_theme_font_size_override("font_size", font_size)
	row.add_child(label)
	return row
