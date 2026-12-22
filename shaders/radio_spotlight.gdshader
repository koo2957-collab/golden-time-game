shader_type canvas_item;
// 무전 장면 뒤 화면 어둡게 + 무전한 분대 둘레만 밝게 (2026-12-22 사용자: 무전할 때 어디 있는지 잘 안 보인다)
// hole_uv = 밝힐 곳 (사각형 안 0~1), hole_px = 반지름(px), rect_px = 사각형 크기(px), on = 0이면 구멍 없음
uniform vec2 hole_uv = vec2(0.5, 0.5);
uniform float hole_px = 120.0;
uniform vec2 rect_px = vec2(1920.0, 1080.0);
uniform float on = 0.0;
uniform float feather_px = 60.0;
void fragment() {
	vec2 d = (UV - hole_uv) * rect_px;
	float r = length(d);
	float lit = 1.0 - smoothstep(hole_px, hole_px + feather_px, r);
	COLOR = vec4(COLOR.rgb, COLOR.a * (1.0 - lit * on));
}
