"""동굴 벽, 앞턱, 굴 입구, 바닥의 모양(numpy 만 쓴다. Blender 없이도 돌려 볼 수 있다).

벽은 칸 한 변을 따라 서는 바위 면이다. 면의 점은 (c, z, d) 로 적는다.
- c: 변을 따라 화면 왼쪽에서 오른쪽으로 0..1. 화면의 세로줄과 같다
- z: 높이(칸 한 변이 1)
- d: 보는 사람 쪽으로 튀어나온 정도(칸 한 변이 1). 보는 방향의 수평 성분을 따라 민다
바위를 보는 방향으로만 밀기 때문에 d 가 얼마이든 화면의 세로줄은 그대로다. 그래서 조각을 세로줄에서 곧게 잘라도
틈이나 겹침이 없고, 북쪽 변과 서쪽 변이 만나는 모서리도 같은 세로줄에서 만난다.

꼭짓점의 단면은 종류(`REGULAR` 셋과 끝 `END`)마다 하나다. 조각은 양 끝에서 그 단면이 되고 가운데는 씨앗마다 다르다.
같은 꼭짓점을 쓰는 두 조각은 종류가 같으므로 어떤 순서로 놓아도 이어진다(`RockWalls` 가 종류를 정한다).
"""

import math

import numpy as np

REGULAR = (0, 1, 2)
# 벽이 끝나는 꼭짓점. 벽도 앞턱도 바닥까지 낮아진다
END = 3
# 앞턱이 뒤쪽 벽의 끝과 만나는 꼭짓점. 그 너머에 이어지는 바위가 없어 둥글게 닫는다(앞턱에만 쓴다)
CAP = 4
# 벽 높이(칸 한 변 = 1). 캐릭터 키가 1.02 이고 1.53 이 키의 1.5배다
WALL_H = {0: 1.56, 1: 1.38, 2: 1.48, END: 0.05}
LEDGE_H = {0: 0.21, 1: 0.14, 2: 0.18, END: 0.03, CAP: 0.19}
# 벽 위에서 뒤로 물러나며 어둠에 묻히는 바위의 깊이
TOP_DEPTH = 0.62
# 바위가 닫히는 끝에서 둥글게 오므라드는 길이(칸 한 변이 1)
CLOSE = {END: 0.12, CAP: 0.20}


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def _hash(ix, iy, seed):
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
    return ((h ^ (h >> 15)) & 0xFFFFFF) / float(0xFFFFFF)


def value_noise(x, y, seed, wrap=0):
    """-1..1. wrap 이면 그 격자 수마다 되풀이한다."""
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    fx, fy = fx ** 3 * (fx * (fx * 6 - 15) + 10), fy ** 3 * (fy * (fy * 6 - 15) + 10)

    def at(a, b):
        a, b = ix + a, iy + b
        if wrap:
            a, b = np.mod(a, wrap), np.mod(b, wrap)
        return _hash(a, b, seed)

    low = at(0, 0) * (1 - fx) + at(1, 0) * fx
    high = at(0, 1) * (1 - fx) + at(1, 1) * fx
    return (low * (1 - fy) + high * fy) * 2 - 1


def fbm(x, y, seed, octaves=4, wrap=0):
    total, amp, norm = 0.0, 1.0, 0.0
    for i in range(octaves):
        k = 2 ** i
        total = total + amp * value_noise(x * k, y * k, seed + 17 * i, wrap * k)
        norm += amp
        amp *= 0.5
    return total / norm


