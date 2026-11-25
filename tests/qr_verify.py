import ctypes, subprocess, sys
from PIL import Image

ROOT = sys.argv[1]
payloads = sys.argv[2:]

import os
HERE = os.path.dirname(os.path.abspath(__file__))

out = subprocess.run(["lua", HERE + "/qr_dump.lua", ROOT] + payloads, capture_output=True, text=True)
if out.returncode != 0:
    print(out.stderr); sys.exit(1)

zbar = ctypes.CDLL("libzbar.so.0")
zbar.zbar_image_scanner_create.restype = ctypes.c_void_p
zbar.zbar_image_create.restype = ctypes.c_void_p
zbar.zbar_image_first_symbol.restype = ctypes.c_void_p
zbar.zbar_symbol_get_data.restype = ctypes.c_char_p
zbar.zbar_symbol_next.restype = ctypes.c_void_p
zbar.zbar_image_scanner_set_config.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
zbar.zbar_image_set_format.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
zbar.zbar_image_set_size.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint]
zbar.zbar_image_set_data.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ulong, ctypes.c_void_p]
zbar.zbar_scan_image.argtypes = [ctypes.c_void_p, ctypes.c_void_p]

def decode(matrix, scale=8, quiet=4):
    n = len(matrix)
    size = (n + quiet * 2) * scale
    img = Image.new("L", (size, size), 255)
    px = img.load()
    for y in range(n):
        for x in range(n):
            if matrix[y][x] == "1":
                for dy in range(scale):
                    for dx in range(scale):
                        px[(x + quiet) * scale + dx, (y + quiet) * scale + dy] = 0
    data = img.tobytes()
    scanner = zbar.zbar_image_scanner_create()
    image = zbar.zbar_image_create()
    zbar.zbar_image_set_format(image, int.from_bytes(b"Y800", "little"))
    zbar.zbar_image_set_size(image, size, size)
    buf = ctypes.create_string_buffer(data, len(data))
    zbar.zbar_image_set_data(image, buf, len(data), None)
    zbar.zbar_scan_image(scanner, image)
    symbol = zbar.zbar_image_first_symbol(image)
    results = []
    while symbol:
        results.append(zbar.zbar_symbol_get_data(symbol).decode("utf-8", "replace"))
        symbol = zbar.zbar_symbol_next(symbol)
    return results

lines = out.stdout.splitlines()
failures = 0
i = 0
while i < len(lines):
    if lines[i].startswith("ERR"):
        print("encode error:", lines[i]); failures += 1; i += 1; continue
    if lines[i].startswith("QR"):
        header = lines[i].split("\t", 4)
        text = header[4]
        matrix = []
        i += 1
        while lines[i] != "END":
            matrix.append(lines[i]); i += 1
        decoded = decode(matrix)
        ok = decoded == [text]
        print("v%s mask%s size%s %-38s -> %s %s" % (header[2], header[3], header[1], repr(text), decoded, "OK" if ok else "FAIL"))
        failures += 0 if ok else 1
    i += 1
print("failures:", failures)
sys.exit(1 if failures else 0)
