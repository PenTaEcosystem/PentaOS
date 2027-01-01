#!/usr/bin/env python3
"""Vẽ ngũ giác ra assets/ (cần rsvg-convert). Ảnh vuông, ngũ giác đứng yên quanh đúng tâm ảnh; số đo khớp common/dial.js."""
import math, os, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "432x514-amazfit-bip-max")


def points(cx, cy, r):
    return " ".join(f"{cx + r * math.cos(math.radians(-90 + 72 * i)):.2f},{cy + r * math.sin(math.radians(-90 + 72 * i)):.2f}" for i in range(5))


def save(name, w, h, body):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{body}</svg>'
    subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, name + ".png")], input=svg.encode(), check=True)


COLORS = ("#3b9dff", "#ff4d4d", "#b26bff", "#ffc933", "#3ddc84")   # xanh dương, đỏ, tím, vàng, xanh lá


def face(line, fill):
    p = points(216, 216, 186)
    return (f'<rect width="432" height="432" fill="#000"/>'
            f'<polygon points="{p}" fill="{fill}" stroke="{line}" stroke-width="6" stroke-linejoin="round"/>')


def edge(i):
    """Một cạnh sáng, nền trong suốt: vệt màu có quầng, chồng lên mặt ngũ giác."""
    a, b = points(216, 216, 186).split()[i], points(216, 216, 186).split()[(i + 1) % 5]
    (x1, y1), (x2, y2) = a.split(","), b.split(",")
    return "".join(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{COLORS[i]}" stroke-opacity="{o}" stroke-width="{w}" stroke-linecap="round"/>'
                   for w, o in ((34, .10), (24, .16), (17, .30), (11, 1)))


os.makedirs(OUT, exist_ok=True)
save("idle", 432, 432, face("#4c4c54", "#0b0b0d"))
save("off", 432, 432, face("#2e2e33", "#070707"))
save("err", 432, 432, face("#8a3a3a", "#140909"))


def logo(size, r, lit=0, style="white"):
    """Logo PentaAI (../logo/pentaai.svg): năm mảnh quanh một vòng tròn rỗng, mảnh `lit` trắng. Lúc PentaAI đang làm, mảnh trắng chạy vòng quanh."""
    c, k = size / 2, r / 40
    line, full, dark = {"white": ("#f2f2f2", "#f2f2f2", "#111111"),
                        "grey": ("#5a5a62", "#3a3a40", "#0c0c0e")}[style]
    at = [(c + r * math.cos(math.radians(-90 + 72 * i)), c + r * math.sin(math.radians(-90 + 72 * i))) for i in range(5)]
    ring = " ".join(f"{x:.2f},{y:.2f}" for x, y in at)
    out = f'<rect width="{size}" height="{size}" fill="#000"/>'
    for i in sorted(range(5), key=lambda i: i == lit):           # mảnh sáng vẽ sau cùng để viền không bị đè
        (x1, y1), (x2, y2) = at[i], at[(i + 1) % 5]
        out += (f'<polygon points="{c},{c} {x1:.2f},{y1:.2f} {x2:.2f},{y2:.2f}" fill="{full if i == lit else dark}" '
                f'stroke="{line}" stroke-width="{3.5 * k:.2f}" stroke-linejoin="round"/>')
    return out + f'<circle cx="{c}" cy="{c}" r="{10 * k:.2f}" fill="{dark}" stroke="{line}" stroke-width="{3.5 * k:.2f}"/>'


save("logo", 300, 300, logo(300, 110))
save("logo-off", 300, 300, logo(300, 110, style="grey"))
save("logo-s", 44, 44, logo(44, 19))
for i in range(5):
    save(f"logo{i}", 300, 300, logo(300, 110, i))
for i in range(5):
    save(f"e{i}", 432, 432, edge(i))
SIZES = (48, 44, 40, 36, 32, 28, 24, 20)                                    # khớp LED.sizes trong common/dial.js
for i, size in enumerate(SIZES):                                             # đốm sáng: đầu rồi tới đuôi mờ dần
    k = (1 - i / len(SIZES)) ** 1.3
    save(f"led{i}", size, size, f'<defs><radialGradient id="g"><stop offset="0" stop-color="#fff" stop-opacity="{k:.2f}"/><stop offset=".26" stop-color="#fff" stop-opacity="{k:.2f}"/>'
         f'<stop offset=".4" stop-color="#dfe6ff" stop-opacity="{k * .5:.2f}"/><stop offset="1" stop-color="#dfe6ff" stop-opacity="0"/></radialGradient></defs><circle cx="{size/2}" cy="{size/2}" r="{size/2}" fill="url(#g)"/>')
save("icon", 248, 248, '<clipPath id="c"><circle cx="124" cy="124" r="124"/></clipPath><g clip-path="url(#c)">' + logo(248, 88) + "</g>")