def crag(x, y, seed, slope=1.0, tilt=0.5, wrap=0, jagged=False):
    """깨진 바위 면. 흩어 놓은 점마다 기울기가 다른 평면을 두고 가장 튀어나온 것을 고른다. 0..1 안팎.

    tilt: 평면 기울기의 크기(slope 에 대한 비). 0.6 까지면 면이 끊기지 않는다. jagged 면 가까운 점만 보아 면이
    군데군데 끊긴다. 벽에서는 그 끊긴 자리가 떨어져 나간 바위 조각의 모서리로 보인다."""
    ix, iy = np.floor(x), np.floor(y)
    best = np.full(np.shape(x), -9.0)
    reach = (-1, 0, 1) if jagged else (-2, -1, 0, 1, 2)
    for a in reach:
        for b in reach:
            cx, cy = ix + a, iy + b
            hx, hy = (np.mod(cx, wrap), np.mod(cy, wrap)) if wrap else (cx, cy)
            dx = x - cx - _hash(hx, hy, seed + 1)
            dy = y - cy - _hash(hx, hy, seed + 2)
            if jagged:
                tx = (_hash(hx, hy, seed + 3) - 0.5) * 2 * tilt
                ty = (_hash(hx, hy, seed + 4) - 0.5) * 2 * tilt
            else:
                turn, lean = 2 * math.pi * _hash(hx, hy, seed + 3), tilt * slope * np.sqrt(_hash(hx, hy, seed + 4))
                tx, ty = lean * np.cos(turn), lean * np.sin(turn)
            rise = 0.35 + 0.65 * _hash(hx, hy, seed + 5)
            best = np.maximum(best, rise + tx * dx + ty * dy - slope * np.sqrt(dx * dx + dy * dy + 0.02))
    return best


def rock(c, z, seed):
    """바위 면의 튀어나온 정도. 큰 덩어리, 깨진 면, 잔 요철을 겹친다."""
    # 축을 비틀고 기울여 가로줄(벽돌 켜)이 생기지 않게 한다
    u = c + 0.16 * fbm(c * 2.1, z * 2.1, seed + 90, 3) + 0.38 * z
    v = z * 0.72 + 0.14 * fbm(c * 2.3 + 7, z * 2.3, seed + 91, 3) - 0.24 * c
    big = crag(u * 1.8, v * 2.0, seed, 0.95, 0.9, jagged=True)
    mid = crag(u * 4.3 + 3, v * 3.9, seed + 20, 0.95, 1.1, jagged=True)
    small = crag(u * 10 + 9, v * 9, seed + 30, 0.9, 1.1, jagged=True)
    fine = fbm(c * 17, z * 17, seed + 40, 3)
    return 0.46 * (big - 0.3) + 0.20 * (mid - 0.3) + 0.075 * (small - 0.3) + 0.022 * fine


def near(t, width):
    """꼭짓점에서 멀어지며 1 에서 0 으로."""
    return 1 - smooth(np.abs(t) / width)


def blend(c, ends, seeds, func, width):
    """양 끝에서는 꼭짓점의 값, 가운데는 조각의 값. func(c, 씨앗)."""
    a, b = near(c, width), near(c - 1, width)
    # 조각 밖(이웃 칸)도 꼭짓점 쪽 모양이 이어진다
    total = func(c, seeds[2]) * np.clip(1 - a - b, 0, 1)
    return total + func(c, seeds[0]) * a + func(c - 1, seeds[1]) * b


def closing(c, ends, kind):
    """kind 로 끝나는 쪽에서 1 → 0. 높이와 깊이에 함께 곱하면 단면이 한 점으로 모여 둥근 끝이 된다."""
    k = np.ones_like(c)
    for end, t in ((ends[0], c), (ends[1], 1 - c)):
        if end == kind:
            k = k * np.sqrt(1 - (1 - np.clip(t / CLOSE[kind], 0, 1)) ** 2)
    return k


def vertex_seed(kind):
    return 1000 + 137 * kind


def colour_of(c, z, seed, base):
    """바위 색(선형). 얼룩, 물기가 흘러 짙어진 줄, 옅은 결."""
    blot = fbm(c * 2.6 + 5, z * 2.2, seed + 60, 4)
    warm = fbm(c * 1.7, z * 1.9 + 9, seed + 61, 3)
    grain = fbm(c * 26, z * 26, seed + 62, 3)
    streak = fbm(c * 7.0, z * 0.9, seed + 63, 3)
    tone = 1 + 0.20 * blot + 0.24 * grain - 0.30 * smooth((streak - 0.15) / 0.5)
    rgb = np.stack([base[0] * tone * (1 + 0.07 * warm), base[1] * tone, base[2] * tone * (1 - 0.08 * warm)], axis=-1)
    return rgb


ROCK = (0.178, 0.160, 0.143)
DARK = np.array([0.0145, 0.0110, 0.0092])


