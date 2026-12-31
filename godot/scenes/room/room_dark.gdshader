// 방 위에 곱하는 어둠 막. 빛은 화면 좌표의 납작한 타원이고 `RoomLight.strength` 와 같은 식이다.
shader_type canvas_item;
render_mode blend_mul, unshaded;

const int MAX_LIGHTS = 32;
uniform vec3 ambient = vec3(1.0);
uniform int count = 0;
// xy: 가운데(이 컨트롤 px), zw: 타원 반지름
uniform vec4 shape[MAX_LIGHTS];
// rgb: 색 x 세기
uniform vec4 colour[MAX_LIGHTS];
varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 light = ambient;
	for (int i = 0; i < count && i < MAX_LIGHTS; i++) {
		float d = length((at - shape[i].xy) / shape[i].zw);
		// 겹친 빛은 스크린 합성으로 더한다. 하얗게 뜨지 않고 불빛 색이 남는다
		light = 1.0 - (1.0 - light) * (1.0 - colour[i].rgb * (1.0 - smoothstep(0.35, 1.0, d)));
	}
	COLOR = vec4(min(light, vec3(1.0)), 1.0);
}
