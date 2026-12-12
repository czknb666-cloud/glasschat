"""生成 App 图标：液态玻璃质感的球体 + 光晕。输出 1024x1024 PNG。"""
import math
import random
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
random.seed(7)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background():
    """深空紫蓝渐变 + 极光斑。"""
    top = (18, 16, 42)
    bottom = (8, 10, 26)
    img = Image.new("RGB", (S, S), bottom)
    d = ImageDraw.Draw(img)
    for y in range(S):
        t = y / (S - 1)
        d.line([(0, y), (S, y)], fill=lerp(top, bottom, t))
    glow = Image.new("RGB", (S, S), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for cx, cy, r, col in [
        (250, 190, 430, (86, 60, 220)),
        (800, 300, 380, (24, 120, 200)),
        (520, 860, 420, (150, 60, 190)),
        (700, 780, 300, (40, 170, 190)),
    ]:
        for i in range(70, 0, -1):
            rr = r * i / 70
            a = int(26 * (1 - i / 70) ** 1.6)
            gd.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=tuple(a * c // 255 for c in col))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    img = Image.blend(img, Image.new("RGB", (S, S), (0, 0, 0)), 0.0)
    pix = img.load()
    gpix = glow.load()
    for y in range(S):
        for x in range(S):
            r, g, b = pix[x, y]
            gr, gg, gb = gpix[x, y]
            pix[x, y] = (min(255, r + gr * 3), min(255, g + gg * 3), min(255, b + gb * 3))
    return img


def glass_orb(img):
    """中央玻璃球：径向高光 + 边缘折射环 + 内部光丝。"""
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy, R = S // 2, int(S * 0.52), int(S * 0.30)

    # 球体本体（半透明冷色）
    for i in range(R, 0, -1):
        t = i / R
        alpha = int(120 * (1 - t) ** 0.5 + 26)
        col = lerp((210, 240, 255), (120, 150, 255), t ** 0.8)
        d.ellipse([cx - i, cy - i, cx + i, cy + i], fill=col + (alpha,))

    # 内部光丝
    d = ImageDraw.Draw(layer)
    for k in range(7):
        y0 = cy - R * 0.55 + k * R * 0.18
        pts = []
        for x in range(cx - R, cx + R, 8):
            yy = y0 + math.sin((x - cx) / 78.0 + k * 1.1) * 16
            dx, dy = x - cx, yy - cy
            if dx * dx + dy * dy < (R * 0.94) ** 2:
                pts.append((x, yy))
        if len(pts) > 2:
            d.line(pts, fill=(255, 255, 255, 70), width=3, joint="curve")

    layer = layer.filter(ImageFilter.GaussianBlur(2))
    img = Image.alpha_composite(img.convert("RGBA"), layer)

    # 边缘折射环
    ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    for w in range(14, 0, -1):
        a = int(150 * (w / 14) ** 2)
        rd.ellipse([cx - R - w // 2, cy - R - w // 2, cx + R + w // 2, cy + R + w // 2],
                   outline=(255, 255, 255, a), width=2)
    ring = ring.filter(ImageFilter.GaussianBlur(1.4))
    img = Image.alpha_composite(img, ring)

    # 顶部高光
    spec = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(spec)
    sd.ellipse([cx - R * 0.62, cy - R * 0.86, cx + R * 0.10, cy - R * 0.22],
               fill=(255, 255, 255, 120))
    spec = spec.filter(ImageFilter.GaussianBlur(38))
    img = Image.alpha_composite(img, spec)

    # 底部反光
    refl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rdd = ImageDraw.Draw(refl)
    rdd.ellipse([cx - R * 0.7, cy + R * 0.30, cx + R * 0.7, cy + R * 0.92],
                fill=(120, 200, 255, 70))
    refl = refl.filter(ImageFilter.GaussianBlur(46))
    img = Image.alpha_composite(img, refl)
    return img


def sparkles(img):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(90):
        x = random.randint(0, S - 1)
        y = random.randint(0, S - 1)
        if (x - S / 2) ** 2 + (y - S * 0.52) ** 2 < (S * 0.34) ** 2:
            continue
        r = random.choice([1, 1, 1, 2, 2, 3])
        a = random.randint(60, 200)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, a))
    layer = layer.filter(ImageFilter.GaussianBlur(0.8))
    return Image.alpha_composite(img, layer)


def vignette(img):
    mask = Image.new("L", (S, S), 0)
    md = ImageDraw.Draw(mask)
    md.ellipse([-S * 0.2, -S * 0.2, S * 1.2, S * 1.2], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(180))
    black = Image.new("RGBA", (S, S), (0, 0, 0, 110))
    return Image.composite(img, Image.alpha_composite(img, black), mask)


def main(out):
    img = background().convert("RGBA")
    img = glass_orb(img)
    img = sparkles(img)
    img = vignette(img)
    img = img.convert("RGB")
    img = img.resize((S, S), Image.LANCZOS)
    img.save(out, "PNG", optimize=True)
    print("wrote", out, img.size)


if __name__ == "__main__":
    main(sys.argv[1])