def grid_faces(nc, nt, keep=None):
    i, j = np.meshgrid(np.arange(nc - 1), np.arange(nt - 1), indexing="ij")
    a = (i * nt + j).ravel()
    quads = np.stack([a, a + nt, a + nt + 1, a + 1], axis=-1)
    if keep is not None:
        quads = quads[keep.reshape(-1)[quads].all(axis=1)]
    return quads


def cavity(d, reach=5):
    """둘레보다 들어간 자리는 음수, 튀어나온 모서리는 양수."""
    pad = np.pad(d, reach, mode="edge")
    total, n = 0.0, 0
    for step in (2, reach):
        for a, b in ((step, 0), (-step, 0), (0, step), (0, -step)):
            total = total + pad[reach + a:reach + a + d.shape[0], reach + b:reach + b + d.shape[1]]
            n += 1
    return d - total / n


def wall(ends, seed, door=False, carve=None, nc=300, nt=170):
    """뒤쪽 벽 조각. ends: 양 끝 꼭짓점 종류. carve: 새김판의 가운데 c 와 도안 함수(점 → 파인 정도 0..1).
    (점 배열 c z d, 색, 면) 목록을 돌려준다."""
    seeds = (vertex_seed(ends[0]), vertex_seed(ends[1]), 40 + 211 * seed)
    lo = 0.0 if ends[0] == END else -0.6
    hi = 1.0 if ends[1] == END else 1.6
    cs = np.linspace(lo, hi, nc)
    ts = np.linspace(0, 1, nt)
    nu = 46
    c = np.repeat(cs[:, None], nt + nu, axis=1)
    taper = 0.18 if door else 0.85
    a = near(cs, taper if ends[0] == END else 0.5)
    b = near(cs - 1, taper if ends[1] == END else 0.5)
    middle = 1.66 if door or carve else 1.40 + 0.34 * _hash(np.array([seed]), np.array([ends[0] * 4 + ends[1]]), 5)[0]
    height = WALL_H[ends[0]] * a + WALL_H[ends[1]] * b + middle * np.clip(1 - a - b, 0, 1)
    jag = blend(cs, ends, seeds, lambda q, s: 0.22 * fbm(q * 2.3, 0 * q + 0.5, s + 72, 2) + 0.02 * fbm(q * 9, 0 * q, s + 71, 2), 0.42)
    close = closing(cs, ends, END)
    height = np.maximum(height + jag * np.clip(height / 0.9, 0.05, 1), 0.04) * close
    z = np.empty((nc, nt + nu))
    z[:, :nt] = height[:, None] * ts[None, :]
    d = np.empty_like(z)
    face = blend(c[:, :nt], ends, seeds, lambda q, s: rock(q, z[:, :nt], s), 0.42)
    # 바닥에 닿는 자리는 넓고 위로 갈수록 물러난다
    foot = 0.13 * np.exp(-z[:, :nt] / 0.13)
    face = face * np.clip(height / 0.9, 0.05, 1)[:, None] + foot * np.clip(height / 0.35, 0.1, 1)[:, None] - 0.10 * z[:, :nt]
    # 꼭대기에서는 깨진 면을 고르게 한다. 그대로 두면 능선에 가는 바늘이 선다
    crest = blend(c[:, :nt], ends, seeds, lambda q, s: 0.10 + 0.30 * fbm(q * 3, 0 * q + 0.5, s + 55, 3), 0.42) * np.clip(height / 0.9, 0.05, 1)[:, None] - 0.10 * z[:, :nt]
    face = face + (crest - face) * smooth((ts - 0.80) / 0.20)[None, :]
    mark = np.zeros_like(face)
    if carve:
        flat, mark = carve(c[:, :nt], z[:, :nt])
        face = face * (1 - flat) + flat * (0.06 + 0.035 * fbm(c[:, :nt] * 2.5, z[:, :nt] * 2.5, 77, 3) + 0.010 * fbm(c[:, :nt] * 14, z[:, :nt] * 14, 79, 3)) - 0.085 * mark
    hole = np.full_like(face, 9.0)
    if door:
        wob = 0.075 * fbm(c[:, :nt] * 5, z[:, :nt] * 4, seed + 300, 3)
        # 벽이 끝나는 쪽에는 바위 기둥이 남게 입구를 반대쪽으로 옮기고 좁힌다
        half = 0.41 - 0.06 * (END in ends)
        middle_c = 0.47 + 0.05 * (ends[0] == END) - 0.05 * (ends[1] == END)
        q = (c[:, :nt] - middle_c - 0.07 * z[:, :nt]) / half
        r = np.maximum(z[:, :nt], 0) / 1.22
        hole = (np.sqrt(np.abs(q) ** 2.0 + r ** 2.0) - 1) * half + wob
        # 입구 둘레의 바위는 두툼하게 나오고 안쪽으로 말려 들어간다
        # 조각의 양 끝은 이웃 조각과 만나므로 꼭짓점의 단면 그대로 둔다
        side = smooth(np.minimum(c[:, :nt], 1 - c[:, :nt]) / 0.10)
        face = face + side * (0.10 * np.exp(-np.abs(hole - 0.09) / 0.07) - 0.55 * smooth((0.045 - hole) / 0.10))
    face = face * close[:, None]
    d[:, :nt] = face
    us = np.linspace(0, 1, nu + 1)[1:]
    top = blend(c[:, nt:], ends, seeds, lambda q, s: crag(q * 2.6, us[None, :] * 1.6 + 0.5, s + 70, 1.0, 0.5) - crag(q * 2.6, 0 * q + 0.5, s + 70, 1.0, 0.5), 0.42)
    lump = np.clip(height / 1.0, 0.04, 1)[:, None] * close[:, None]
    z[:, nt:] = height[:, None] + lump * (0.16 * us[None, :] * (1 - us[None, :]) + 0.10 * top)
    rough = blend(c[:, nt:], ends, seeds, lambda q, s: 0.5 * (fbm(q * 5, us[None, :] * 2.5, s + 50, 3) - fbm(q * 5, 0 * q, s + 50, 3)), 0.42) * close[:, None]
    d[:, nt:] = face[:, -1:] - TOP_DEPTH * lump * us[None, :] ** 0.9 + 0.35 * rough
    z[:, nt:] += lump * 0.08 * rough
    keep = np.ones_like(z, bool)
    keep[:, :nt] = hole > -0.05
    # 윗면은 높이가 거의 같으므로 무늬를 물러난 깊이로 뽑는다
    along = np.concatenate([z[:, :nt], height[:, None] + TOP_DEPTH * us[None, :]], axis=1)
    base = blend3(c, ends, seeds, lambda q, s: colour_of(q, along, s, ROCK))
    rgb = base * (1 + np.clip(cavity(d), -0.05, 0.05) * 11)[..., None]
    rgb[:, :nt] *= (0.70 + 0.30 * smooth(z[:, :nt] / 0.35) - 0.25 * smooth(ts[None, :] * 6 - 5))[..., None]
    if carve:
        plain = np.array([0.200, 0.180, 0.160]) * (1 + 0.20 * fbm(c[:, :nt] * 9, z[:, :nt] * 9, 78, 3))[..., None]
        rgb[:, :nt] = rgb[:, :nt] * (1 - 0.55 * flat[..., None]) + plain * 0.55 * flat[..., None]
        rgb[:, :nt] *= (1 - 0.80 * mark)[..., None]
    if door:
        rgb[:, :nt] = mix(rgb[:, :nt], DARK, smooth((0.03 - hole) / 0.10))
    # 위에서 뒤로 물러나는 바위는 방 밖의 어둠에 묻힌다
    rgb[:, nt:] = mix(rgb[:, nt:] * 0.62, DARK, smooth(us[None, :] / 0.55) * np.ones((nc, 1)))
    parts = [((c, z, d), rgb, grid_faces(nc, nt + nu, keep))]
    if door:
        parts += tunnel(0.14 if ends[0] == END else 0.0, 0.86 if ends[1] == END else 1.0)
    return parts


