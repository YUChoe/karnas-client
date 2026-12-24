shader_type canvas_item;

// 노란 잡음 점 전체를 한 번에 그린다. 점마다 가로 비율, 세로 비율, 폭 비율, 불투명도가
// 인스턴스 사용자 값으로 들어오고(TitleTimeline.speck_buffer), 위치는 여기서
// 중심과 범위로 정한다. 범위는 프레임마다 로고 쪽으로 좁아진다.

uniform vec4 speck_color : source_color = vec4(1.0, 1.0, 0.0, 1.0);
uniform vec2 centre = vec2(640.0, 360.0);
uniform vec2 extent = vec2(640.0, 360.0);

varying float speck_alpha;

void vertex() {
	vec4 d = INSTANCE_CUSTOM;
	vec2 size = vec2(3.0 + d.z * 20.0, 3.0);
	vec2 top_left = centre + (d.xy * 2.0 - 1.0) * extent;
	// 사각형 메시는 -0.5~0.5 이다. 왼쪽 위 모서리 기준으로 옮긴다.
	VERTEX = top_left + (VERTEX + vec2(0.5)) * size;
	speck_alpha = d.w;
}

void fragment() {
	COLOR = vec4(speck_color.rgb, speck_alpha);
}
