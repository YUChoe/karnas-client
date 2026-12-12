"""머리 변형 10 과 수염 자르기 6(스크립트 변형, 보고서 5.2). 무료 판 머리를 줄이고 기본 도형을 붙인다.

머리는 체형마다 따로 만든다(그 체형의 두피에 맞춘다). 수염은 남 얼굴에 맞춰 하나로 쓴다.
"""

import math

from lib import ops, shapes
from lib.parts import HAIR, UBC, load

SEX = {"m": "Male", "f": "Female"}
BODY_MESH = {"m": "SuperHero_Male", "f": "Superhero_Female"}
CAP = {"m": "Hair_Buzzed", "f": "Hair_BuzzedFemale"}
BUDGET_BASE = 420
# 묶은 머리에 덧붙인 도형 몫(묶은 머리의 바탕은 360)
EXTRA_BUDGET = 520


def _hair(ctx, name):
    return load(ctx, HAIR + name + ".gltf", [name])[0]


def _body(ctx, sex):
    return load(ctx, UBC + f"Superhero_{SEX[sex]}_FullBody.gltf", [BODY_MESH[sex]])[0]


def _frame(ctx, sex):
    cap = _hair(ctx, CAP[sex])
    frame = shapes.HeadFrame(cap)
    ops.remove([cap])
    return frame


def _short(ctx, sex, factor, budget=BUDGET_BASE):
    """SimpleParted 를 두피 쪽으로 factor 만큼 줄인 머리와 (몸, 겉면, 머리 틀)."""
    body = _body(ctx, sex)
    tree = shapes.surface(body)
    base = _hair(ctx, "Hair_SimpleParted")
    shapes.shrink_to(base, tree, factor)
    ops.decimate(base, budget)
    return base, body, tree, _frame(ctx, sex)


def _done(base, extra, body, reduce=True):
    """덧붙인 도형을 몸 겉면 밖으로 맞추고 합친다. reduce: 도형 삼각형을 몫으로 줄인다.

    땋음(겹친 작은 타원체 여럿)은 줄이면 같은 비용의 모서리가 많아 실행마다 결과가 달라지므로
    처음부터 낮은 다각형으로 만들고 줄이지 않는다.
    """
    if extra is not None:
        ops.fit_outside(extra, body, margin=0.006)
        if reduce:
            ops.decimate(extra, EXTRA_BUDGET)
        base = shapes.join_to(base, extra)
    ops.remove([body])
    return [base]


def crop(ctx, sex):
    base, body, _, _ = _short(ctx, sex, 0.35)
    return _done(base, None, body)


def side_part(ctx, sex):
    """옆 가르마: SimpleParted 를 좌우로 뒤집어 가르마를 반대쪽에 두고 높이를 줄여 납작하게."""
    body = _body(ctx, sex)
    tree = shapes.surface(body)
    base = _hair(ctx, "Hair_SimpleParted")
    shapes.mirror_x(base)
    shapes.shrink_to(base, tree, 0.6)
    ops.decimate(base, BUDGET_BASE)
    return _done(base, None, body)


def swept(ctx, sex):
    """넘긴 머리: 앞머리를 뒤로 눕히고 두피에 붙인다."""
    body = _body(ctx, sex)
    tree = shapes.surface(body)
    base = _hair(ctx, "Hair_SimpleParted")
    frame = _frame(ctx, sex)
    front = frame.center.y - frame.radius.y

    def angle(co):
        t = max(0.0, min(1.0, (frame.center.y - co.y) / (frame.center.y - front)))
        return -0.55 * t

    shapes.rotate_region(base, frame.at(0, 0.3, -0.4), "X", angle)
    shapes.shrink_to(base, tree, 0.7)
    ops.decimate(base, BUDGET_BASE)
    return _done(base, None, body)


def _tied(ctx, sex, add, reduce=True, base_budget=360):
    """묶은 머리: 짧게 줄인 머리에 add(Builder, 머리 틀, 겉면) 가 붙인 도형."""
    base, body, tree, frame = _short(ctx, sex, 0.35, base_budget)
    b = shapes.Builder()
    add(b, frame, tree)
    extra = b.finish("extra", base)
    return _done(base, extra, body, reduce)


def _band(b, center, r, axis_rot=(0, 0, 0)):
    b.ellipsoid(center, (r, r, r * 0.35), axis_rot, (10, 4))


def tail(ctx, sex):
    def add(b, f, tree):
        path = [f.at(0, 0.95, 0.30), f.at(0, 1.30, 0.05), f.at(0, 1.45, -0.55), f.at(0, 1.40, -1.30),
                f.at(0, 1.30, -2.10), f.at(0, 1.20, -2.80)]
        b.tube(path, [0.030, 0.034, 0.030, 0.024, 0.017, 0.007])
        _band(b, f.at(0, 1.05, 0.25), 0.024, (math.radians(70), 0, 0))
    return _tied(ctx, sex, add)


