extends Button

# Сигнал перемещения предмета между ячейками.
signal item_dropped(from_index: int, to_index: int)
# Сигнал правого клика по предмету для открытия меню действий.
signal item_hovered(slot_index: int)

const DRAG_TYPE := "inventory_slot"
const DRAG_PREVIEW_SIZE := Vector2(160, 160)

var slot_index: int = -1
var item: ItemData = null
var item_count: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(250, 250)
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	custom_minimum_size = Vector2(250, 250)
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	focus_mode = Control.FOCUS_NONE
	# При наведении сообщаем инвентарю, какая ячейка выбрана.
	mouse_entered.connect(_on_mouse_entered)


func _on_mouse_entered() -> void:
	if item != null:
		item_hovered.emit(slot_index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate = Color.WHITE


func setup(index: int) -> void:
	slot_index = index


func set_item(new_item: ItemData, amount: int = 1) -> void:
	item = new_item
	item_count = amount
	_refresh_slot()


func _refresh_slot() -> void:
	if item == null:
		icon = null
		text = ""
		tooltip_text = ""
		return

	icon = item.icon
	text = str(item_count) if item.stackable and item_count > 1 else ""
	tooltip_text = item.item_name


func clear_slot() -> void:
	item = null
	item_count = 0
	_refresh_slot()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null:
		return null

	set_drag_preview(_create_drag_preview())
	modulate = Color(1.0, 1.0, 1.0, 0.45)

	return {
		"type": DRAG_TYPE,
		"from": slot_index
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return (
		data is Dictionary
		and data.get("type", "") == DRAG_TYPE
		and int(data.get("from", -1)) != slot_index
	)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	item_dropped.emit(int(data["from"]), slot_index)


func _create_drag_preview() -> Control:
	var preview := Control.new()
	var texture_rect := TextureRect.new()
	texture_rect.texture = item.icon
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_rect.modulate = Color(1.0, 1.0, 1.0, 0.85)
	texture_rect.size = DRAG_PREVIEW_SIZE
	texture_rect.position = -DRAG_PREVIEW_SIZE / 2.0
	preview.add_child(texture_rect)
	return preview
