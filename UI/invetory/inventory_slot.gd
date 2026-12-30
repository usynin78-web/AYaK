extends Button

# Сигнал перемещения предмета между ячейками: исходный слот предмета,
# ячейка под курсором и ячейка предмета, за которую его схватили.
signal item_dropped(from_index: int, to_index: int, grab_index: int)
# Сигнал наведения на предмет для открытия меню действий.
signal item_hovered(slot_index: int)
signal item_drag_started(slot_index: int)
signal item_double_clicked(origin_index: int)

const DRAG_TYPE := "inventory_slot"
const DRAG_PREVIEW_SIZE := Vector2(102, 102)
const ITEM_FONT = preload("res://font/Neucha forayak/Neucha-Regular.ttf")
const SLOT_DARK_TEXTURE := preload("res://UI/invetory/slot_dark.png")
const SLOT_LIGHT_TEXTURE := preload("res://UI/invetory/slot_light.png")
const SLOT_HIGHLIGHT_COLOR := Color("#7B5D41")

var slot_index: int = -1
var item: ItemData = null
var item_count: int = 0

# Небольшая случайная визуальная небрежность предмета.
# Она не меняет занятые ячейки и реальные координаты сетки.
var _item_visual_offset := Vector2.ZERO
var _item_visual_rotation := 0.0

# Резервная ячейка предмета, занимающего несколько ячеек: индекс его исходного слота
# и сам предмет. Сама резервная ячейка предмета не хранит (item остаётся null).
var reserved_by: int = -1
var reserved_item: ItemData = null

# Яркий прямоугольник предмета на несколько ячеек и рамка выделения / «призрака».
var _item_rect: Panel
var _item_label: Label
var _item_icon: TextureRect
var _frame: Panel


func _ready() -> void:
	custom_minimum_size = Vector2(160, 160)
	# GridContainer сам управляет геометрией детей и может сбрасывать их rotation.
	# Поэтому наклон применяем к отдельному визуальному контейнеру, а не к кнопке-слоту.
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	# Ячейки доступны для навигации стрелками/D-pad и активации кнопкой A.
	focus_mode = Control.FOCUS_ALL
	_apply_slot_style()
	# При наведении сообщаем инвентарю, какая ячейка выбрана.
	mouse_entered.connect(_on_mouse_entered)
	_create_overlays()
	# Визуальная рамка получает свой независимый наклон, не меняя hitbox слота.
	_item_rect.rotation = randf_range(-0.018, 0.018)


# Прозрачный фон и коричневая рамка. Наведение/фокус подсвечивают рамку.
func _apply_slot_style() -> void:
	# Чередуем два нарисованных варианта, чтобы сетка выглядела живее.
	# StyleBoxTexture отображает PNG как фон кнопки, сохраняя кликабельную область слота.
	var slot_texture: Texture2D = SLOT_DARK_TEXTURE if slot_index % 2 == 0 else SLOT_LIGHT_TEXTURE
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxTexture.new()
		style.texture = slot_texture
		style.draw_center = true
		style.texture_margin_left = 0.0
		style.texture_margin_top = 0.0
		style.texture_margin_right = 0.0
		style.texture_margin_bottom = 0.0
		if state in ["hover", "pressed", "focus"]:
			style.modulate_color = Color(1.12, 1.12, 1.12, 1.0)
		add_theme_stylebox_override(state, style)


# Дочерние узлы рисуются поверх соседних ячеек и не перехватывают мышь,
# поэтому клики по резервным ячейкам попадают в сами ячейки.
func _create_overlays() -> void:
	_item_rect = Panel.new()
	_item_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_rect.hide()
	add_child(_item_rect)

	_item_icon = TextureRect.new()
	_item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_icon.hide()
	_item_rect.add_child(_item_icon)

	_item_label = Label.new()
	_item_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_label.add_theme_font_override("font", ITEM_FONT)
	_item_label.add_theme_font_size_override("font_size", 26)
	_item_label.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	_item_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_item_rect.add_child(_item_label)

	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.hide()
	add_child(_frame)


