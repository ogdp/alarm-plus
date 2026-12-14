#!/usr/bin/env python3
import json
import math
from pathlib import Path
import struct
import zlib

def chunk(kind, content):
    return struct.pack(">I", len(content)) + kind + content + struct.pack(">I", zlib.crc32(kind + content) & 0xffffffff)

def distance_to_segment(x, y, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = min(1, max(0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - ax - t * dx, y - ay - t * dy)

def main():
    root = Path("Assets.xcassets")
    icon = root / "AppIcon.appiconset"
    icon.mkdir(parents=True, exist_ok=True)
    info = {"author": "xcode", "version": 1}
    (root / "Contents.json").write_text(json.dumps({"info": info}), encoding="utf-8")
    (icon / "Contents.json").write_text(json.dumps({"info": info, "images": [
        {"filename": "Icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    ]}), encoding="utf-8")
    size = 1024
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            t = (x + y) / (2 * size)
            rgb = (int(40 + 54 * t), int(44 + 49 * t), int(91 + 118 * t))
            ring = abs(math.hypot(x - 512, y - 512) - 286) <= 27
            hands = min(distance_to_segment(x, y, 512, 512, 512, 338),
                        distance_to_segment(x, y, 512, 512, 660, 565)) <= 26
            plus = (770 < x < 808 and 155 < y < 288) or (722 < x < 856 and 202 < y < 241)
            if ring or hands:
                rgb = (247, 248, 255)
            elif plus:
                rgb = (166, 238, 219)
            raw.extend(rgb)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 8)) + chunk(b"IEND", b"")
    (icon / "Icon.png").write_bytes(png)

if __name__ == "__main__":
    main()
