"""Generált médiafájlok a bemutatóhoz: PNG, SVG, WAV / M4A, PDF (rsvg-convert), kódfájlok."""
import io, math, os, struct, subprocess, tempfile, wave, zlib


def png(width, height, pixel):
    """pixel(x, y) -> (r, g, b) 0–255."""
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            r, g, b = pixel(x, y)
            raw += bytes((max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b)))))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xffffffff)
    head = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")


def aurora_png(width=640, height=400):
    def pixel(x, y):
        u, v = x / width, y / height
        wave1 = math.sin(u * 6.0 + math.sin(v * 3.0) * 1.6) * 0.5 + 0.5
        wave2 = math.sin(u * 3.0 - v * 5.0 + 1.3) * 0.5 + 0.5
        glow = math.exp(-((v - 0.45 - 0.18 * math.sin(u * 5.0)) ** 2) * 18)
        r = 18 + 60 * wave2 * glow + 40 * v
        g = 24 + 200 * glow * wave1 + 20 * (1 - v)
        b = 60 + 120 * (1 - v) + 70 * glow * (1 - wave1)
        star = 255 if ((x * 7919 + y * 104729) % 997 == 0 and glow < 0.3) else 0
        return (r + star, g + star, b + star)
    return png(width, height, pixel)


def mandelbrot_png(width=480, height=360):
    def pixel(x, y):
        cx, cy = -0.745 + (x / width - 0.5) * 0.12, 0.11 + (y / height - 0.5) * 0.09
        zx = zy = 0.0
        n = 0
        while n < 90 and zx * zx + zy * zy < 4:
            zx, zy = zx * zx - zy * zy + cx, 2 * zx * zy + cy
            n += 1
        if n == 90: return (8, 10, 24)
        t = n / 90
        return (255 * t ** 0.5, 160 * t, 90 + 165 * (1 - t) * t * 4)
    return png(width, height, pixel)