def blend3(c, ends, seeds, func):
    a, b = near(c, 0.42)[..., None], near(c - 1, 0.42)[..., None]
    return func(c, seeds[2]) * np.clip(1 - a - b, 0, 1) + func(c, seeds[0]) * a + func(c - 1, seeds[1]) * b


def mix(rgb, colour, t):
    return rgb * (1 - t[..., None]) + colour * t[..., None]


def tunnel(left, right):
    """굴 안(c 의 범위는 벽에 가려지는 데까지). 문턱의 바닥이 안쪽으로 어두워지고 그 뒤는 막힌 어둠이다."""
    cs, ds = np.linspace(left, right, 60), np.linspace(0.14, -1.6, 60)
    c, d = np.meshgrid(cs, ds, indexing="ij")
    z = 0.012 + 0.03 * fbm(c * 6, d * 6, 500, 3) * smooth((0.05 - d) / 0.2)
    rgb = mix(colour_of(c, d, 501, FLOOR), DARK * 0.8, smooth((0.06 - d) / 0.34))
    floor = ((c, z, d), rgb, grid_faces(60, 60))
    c, z = np.meshgrid(np.array([left, right]), np.array([-0.2, 0.55]), indexing="ij")
    back = ((c, z, np.full_like(c, -1.6)), np.ones(c.shape + (3,)) * DARK * 0.8, grid_faces(2, 2))
    return [floor, back]


