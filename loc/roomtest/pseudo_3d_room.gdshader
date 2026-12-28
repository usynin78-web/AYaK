shader_type canvas_item;

// Псевдо-3D для нарисованного фона комнаты: фон чуть «поворачивается» вслед за игроком.
// Нижняя часть кадра считается ближней к камере, верхняя (дальняя стена) — удалённой.

// Точка схода в UV фона: сдвигается вслед за игроком по горизонтали.
uniform vec2 vanishing_point = vec2(0.5, 0.3);
// Насколько ближняя часть увеличивается относительно дальней (0 = плоский фон).
uniform float depth_strength : hint_range(0.0, 1.0) = 0.0;
// Параллакс: ближняя часть смещается сильнее дальней.
uniform vec2 view_shift = vec2(0.0);

void fragment() {
	float depth = UV.y - vanishing_point.y;
	float k = max(1.0 + depth_strength * depth, 0.2);
	vec2 uv = vanishing_point + (UV - vanishing_point) / k;
	uv += view_shift * UV.y;
	COLOR = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));
}
