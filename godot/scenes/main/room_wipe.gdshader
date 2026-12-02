shader_type canvas_item;

// 방 전환 와이프. 영역을 격자로 나눠 좌상 칸부터 우하 칸으로 대각선 순서대로
// 칸마다 가로축으로 뒤집는다. 진행도 계산은 RoomWipeTimeline 과 같은 식이다.
// Compatibility 렌더러에서도 도는 기능만 쓴다.

uniform vec2 grid = vec2(12.0, 6.0);
uniform float cover = 0.0;
uniform float reveal = 1.0;
// 칸 하나가 뒤집히는 데 쓰는 몫(물결 전체 대비). 작을수록 물결이 날카롭다
uniform float flip_span = 0.45;
uniform vec4 tile_color : source_color = vec4(0.129, 0.11, 0.09, 1.0);
// 뒤집히는 동안 칸 윤곽. 칸 색이 바탕과 같아 빈 자리에서도 사각형이 보이게 한다.
// 테마의 테두리색(theme.tres 5c4a33)
uniform vec4 edge_color : source_color = vec4(0.361, 0.29, 0.2, 1.0);

float wave(float progress, float order) {
	float t = clamp((progress - order * (1.0 - flip_span)) / flip_span, 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

void fragment() {
	vec2 scaled = UV * grid;
	vec2 cell = min(floor(scaled), grid - 1.0);
	vec2 local = scaled - cell;
	float order = (cell.x + cell.y) / max(grid.x + grid.y - 2.0, 1.0);
	// 칸의 세로 높이(0~1). 뒤집힌 판의 cos 로 본다
	float h = max(wave(cover, order), 1.0 - wave(reveal, order));
	float dy = abs(local.y - 0.5) * 2.0;
	float dx = abs(local.x - 0.5) * 2.0;
	float inside = float(dy < h);
	// 윤곽 두께는 화면 픽셀 기준 약 1.5px
	vec2 px = fwidth(local) * 3.0;
	float rim = max(float(dy > h - px.y), float(dx > 1.0 - px.x));
	// 다 펴진 칸과 접힌 칸에는 윤곽을 그리지 않는다. 덮인 채 기다리는 동안 격자가 남지 않는다
	rim *= 1.0 - abs(h * 2.0 - 1.0);
	// 비스듬할수록 어둡게 해 뒤집히는 느낌을 준다
	vec3 face = tile_color.rgb * mix(0.55, 1.0, h);
	COLOR = vec4(mix(face, edge_color.rgb, rim), tile_color.a * inside);
}
