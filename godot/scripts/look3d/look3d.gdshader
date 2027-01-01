// 외형 2단계 3D 인물 색(design 5.2). 텍스처 밝기에 팔레트 색을 곱한다. 텍스처 평균 밝기(lum_mid)가
// 팔레트 색 그대로 나온다. 마스크가 있으면 채널마다 색(기본 R 피부, G 머리, B 부위 색, A 고정 색)이고 나머지는 base_colour.
// 몸 메시는 옷이 덮는 뼈(hide0~2 비트, 가장 큰 가중치의 뼈)에 붙은 점을 버려 피부가 옷 밖으로 비치지 않게 한다.
// grow(m)는 모든 점을 밖으로 민다(얼굴 초상에서 짧은 머리와 옷깃이 살갗에 파묻히지 않게).
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : hint_default_transparent, filter_linear_mipmap;
uniform bool use_mask = false;
// 색과 다시 칠하는 정도(알파, 0 이면 텍스처 그대로)
uniform vec4 base_colour : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 mask_r : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 mask_g : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 mask_b : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 mask_a : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float lum_mid = 0.5;
uniform uint hide0 = 0u;
uniform uint hide1 = 0u;
uniform uint hide2 = 0u;
uniform float grow = 0.0;

varying float v_hide;

void vertex() {
	uint idx = BONE_INDICES.x;
	float w = BONE_WEIGHTS.x;
	if (BONE_WEIGHTS.y > w) { w = BONE_WEIGHTS.y; idx = BONE_INDICES.y; }
	if (BONE_WEIGHTS.z > w) { w = BONE_WEIGHTS.z; idx = BONE_INDICES.z; }
	if (BONE_WEIGHTS.w > w) { idx = BONE_INDICES.w; }
	uint word = idx / 32u;
	uint mask = word == 0u ? hide0 : (word == 1u ? hide1 : hide2);
	v_hide = (mask & (1u << (idx % 32u))) != 0u ? 1.0 : 0.0;
	VERTEX += NORMAL * grow;
}

vec3 tinted(vec4 colour, vec3 c, float k) {
	return mix(c, colour.rgb * k, colour.a);
}

void fragment() {
	if (v_hide > 0.5) {
		discard;
	}
	vec3 c = texture(albedo_tex, UV).rgb;
	float k = clamp(dot(c, vec3(0.299, 0.587, 0.114)) / max(lum_mid, 0.05), 0.0, 1.7);
	vec3 col = tinted(base_colour, c, k);
	if (use_mask) {
		vec4 m = texture(mask_tex, UV);
		float rest = clamp(1.0 - (m.r + m.g + m.b + m.a), 0.0, 1.0);
		col = tinted(mask_r, c, k) * m.r + tinted(mask_g, c, k) * m.g + tinted(mask_b, c, k) * m.b
			+ tinted(mask_a, c, k) * m.a + col * rest;
	}
	ALBEDO = col;
}
