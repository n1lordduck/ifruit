import os
import sys
from PIL import Image, ImageDraw

out = sys.argv[1]
os.makedirs(out, exist_ok=True)

def gradient(width, height, seed):
    image = Image.new("RGB", (width, height))
    draw = ImageDraw.Draw(image)
    for y in range(height):
        shade = int(255 * y / height)
        draw.line([(0, y), (width, y)], fill=((shade + seed * 40) % 256, 80 + seed * 20, 255 - shade))
    draw.ellipse((width // 4, height // 4, width * 3 // 4, height * 3 // 4), outline=(255, 255, 255), width=6)
    return image

gradient(432, 576, 1).save(os.path.join(out, "photo.jpg"), quality=55)
gradient(96, 128, 1).save(os.path.join(out, "photo_thumb.jpg"), quality=40)
gradient(96, 168, 2).save(os.path.join(out, "reel_thumb.jpg"), quality=40)
gradient(2000, 2000, 3).save(os.path.join(out, "huge.jpg"), quality=30)

atlas = Image.new("RGB", (1024, 2048), (0, 0, 0))
for index in range(24):
    cell = gradient(128, 224, index)
    atlas.paste(cell, ((index % 8) * 128, (index // 8) * 224))
atlas.save(os.path.join(out, "reel_atlas.jpg"), quality=40)

for name in sorted(os.listdir(out)):
    print(name, os.path.getsize(os.path.join(out, name)))
