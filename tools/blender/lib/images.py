"""텍스처: PNG 읽기(Blender) · 줄이기 · 회색조 · 색 자리 마스크 · PNG 쓰기(순수 Python, 다시 돌려도 같은 바이트)."""

import struct
import zlib

import bpy
import numpy as np


def read(path: str) -> np.ndarray:
    """(높이, 너비, 4) float32, 0~1, 위쪽 줄이 먼저. 파일 값 그대로(색 공간 변환 없음)."""
    img = bpy.data.images.load(path, check_existing=False)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)[::-1].copy()


def shrink(a: np.ndarray, size: int) -> np.ndarray:
    """정수배로 줄인다(칸 평균)."""
    f = a.shape[0] // size
    if f <= 1:
        return a
    h, w = a.shape[:2]
    rest = a.shape[2:]
    return a.reshape(h // f, f, w // f, f, *rest).mean(axis=(1, 3))


def luminance(rgb: np.ndarray) -> np.ndarray:
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def box_blur(a: np.ndarray, r: int) -> np.ndarray:
    """가장자리를 되비춰 채운 (2r+1) 정사각 평균."""
    p = np.pad(a, r, mode="reflect")
    c = np.cumsum(np.cumsum(p, axis=0), axis=1)
    c = np.pad(c, ((1, 0), (1, 0)))
    k = 2 * r + 1
    s = c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]
    return s / (k * k)


def flatten(lum: np.ndarray, zones: list[np.ndarray], keep: float = 0.35, mid: float = 0.5,
            radius: int = 20) -> np.ndarray:
    """구역마다 큰 밝기 차이를 줄이고 주름·이음새 같은 작은 무늬는 남긴다.

    팔레트 색이 구역마다 비슷한 밝기로 나오게 한다. keep: 원래 큰 밝기 차이를 남기는 정도(0~1).
    결과 평균은 mid 안팎이다(클라이언트 `mid` 값).
    """
    out = np.zeros_like(lum)
    total = np.zeros_like(lum)
    ref = max(float(lum.mean()), 1e-3)
    for z in zones:
        num = box_blur(lum * z, radius)
        den = box_blur(z, radius)
        local = np.where(den > 1e-3, num / np.maximum(den, 1e-3), ref)
        local = np.maximum(local, 0.02)
        g = mid * (lum / local) * (local / ref) ** keep
        out += g * z
        total += z
    rest = np.clip(1.0 - total, 0.0, 1.0)
    out += rest * mid * (lum / ref)
    return np.clip(out, 0.0, 1.0)


def raster(tris: np.ndarray, size: int) -> np.ndarray:
    """UV 삼각형(n, 3, 2)을 size 격자에 채운 0/1 구역(위쪽 줄이 먼저, v 는 아래가 0)."""
    out = np.zeros((size, size), dtype=np.float32)
    pts = np.stack([tris[..., 0] * size, (1.0 - tris[..., 1]) * size], axis=-1)
    for a, b, c in pts:
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size), min(y1, size)
        if x0 >= x1 or y0 >= y1:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w0 + w1 <= 1.02)
        out[y0:y1, x0:x1] = np.maximum(out[y0:y1, x0:x1], inside)
    return out


def _png(path: str, data: np.ndarray, colour_type: int) -> None:
    h, w = data.shape[:2]
    raw = data.reshape(h, -1)
    rows = b"".join(b"\x00" + raw[y].tobytes() for y in range(h))

    def chunk(kind: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    head = struct.pack(">IIBBBBB", w, h, 8, colour_type, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows, 9))
                + chunk(b"IEND", b""))


def to_u8(a: np.ndarray) -> np.ndarray:
    return np.clip(np.round(a * 255.0), 0, 255).astype(np.uint8)


def write_gray(path: str, a: np.ndarray) -> None:
    _png(path, to_u8(a), 0)


def write_rgba(path: str, a: np.ndarray) -> None:
    _png(path, to_u8(a), 6)


def write_rgb(path: str, a: np.ndarray) -> None:
    _png(path, to_u8(a), 2)
