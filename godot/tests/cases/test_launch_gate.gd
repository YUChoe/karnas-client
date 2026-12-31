extends TestCase

## 실행 인자 문지기. 시험용 값과 그 해시만 쓴다.

const SAMPLE := "test-only-value"


func test_맞는_인자만_참이다() -> void:
	var digest := SAMPLE.sha256_text()
	assert_true(LaunchGate.matches(PackedStringArray(["--profile=dev", SAMPLE]), digest))
	for args: Array in [[], [""], ["test-only-valu"], [SAMPLE + " "], [digest]]:
		assert_false(LaunchGate.matches(PackedStringArray(args), digest), str(args))


func test_시험용_값은_진짜_해시와_맞지_않는다() -> void:
	assert_eq(LaunchGate.DIGEST.length(), 64)
	assert_false(LaunchGate.matches(PackedStringArray([SAMPLE, "", LaunchGate.DIGEST])))