def wav(notes, rate=22050, tempo=0.32, volume=0.35):
    """notes: (frekvencia Hz vagy None, ütemszám) párok; puha ADSR-rel."""
    frames = bytearray()
    for freq, beats in notes:
        n = int(rate * tempo * beats)
        for i in range(n):
            t = i / rate
            env = min(1, i / (rate * 0.01)) * math.exp(-3.2 * i / n)
            value = 0 if freq is None else (math.sin(2 * math.pi * freq * t) + 0.35 * math.sin(4 * math.pi * freq * t)
                                            + 0.12 * math.sin(6 * math.pi * freq * t)) / 1.47
            frames += struct.pack("<h", int(value * env * volume * 32767))
    out = io.BytesIO()
    with wave.open(out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(bytes(frames))
    return out.getvalue()


NOTE = {n: 440 * 2 ** ((i - 9) / 12) for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def melody():
    seq = [("C", 1), ("E", 1), ("G", 1), ("C2", 2), ("G", 1), ("A", 1), ("F", 1), ("E", 2), ("D", 1), ("G", 1), ("C", 3)]
    return wav([(NOTE["C"] * 2 if n == "C2" else NOTE[n], b) for n, b in seq])


def chime():
    return wav([(NOTE["E"] * 2, 1), (NOTE["B"], 1), (NOTE["E"] * 2, 2)], tempo=0.22)


def m4a(wav_bytes):
    """AAC (M4A) a macOS afconvert-tel; ha nem elérhető, None."""
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = os.path.join(tmp, "a.wav"), os.path.join(tmp, "a.m4a")
        open(src, "wb").write(wav_bytes)
        try:
            subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", src, dst], check=True, capture_output=True)
            return open(dst, "rb").read()
        except Exception:
            return None


def pdf_from_svg(svg):
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = os.path.join(tmp, "a.svg"), os.path.join(tmp, "a.pdf")
        open(src, "w", encoding="utf-8").write(svg)
        subprocess.run(["rsvg-convert", "-f", "pdf", "-o", dst, src], check=True)
        return open(dst, "rb").read()


def leaflet_svg(title, lines, accent="#3e63dd"):
    body = "".join(f'<text x="60" y="{200 + i * 30}" font-size="17" fill="#1c2024">{l}</text>' for i, l in enumerate(lines))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="595" height="842" viewBox="0 0 595 842">
<rect width="595" height="842" fill="#ffffff"/>
<rect width="595" height="130" fill="{accent}"/>
<circle cx="520" cy="65" r="38" fill="#ffffff" opacity="0.18"/><circle cx="470" cy="95" r="22" fill="#ffffff" opacity="0.22"/>
<text x="60" y="80" font-family="Helvetica, Arial, sans-serif" font-size="34" font-weight="700" fill="#ffffff">{title}</text>
<g font-family="Helvetica, Arial, sans-serif">{body}</g>
<g transform="translate(60 560)" stroke="{accent}" stroke-width="3" fill="none">
<rect x="0" y="0" width="120" height="60" rx="12"/><rect x="200" y="0" width="120" height="60" rx="12"/><rect x="400" y="-40" width="80" height="140" rx="12"/>
<path d="M120 30 H200 M320 30 H400"/><circle cx="160" cy="30" r="5" fill="{accent}"/></g>
<text x="60" y="800" font-family="Helvetica, Arial, sans-serif" font-size="12" fill="#60646c">ThinkNodes · generált bemutató-dokumentum</text>
</svg>'''


def orbit_svg():
    planets = "".join(
        f'<circle cx="0" cy="0" r="{r}" fill="none" stroke="#9fb4ff" stroke-opacity="0.35" stroke-dasharray="3 6"/>'
        f'<circle cx="{r}" cy="0" r="{s}" fill="{c}"><animateTransform attributeName="transform" type="rotate" from="{a} 0 0" to="{a + 360} 0 0" dur="{d}s" repeatCount="indefinite"/></circle>'
        for r, s, c, a, d in [(60, 7, "#ffc53d", 0, 6), (100, 10, "#46a758", 120, 10), (150, 14, "#e54666", 240, 16), (200, 9, "#00a2c7", 60, 24)])
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="480" height="480" viewBox="-240 -240 480 480">
<defs><radialGradient id="sun"><stop offset="0" stop-color="#fff6c2"/><stop offset="0.6" stop-color="#ffb224"/><stop offset="1" stop-color="#f76b15" stop-opacity="0"/></radialGradient>
<radialGradient id="sky"><stop offset="0" stop-color="#1b2a5a"/><stop offset="1" stop-color="#070b1d"/></radialGradient></defs>
<rect x="-240" y="-240" width="480" height="480" fill="url(#sky)"/>
<circle r="40" fill="url(#sun)"/>{planets}
</svg>'''


def logo_svg():
    return '''<svg xmlns="http://www.w3.org/2000/svg" width="400" height="400" viewBox="0 0 400 400">
<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3e63dd"/><stop offset="1" stop-color="#8e4ec6"/></linearGradient></defs>
<rect width="400" height="400" rx="80" fill="url(#g)"/>
<g stroke="#ffffff" stroke-width="10" stroke-linecap="round" opacity="0.9"><path d="M120 130 L280 130 M120 130 L200 280 M280 130 L200 280"/></g>
<g fill="#ffffff"><circle cx="120" cy="130" r="34"/><circle cx="280" cy="130" r="34"/><circle cx="200" cy="280" r="40"/></g>
<g fill="#3e63dd"><circle cx="120" cy="130" r="14"/><circle cx="280" cy="130" r="14"/><circle cx="200" cy="280" r="17"/></g>
</svg>'''


def waveform_svg():
    pts = " ".join(f"{x},{100 + 60 * math.sin(x / 18) * math.exp(-((x - 300) / 220) ** 2)}" for x in range(0, 601, 4))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="600" height="200" viewBox="0 0 600 200">
<rect width="600" height="200" rx="20" fill="#0d2847"/>
<polyline points="{pts}" fill="none" stroke="#70b8ff" stroke-width="4"/>
<polyline points="{pts}" fill="none" stroke="#70b8ff" stroke-width="14" stroke-opacity="0.18"/>
</svg>'''