def low_tail(ctx, sex):
    def add(b, f, tree):
        path = [f.at(0, 0.85, -0.75), f.at(0, 1.00, -1.35), f.at(0, 1.05, -2.10), f.at(0, 1.00, -2.90),
                f.at(0, 0.95, -3.50)]
        b.tube(path, [0.024, 0.024, 0.020, 0.014, 0.005])
        _band(b, f.at(0, 0.92, -0.95), 0.022, (math.radians(15), 0, 0))
    return _tied(ctx, sex, add)


def bun(ctx, sex):
    def add(b, f, tree):
        b.ellipsoid(f.at(0, 0.55, 0.80), (0.045, 0.042, 0.038), (math.radians(-30), 0, 0), (12, 8))
    return _tied(ctx, sex, add)


def top_knot(ctx, sex):
    def add(b, f, tree):
        b.ellipsoid(f.at(0, 0.05, 1.20), (0.028, 0.028, 0.032), (0, 0, 0), (10, 6))
        _band(b, f.at(0, 0.03, 0.98), 0.020)
    return _tied(ctx, sex, add)


def _side_braid(f, side):
    return [f.at(0.75 * side, 0.55, -0.35), f.at(1.05 * side, 0.30, -1.40), f.at(1.25 * side, -0.35, -2.70),
            f.at(1.20 * side, -0.75, -3.80)]


def braid(ctx, sex):
    def add(b, f, tree):
        b.braid(_side_braid(f, 1), 0.021, 0.6)
    return _tied(ctx, sex, add, reduce=False)


def twin_braids(ctx, sex):
    def add(b, f, tree):
        for side in (1, -1):
            b.braid(_side_braid(f, side), 0.020, 0.6)
    return _tied(ctx, sex, add, reduce=False)


def crown_braid(ctx, sex):
    def add(b, f, tree):
        loop = []
        for k in range(41):
            t = 2 * math.pi * k / 40
            loop.append(f.at(0.85 * math.cos(t), 0.85 * math.sin(t), 0.30 - 0.20 * math.sin(t)))
        # 두피 겉면에 붙인다(짧게 줄인 머리 바로 위)
        b.braid(shapes.on_surface(tree, loop, 0.014), 0.016, 1.0, closed=True)
    return _tied(ctx, sex, add, reduce=False, base_budget=300)


HAIR_VARIANTS = {
    "hair_crop": crop, "hair_side_part": side_part, "hair_swept": swept, "hair_tail": tail,
    "hair_low_tail": low_tail, "hair_bun": bun, "hair_top_knot": top_knot, "hair_braid": braid,
    "hair_twin_braids": twin_braids, "hair_crown_braid": crown_braid,
}


# 수염: Hair_Beard(남 얼굴, rig 자세) 구역. 입 틈은 z 1.583~1.601, 콧수염 1.601~1.615, 턱 끝 1.518
MOUTH = 1.592


def _beard(ctx):
    beard = _hair(ctx, "Hair_Beard")
    body = _body(ctx, "m")
    return beard, body, shapes.surface(body)


def _beard_done(beard, body, budget=300):
    ops.remove([body])
    ops.decimate(beard, budget)
    return [beard]


def stubble(ctx):
    """까칠한 수염: 수염 전체를 얼굴에 거의 붙인다."""
    beard, body, tree = _beard(ctx)
    shapes.shrink_to(beard, tree, 0.12, 0.0012)
    return _beard_done(beard, body)


def moustache(ctx):
    beard, body, _ = _beard(ctx)
    shapes.keep_faces(beard, lambda c: c.z > MOUTH + 0.006 and c.z < 1.625 and abs(c.x) < 0.05 and c.y < -0.075)
    return _beard_done(beard, body)


def goatee(ctx):
    beard, body, _ = _beard(ctx)
    shapes.keep_faces(beard, lambda c: c.z < MOUTH - 0.006 and abs(c.x) < 0.03)
    return _beard_done(beard, body)


def chinstrap(ctx):
    """턱선 띠: 구레나룻에서 턱 아래로. 입가·볼 앞쪽과 콧수염은 뺀다."""
    beard, body, tree = _beard(ctx)
    shapes.keep_faces(beard, lambda c: (abs(c.x) > 0.045 and c.z < 1.66) or c.z < 1.548 or c.y > -0.075)
    shapes.shrink_to(beard, tree, 0.6)
    return _beard_done(beard, body)


def short(ctx):
    """짧은 수염: 턱 끝을 잘라 내고 두께를 줄인다."""
    beard, body, tree = _beard(ctx)
    shapes.keep_faces(beard, lambda c: c.z > 1.532)
    shapes.shrink_to(beard, tree, 0.5)
    return _beard_done(beard, body)


def sideburns(ctx):
    beard, body, _ = _beard(ctx)
    shapes.keep_faces(beard, lambda c: abs(c.x) > 0.05 and c.z > 1.585)
    return _beard_done(beard, body)


BEARD_VARIANTS = {
    "beard_stubble": stubble, "beard_moustache": moustache, "beard_goatee": goatee,
    "beard_chinstrap": chinstrap, "beard_short": short, "beard_sideburns": sideburns,
}
