extends Node

var settings_list: VBoxContainer

var fps_limits: Array[int] = [30, 60, 120, 144, 0]
var current_fps_index: int = 1


func setup(list: VBoxContainer) -> void:
	settings_list = list
	# Находим индекс ограничения, которое было загружено из CFG.
	var saved_index := fps_limits.find(SettingsManager.fps_limit)
	if saved_index >= 0:
		current_fps_index = saved_index
	else:
		current_fps_index = fps_limits.find(60)


func show_settings() -> void:
	_clear_settings()

	var fps_button := _add_setting(tr("Отображение FPS"), _get_fps_visibility_name())
	fps_button.pressed.connect(func(): _toggle_fps_visibility(fps_button))

	var limit_button := _add_setting(tr("Ограничение FPS"), _get_fps_limit_name())
	limit_button.pressed.connect(func(): _toggle_fps_limit(limit_button))

	# Переключатель псевдо-3D: сохраняет выбор и уведомляет контроллер комнаты.
	var pseudo_3d_button := _add_setting(tr("Псевдо-3D комнаты"), _get_pseudo_3d_name())
	pseudo_3d_button.pressed.connect(func(): _toggle_pseudo_3d(pseudo_3d_button))


# Безопасно очищает контейнер.
func _clear_settings() -> void:
	for child in settings_list.get_children():
		settings_list.remove_child(child)
		child.queue_free()


func _add_setting(label_text: String, button_text: String) -> Button:
	var label := Label.new()
	label.text = label_text

	var button := Button.new()
	button.text = button_text

	settings_list.add_child(label)
	settings_list.add_child(button)

	return button


func _toggle_fps_visibility(button: Button) -> void:
	SettingsManager.set_show_fps(not SettingsManager.show_fps)
	button.text = _get_fps_visibility_name()


func _get_fps_visibility_name() -> String:
	return tr("Вкл.") if SettingsManager.show_fps else tr("Выкл.")


func _toggle_fps_limit(button: Button) -> void:
	current_fps_index = (current_fps_index + 1) % fps_limits.size()
	SettingsManager.set_fps_limit(fps_limits[current_fps_index])
	button.text = _get_fps_limit_name()


func _get_fps_limit_name() -> String:
	var limit: int = SettingsManager.fps_limit
	return tr("Без ограничений") if limit == 0 else str(limit)


# Переключает псевдо-3D и обновляет подпись кнопки.
func _toggle_pseudo_3d(button: Button) -> void:
	SettingsManager.set_pseudo_3d(not SettingsManager.pseudo_3d)
	button.text = _get_pseudo_3d_name()


# Показывает текущее состояние эффекта.
func _get_pseudo_3d_name() -> String:
	return tr("Вкл.") if SettingsManager.pseudo_3d else tr("Выкл.")
