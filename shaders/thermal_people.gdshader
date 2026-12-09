shader_type canvas_item;
// 열화상 모드의 사람 그림 (2026-12-09 사용자: 열화상에서도 지금 대원 그림으로).
// 층 그림 전체에 씌우되, 그리기 색(modulate)이 표식(r = 1, b = 1, g < 0.5)인 그림만 바꾼다:
// 그림의 밝기를 열화상 팔레트 위치로 옮긴다 — g × 2 = 몸의 기준 열(0~1), 밝은 곳일수록 조금 더 뜨겁게(모양이 읽히게).
// 그 밖의 그리기(바닥 온도 색·벽·글)는 그대로.
uniform sampler2D palette : filter_linear, repeat_disable;
uniform float detail = 0.4;

varying vec4 marker;

void vertex() {
	marker = COLOR;
}

void fragment() {
	if (marker.r > 0.99 && marker.b > 0.99 && marker.g < 0.5) {
		vec4 t = texture(TEXTURE, UV);
		float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
		float heat = clamp(marker.g * 2.0 + (lum - 0.5) * detail, 0.0, 1.0);
		COLOR = vec4(texture(palette, vec2(heat, 0.5)).rgb, t.a * marker.a);
	}
}
