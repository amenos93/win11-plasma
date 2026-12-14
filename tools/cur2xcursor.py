#!/usr/bin/env python3
"""Convert Windows .cur/.ani cursors into Xcursor files (no ImageMagick needed).

usage: cur2xcursor.py OUT_XCURSOR IN.cur [IN_large.cur ...]
All frames/sizes of every input are merged into one Xcursor file.
Windows cursors are drawn on a 32px cell at 100 %; that cell is given
nominal size 24 (the KDE default) so the arrow looks as big as on Windows.
"""
import io
import struct
import sys

from PIL import Image


def decode_dib(blob):
    """Decode an icon DIB (XOR bitmap + AND mask). Inverting pixels become black."""
    hsize, w, h2, _, bpp = struct.unpack_from("<IiiHH", blob, 0)
    h = h2 // 2
    ncol = struct.unpack_from("<I", blob, 32)[0] or (1 << bpp if bpp <= 8 else 0)
    pal = [blob[hsize + 4 * i:hsize + 4 * i + 4] for i in range(ncol)]
    pos = hsize + 4 * ncol
    xstride = ((w * bpp + 31) // 32) * 4
    astride = ((w + 31) // 32) * 4
    xor = blob[pos:pos + xstride * h]
    andm = blob[pos + xstride * h:pos + xstride * h + astride * h]
    img = Image.new("RGBA", (w, h))
    px = img.load()
    has_alpha = bpp == 32 and any(xor[i] for i in range(3, len(xor), 4))
    for y in range(h):
        row = xor[(h - 1 - y) * xstride:]
        arow = andm[(h - 1 - y) * astride:]
        for x in range(w):
            if bpp == 32:
                b, g, r, a = row[4 * x:4 * x + 4]
                if not has_alpha:
                    a = 255
            elif bpp == 24:
                b, g, r = row[3 * x:3 * x + 3]
                a = 255
            else:
                bit = x * bpp
                idx = (row[bit // 8] >> (8 - bpp - bit % 8)) & ((1 << bpp) - 1)
                b, g, r = pal[idx][:3]
                a = 255
            masked = (arow[x // 8] >> (7 - x % 8)) & 1 if andm else 0
            if masked and not has_alpha:
                # AND=1: transparent if XOR black, otherwise "invert screen" -> black
                a = 0 if (r, g, b) == (0, 0, 0) else 255
                r = g = b = 0
            px[x, y] = (r, g, b, a)
    return img


def ico_entries(data):
    """Yield (image RGBA, hotspot x, hotspot y) for every image in a CUR/ICO blob."""
    _, typ, count = struct.unpack_from("<HHH", data, 0)
    for i in range(count):
        w, h, colors, _, hx, hy, size, off = struct.unpack_from("<BBBBHHII", data, 6 + 16 * i)
        blob = data[off:off + size]
        if blob[:8] == b"\x89PNG\r\n\x1a\n":
            img = Image.open(io.BytesIO(blob)).convert("RGBA")
        else:
            img = decode_dib(blob)
        if typ != 2:
            hx = hy = 0
        yield img, hx, hy


def ani_frames(data):
    """Return (list of (frames), jiffies per frame) from a RIFF ACON file."""
    assert data[:4] == b"RIFF" and data[8:12] == b"ACON"
    pos, icons, rate, seq, jif = 12, [], None, None, 6
    nframes = nsteps = 0

    def walk(pos, end):
        nonlocal rate, seq, jif, nframes, nsteps
        while pos + 8 <= end:
            cid, size = data[pos:pos + 4], struct.unpack_from("<I", data, pos + 4)[0]
            body = pos + 8
            if cid == b"LIST":
                walk(body + 4, body + size)
            elif cid == b"anih":
                (_, nframes, nsteps, _, _, _, _, jif, _) = struct.unpack_from("<9I", data, body)
            elif cid == b"rate":
                rate = list(struct.unpack_from("<%dI" % (size // 4), data, body))
            elif cid == b"seq ":
                seq = list(struct.unpack_from("<%dI" % (size // 4), data, body))
            elif cid == b"icon":
                icons.append(data[body:body + size])
            pos = body + size + (size & 1)

    walk(pos, len(data))
    seq = seq or list(range(len(icons)))
    rate = rate or [jif] * len(seq)
    return [(icons[s], rate[i]) for i, s in enumerate(seq)]


def load(path):
    """Return list of frames: each frame = (list of (img, hx, hy) sizes, delay ms)."""
    data = open(path, "rb").read()
    if data[:4] == b"RIFF":
        return [(list(ico_entries(blob)), max(1, round(j * 1000 / 60)))
                for blob, j in ani_frames(data)]
    return [(list(ico_entries(data)), 0)]


def premultiply(img):
    # Xcursor wants premultiplied ARGB, little endian = bytes B,G,R,A
    r, g, b, a = img.convert("RGBa").split()
    return Image.merge("RGBA", (b, g, r, a)).tobytes()


def convert(out, inputs):
    chunks = []  # (nominal, img, hx, hy, delay)
    seen = set()
    for path in inputs:
        for sizes, delay in load(path):
            for img, hx, hy in sizes:
                nominal = round(img.width * 0.75)
                chunks.append((nominal, img, hx, hy, delay))
                seen.add(nominal)
    # Keep frame order per size, sizes ascending.
    chunks.sort(key=lambda c: c[0])  # stable: frame order kept
    # drop duplicate (nominal, frame) produced by several inputs with the same size
    final, count = [], {}
    first_src = {}
    for c in chunks:
        final.append(c)
    header = 16
    toc = 12 * len(final)
    pos = header + toc
    toc_bytes, img_bytes = b"", b""
    for nominal, img, hx, hy, delay in final:
        w, h = img.size
        chunk = struct.pack("<9I", 36, 0xFFFD0002, nominal, 1, w, h,
                            min(hx, w - 1), min(hy, h - 1), delay) + premultiply(img)
        toc_bytes += struct.pack("<3I", 0xFFFD0002, nominal, pos)
        img_bytes += chunk
        pos += len(chunk)
    with open(out, "wb") as f:
        f.write(b"Xcur" + struct.pack("<3I", 16, 0x10000, len(final)) + toc_bytes + img_bytes)


if __name__ == "__main__":
    convert(sys.argv[1], sys.argv[2:])