def ledge(ends, seed, nc=300, nt=110):
    """앞쪽(남·동) 낮은 바위 턱. 바깥 면이 칸 변 아래로 조금 내려가고 윗면은 방 안쪽으로 넘어간다."""
    seeds = (vertex_seed(ends[0]) + 7, vertex_seed(ends[1]) + 7, 90 + 223 * seed)
    lo = 0.0 if ends[0] in (END, CAP) else -0.6
    hi = 1.0 if ends[1] in (END, CAP) else 1.6
    cs, ts = np.linspace(lo, hi, nc), np.linspace(0, 1, nt)
    c = np.repeat(cs[:, None], nt, axis=1)
    a, b = near(cs, 0.42), near(cs - 1, 0.42)
    middle = 0.15 + 0.10 * _hash(np.array([seed]), np.array([ends[0] * 4 + ends[1]]), 6)[0]
    height = LEDGE_H[ends[0]] * a + LEDGE_H[ends[1]] * b + middle * np.clip(1 - a - b, 0, 1)
    lump = blend(cs, ends, seeds, lambda q, s: 0.20 * (crag(q * 3.0, 0 * q + 0.4, s + 70, 1.0, 0.5) - 0.35), 0.42)
    height = np.clip(height + lump * np.clip(height / 0.2, 0, 1), 0.015, 0.27)
    close = closing(cs, ends, CAP)
    small = np.clip(height / 0.16, 0.12, 1) * close
    height = height * close
    # 바깥 면(0..0.45), 둥근 등(0.45..1). 등은 방 안쪽 바닥까지 내려간다
    turn = ts[None, :] * math.pi
    z = height[:, None] * np.sin(np.clip(turn * 1.0, 0, math.pi)) ** 0.62
    skirt = -0.13 * small[:, None] * (1 - smooth(ts / 0.10))[None, :]
    d = 0.02 + 0.13 * small[:, None] * np.cos(turn)
    rough = blend(c, ends, seeds, lambda q, s: 0.62 * rock(q, 5 + 0.6 * ts[None, :], s), 0.42)
    d = d + rough * small[:, None]
    z = z + skirt + 0.35 * rough * small[:, None] * np.sin(turn)
    rgb = blend3(c, ends, seeds, lambda q, s: colour_of(q, 5 + ts[None, :] * 0.6, s, ROCK))
    rgb = rgb * (1 + np.clip(cavity(d), -0.05, 0.05) * 11)[..., None]
    rgb = mix(rgb, DARK, 0.75 * (1 - smooth(ts / 0.13))[None, :] * np.ones((nc, 1)))
    return [((c, z, d), rgb, grid_faces(nc, nt))]


FLOOR = (0.066, 0.058, 0.051)
# 바닥 무늬가 되풀이되는 칸 수
FLOOR_CELLS = 5


