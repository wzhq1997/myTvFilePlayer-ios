"""生成 iOS AppIcon 全套 PNG（不依赖 Mac / Xcode）。

用法： python tools/gen_icons.py
输出： Resources/Assets.xcassets/AppIcon.appiconset/icon-*.png + Contents.json
"""
import json
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Resources", "Assets.xcassets", "AppIcon.appiconset")

BG = (23, 24, 26, 255)
BLUE = (46, 122, 230, 255)
WHITE = (255, 255, 255, 255)

# (点尺寸, 倍率, 文件名后缀, 设备)
SPECS = [
    (20, 2, "iphone"), (20, 3, "iphone"),
    (29, 2, "iphone"), (29, 3, "iphone"),
    (40, 2, "iphone"), (40, 3, "iphone"),
    (60, 2, "iphone"), (60, 3, "iphone"),
    (20, 1, "ipad"), (20, 2, "ipad"),
    (29, 1, "ipad"), (29, 2, "ipad"),
    (40, 1, "ipad"), (40, 2, "ipad"),
    (76, 1, "ipad"), (76, 2, "ipad"),
    (83.5, 2, "ipad"),
    (1024, 1, "ios-marketing"),
]


def master(size=1024):
    """超采样 4 倍再缩，拿到平滑边缘。"""
    k = 4
    s = size * k
    img = Image.new("RGB", (s, s), BG[:3])
    d = ImageDraw.Draw(img)

    # 蓝色圆角方块
    box = int(s * 0.20)
    d.rounded_rectangle([box, box, s - box, s - box], radius=int(s * 0.115), fill=BLUE[:3])

    # 白色播放三角（按形心对齐，视觉才居中）
    cx, cy = s / 2, s / 2
    w = s * 0.30
    h = s * 0.36
    d.polygon([
        (cx - w * 0.45, cy - h / 2),
        (cx + w * 0.60, cy),
        (cx - w * 0.45, cy + h / 2),
    ], fill=WHITE[:3])

    return img.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    base = master(1024)
    images = []
    for pt, scale, idiom in SPECS:
        px = int(round(pt * scale))
        name = "icon-%s-%gx%g@%dx.png" % (idiom, pt, pt, scale)
        if px == 1024:
            im = base
        else:
            im = base.resize((px, px), Image.LANCZOS)
        im.save(os.path.join(OUT, name))
        images.append({
            "size": "%gx%g" % (pt, pt),
            "idiom": idiom,
            "filename": name,
            "scale": "%dx" % scale,
        })

    contents = {"images": images, "info": {"version": 1, "author": "xcode"}}
    with open(os.path.join(OUT, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(contents, f, indent=2, ensure_ascii=False)
    print("wrote %d icons -> %s" % (len(images), OUT))


if __name__ == "__main__":
    main()
