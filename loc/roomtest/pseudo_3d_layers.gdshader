shader_type canvas_item;

// Общий «сдвиг по глубине» для всех слоёв комнаты. Одна и та же функция применяется
// к каждому слою, поэтому на стыках пола, потолка и стен нет разрывов.
// Все координаты — в UV слоя (0..1 по всей картинке 2560x1783).

// Точка схода: центр задней стены.
uniform vec2 vanishing_point = vec2(0.4986, 0.4212);
// Внутренний прямоугольник (границы задней стены): left, top, right, bottom.
uniform vec4 inner_rect = vec4(0.2730, 0.2619, 0.7239, 0.5799);
// Глубина на краю кадра (доля от глубины задней стены): там сдвиг почти нулевой.
uniform float edge_depth : hint_range(0.0, 0.9) = 0.36;
// Сдвиг задней стены в UV. Ближние части сдвигаются меньше, край кадра неподвижен.
uniform vec2 shift = vec2(0.0);

// 1.0 — задняя стена; меньше — ближе к камере (пол, потолок, боковые стены).
float depth_ratio(vec2 p) {
	vec2 d = p - vanishing_point;
	float tx = 100000.0;
	float ty = 100000.0;
	if (abs(d.x) > 0.00001) {
		tx = ((d.x > 0.0 ? inner_rect.z : inner_rect.x) - vanishing_point.x) / d.x;
	}
	if (abs(d.y) > 0.00001) {
		ty = ((d.y > 0.0 ? inner_rect.w : inner_rect.y) - vanishing_point.y) / d.y;
	}
	return clamp(min(tx, ty), 0.0, 1.0);
}

void fragment() {
	float q = depth_ratio(UV);
	float weight = clamp((q - edge_depth) / (1.0 - edge_depth), 0.0, 1.0);
	COLOR = texture(TEXTURE, UV - shift * weight);
}