func _gui_input(event: InputEvent) -> void:
	# Двойной левый клик по предмету или его резервной клетке запускает поворот.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
		and event.pressed and event.double_click:
		var origin := slot_index if item != null else reserved_by
		if origin >= 0:
			item_double_clicked.emit(origin)
			accept_event()

func _on_mouse_entered() -> void:
	# Резервная ячейка открывает меню предмета целиком, а не своё собственное.
	if item != null:
		item_hovered.emit(slot_index)
	elif reserved_by >= 0:
		item_hovered.emit(reserved_by)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate = Color.WHITE


func setup(index: int) -> void:
	slot_index = index


func set_item(new_item: ItemData, amount: int = 1) -> void:
	item = new_item
	item_count = amount
	reserved_by = -1
	reserved_item = null
	# Каждый предмет получает собственный небольшой сдвиг и наклон при размещении.
	# Случайность только визуальная: сетка по-прежнему хранит точные слоты.
	_item_visual_offset = Vector2(randf_range(-5.0, 5.0), randf_range(-4.0, 4.0))
	_item_visual_rotation = randf_range(-0.035, 0.035)
	_refresh_slot()


func clear_slot() -> void:
	item = null
	item_count = 0
	_refresh_slot()


# Эта ячейка занята другим предметом, который занимает несколько ячеек.
func reserve(origin_index: int, covering_item: ItemData) -> void:
	item = null
	item_count = 0
	reserved_by = origin_index
	reserved_item = covering_item
	_refresh_slot()


func release() -> void:
	reserved_by = -1
	reserved_item = null
	_refresh_slot()


# Пиксельный размер прямоугольника на cells ячеек. Считается из размера ячейки
# и расстояния между ячейками сетки, поэтому не зависит от того, была ли раскладка.
func span_for(cells: Vector2i) -> Vector2:
	var separation := Vector2(4, 4)
	var grid := get_parent() as GridContainer
	if grid != null:
		separation = Vector2(
			grid.get_theme_constant("h_separation"),
			grid.get_theme_constant("v_separation")
		)
	return Vector2(
		cells.x * custom_minimum_size.x + (cells.x - 1) * separation.x,
		cells.y * custom_minimum_size.y + (cells.y - 1) * separation.y
	)