def floor(x, y):
    """암반 바닥의 높이와 색. x, y 는 칸 단위이고 `FLOOR_CELLS` 칸마다 이어진다."""
    n = FLOOR_CELLS
    k = 1.0
    wx = x + 0.30 * fbm(x * k, y * k, 700, 3, n)
    wy = y + 0.30 * fbm(x * k, y * k, 710, 3, n)
    slabs = crag(wx * 2.0, wy * 2.0, 720, 1.1, 0.6, 2 * n)
    chips = crag(wx * 5.0, wy * 5.0, 740, 1.1, 0.6, 5 * n)
    broad = fbm(x, y, 760, 3, n)
    fine = fbm(x * 9, y * 9, 770, 3, 9 * n)
    z = 0.16 * (slabs - 0.3) + 0.065 * (chips - 0.3) + 0.06 * broad + 0.010 * fine
    blot = fbm(x * 2, y * 2, 780, 4, 2 * n)
    warm = fbm(x, y, 790, 3, n)
    grain = fbm(x * 22, y * 22, 800, 2, 22 * n)
    tone = (1 + 0.16 * blot + 0.18 * grain) * (0.80 + 0.32 * smooth(slabs / 0.8) + 0.12 * smooth(chips / 0.8))
    rgb = np.stack([FLOOR[0] * tone * (1 + 0.06 * warm), FLOOR[1] * tone, FLOOR[2] * tone * (1 - 0.07 * warm)], axis=-1)
    return z, rgb


def spike(rng_seed, height, radius, lean, nt=120, na=72):
    """석순 하나. 밑은 넓게 퍼지고 위로 갈수록 가늘게 뻗는다. 물이 흘러 굳은 가로 마디와 세로 홈이 있다."""
    t = np.linspace(0, 1, nt)[:, None]
    a = np.linspace(0, 2 * math.pi, na, endpoint=False)[None, :]
    # 오목한 옆선: 어깨가 없다
    r = radius * (0.20 * (1 - t) ** 0.55 + 0.52 * (1 - t) ** 1.5 + 0.55 * np.exp(-t / 0.055))
    ring = 0.10 * np.sin(t * 30 + 3 * value_noise(t * 6, 0 * t, rng_seed)) * (1 - t) ** 0.3
    flute = 0.11 * value_noise(np.cos(a) * 2.4 + 5, np.sin(a) * 2.4 + t * 1.6, rng_seed + 3)
    lumps = 0.16 * value_noise(np.cos(a) * 1.2 + 9, np.sin(a) * 1.2 + t * 5, rng_seed + 4)
    r = r * (1 + ring + flute + lumps)
    bend = lean * t ** 1.4
    x = r * np.cos(a) + bend * math.cos(rng_seed) + 0.02 * np.sin(t * 7 + rng_seed)
    y = r * np.sin(a) + bend * math.sin(rng_seed)
    z = np.repeat(height * t ** 0.92, na, axis=1)
    wet = 1 + 1.1 * ring + 1.5 * flute + 0.6 * lumps + 0.22 * value_noise(np.cos(a) * 9 + 30, np.sin(a) * 9 + t * 30, rng_seed + 8)
    tint = 0.60 + 0.45 * smooth(t / 0.5)
    rgb = np.stack([0.265 * wet * tint, 0.270 * wet * tint, 0.258 * wet * tint], axis=-1)
    i, j = np.meshgrid(np.arange(nt - 1), np.arange(na), indexing="ij")
    k = (j + 1) % na
    faces = np.stack([i * na + j, i * na + k, (i + 1) * na + k, (i + 1) * na + j], axis=-1).reshape(-1, 4)
    return (x, y, z), rgb, faces


# 석순 세 벌: (높이, 밑 반지름, 기울기, x, y). 큰 것 하나에 작은 것이 붙는다
STALAGMITES = {
    "a": [(0.95, 0.17, 0.05, 0.05, 0.05), (0.48, 0.12, 0.04, -0.19, 0.06), (0.24, 0.09, 0.02, 0.02, -0.19)],
    "b": [(0.70, 0.18, 0.06, -0.06, 0.05), (0.56, 0.14, 0.05, 0.17, -0.04), (0.20, 0.10, 0.01, -0.14, -0.17)],
    "c": [(0.80, 0.14, 0.07, -0.12, 0.10), (0.36, 0.12, 0.03, 0.10, 0.08), (0.62, 0.13, 0.04, 0.12, -0.13), (0.15, 0.08, 0.01, -0.13, -0.14)],
}


def stalagmite(name):
    parts = []
    for i, (height, radius, lean, px, py) in enumerate(STALAGMITES[name]):
        (x, y, z), rgb, faces = spike(11 + 31 * i + 7 * ord(name), height, radius, lean)
        parts.append(((x + px, y + py, z), rgb, faces))
    return parts