# Показывает рамку размером в cells ячеек от этой ячейки (выделение предмета или «призрак»).
func show_frame(cells: Vector2i, color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = color
	style.set_border_width_all(4)
	style.set_corner_radius_all(8)
	_frame.add_theme_stylebox_override("panel", style)
	_frame.position = Vector2.ZERO
	_frame.size = span_for(cells)
	_frame.show()
	_update_z()


func hide_frame() -> void:
	if _frame != null:
		_frame.hide()
		_update_z()


# Ячейка с большим предметом или рамкой рисуется поверх соседних.
func _update_z() -> void:
	if _frame != null and _frame.visible:
		z_index = 3
	elif _item_rect != null and _item_rect.visible:
		z_index = 1
	else:
		z_index = 0


func _refresh_slot() -> void:
	if item == null:
		icon = null
		text = ""
		tooltip_text = reserved_item.item_name if reserved_item != null else ""
		_item_rect.hide()
		_update_z()
		return

	tooltip_text = item.item_name
	var cells := item.get_cells()
	if cells == Vector2i.ONE:
		# Обычный предмет 1×1 выглядит как раньше, но его иконка чуть наклонена и смещена.
		# Рисуем иконку отдельным дочерним элементом, чтобы наклонять её,
		# не вращая сам слот и не вмешиваясь в позиционирование GridContainer.
		icon = null
		text = str(item_count) if item.stackable and item_count > 1 else ""
		_item_rect.position = _item_visual_offset
		_item_rect.size = custom_minimum_size
		_item_rect.rotation = _item_visual_rotation
		_item_rect.modulate = Color.WHITE
		_item_rect.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_item_icon.texture = item.icon
		_item_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_item_icon.show()
		_item_label.hide()
		_item_rect.show()
	else:
		# Предмет на несколько ячеек — один яркий прямоугольник на всю его площадь.
		icon = null
		text = ""
		_item_icon.hide()
		_item_label.show()
		_item_rect.modulate = Color.WHITE
		_show_item_rect(cells)
	_update_z()


func _show_item_rect(cells: Vector2i) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = item.get_display_color()
	style.border_color = style.bg_color.darkened(0.45)
	style.set_border_width_all(4)
	style.set_corner_radius_all(8)
	_item_rect.add_theme_stylebox_override("panel", style)
	_item_rect.position = _item_visual_offset
	_item_rect.size = span_for(cells)
	_item_rect.rotation = _item_visual_rotation
	_item_rect.add_theme_stylebox_override("panel", style)
	var caption := "%s\n%d×%d" % [item.item_name, cells.x, cells.y]
	if item.stackable and item_count > 1:
		caption += "\n×%d" % item_count
	_item_label.text = caption
	_item_rect.show()


func _get_drag_data(at_position: Vector2) -> Variant:
	# Резервная ячейка тянет предмет-владельца целиком.
	var source := slot_index if item != null else reserved_by
	var source_item := item if item != null else reserved_item
	if source < 0 or source_item == null:
		return null

	item_drag_started.emit(source)

	# Каждый drag получает отдельный preview. Не сохраняем его в слоте и
	# не освобождаем вручную: Godot сам управляет жизненным циклом drag preview.
	var drag_preview: Control = _create_drag_preview(source_item, source, at_position)
	set_drag_preview(drag_preview)

	return {
		"type": DRAG_TYPE,
		"from": source,
		"grab": slot_index
	}


# Принимаем любую ячейку: допустимость размещения решает инвентарь.
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type", "") == DRAG_TYPE


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var from_index := int(data["from"])
	item_dropped.emit(from_index, slot_index, int(data.get("grab", from_index)))


func _create_drag_preview(source_item: ItemData, source: int, at_position: Vector2) -> Control:
	var preview := Control.new()
	# Preview должен иметь собственную ненулевую область, чтобы Godot корректно
	# рассчитывал его canvas-трансформацию во время перетаскивания.
	var cells := source_item.get_cells()
	preview.size = DRAG_PREVIEW_SIZE if cells == Vector2i.ONE else span_for(cells)

	# Отображаем предмет поверх остальных элементов.
	preview.z_index = 100
	preview.z_as_relative = false
	# Скрипт раскачки использует скорость мыши, не canvas-трансформации.
	preview.set_script(load("res://UI/invetory/item_visual.gd"))

	if cells == Vector2i.ONE and source_item.icon != null:
		var texture_rect := TextureRect.new()
		texture_rect.texture = source_item.icon
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_rect.modulate = Color(1.0, 1.0, 1.0, 0.85)
		texture_rect.size = DRAG_PREVIEW_SIZE
		texture_rect.position = -DRAG_PREVIEW_SIZE / 2.0
		preview.add_child(texture_rect)
		return preview

	# Прямоугольник предмета привязан к курсору так, чтобы схваченная ячейка оставалась под ним.
	var rect := ColorRect.new()
	rect.color = source_item.get_display_color()
	rect.color.a = 0.85
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = span_for(cells)
	rect.position = -(_grab_offset_in_pixels(source) + at_position)
	preview.add_child(rect)
	return preview


# Смещение этой ячейки от исходного слота предмета в пикселях.
func _grab_offset_in_pixels(source: int) -> Vector2:
	var grid := get_parent() as GridContainer
	if grid == null or grid.columns <= 0:
		return Vector2.ZERO
	var columns := grid.columns
	var delta := Vector2(
		slot_index % columns - source % columns,
		floori(slot_index / float(columns)) - floori(source / float(columns))
	)
	var separation := Vector2(
		grid.get_theme_constant("h_separation"),
		grid.get_theme_constant("v_separation")
	)
	return delta * (custom_minimum_size + separation)
