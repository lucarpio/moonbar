"""Process Nano Banana renders (converted to PNG) into silky-smooth 32-bit BGRA TGA assets for Moonbar.

Uses only Python 3 standard library (no Pillow required).
Reads:
  --moon-png    <path>   Square crescent moon on pure #000000 black background (1024x1024)
  --energy-png  <path>   Horizontal cosmic violet-magenta nebula bar fill
Outputs to --out (default: ../Media):
  MoonActive.tga    (128x128) - Supersampled smooth painterly lunar crescent (no mip aliasing)
  MoonGlow.tga      (128x128) - Padded 1.55x silky electric violet outer glow aura (ADD)
  MoonInactive.tga  (128x128) - Pixel-aligned dark obsidian crescent with continuous silver rim
  MoonFlash.tga     (128x128) - Crisp radial lavender-white star flare (ADD)
  EnergyFill.tga    (512x64)  - High-contrast tintable cosmic nebula energy bar fill
  EnergyGlow.tga    (512x64)  - Additive glowing central arcane beam + cosmic sparkles (ADD)
  EnergySpark.tga   (64x64)   - Bright vertical lilac-white flare spark (ADD)
And optional composite preview PNG via --preview <path>.
"""

import argparse
import math
import os
import struct
import zlib


def clamp(v, lo=0.0, hi=1.0):
    if v < lo:
        return lo
    if v > hi:
        return hi
    return v


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(e0, e1, x):
    if e1 == e0:
        return 0.0 if x < e0 else 1.0
    t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# --- Minimal full PNG decoder (8-bit RGB/RGBA/Gray/GrayA, all 5 filter types) ---

def paeth(a, b, c):
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def read_png_rgba(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG file: {path}")

    pos = 8
    width = height = bit_depth = color_type = 0
    idat_chunks = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        ctype = data[pos + 4:pos + 8]
        cdata = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(">IIBBBBB", cdata)
            if bit_depth != 8 or interlace != 0:
                raise ValueError(f"Unsupported PNG format (bit_depth={bit_depth}, interlace={interlace})")
        elif ctype == b"IDAT":
            idat_chunks.append(cdata)
        elif ctype == b"IEND":
            break

    bpp_map = {0: 1, 2: 3, 4: 2, 6: 4}
    if color_type not in bpp_map:
        raise ValueError(f"Unsupported PNG color_type={color_type}")
    bpp = bpp_map[color_type]
    stride = width * bpp

    raw = zlib.decompress(b"".join(idat_chunks))
    recon = bytearray(height * stride)
    src_off = 0
    for y in range(height):
        filt = raw[src_off]
        src_off += 1
        row_off = y * stride
        prev_off = row_off - stride
        for x in range(stride):
            val = raw[src_off + x]
            a = recon[row_off + x - bpp] if x >= bpp else 0
            b = recon[prev_off + x] if y > 0 else 0
            c = recon[prev_off + x - bpp] if (y > 0 and x >= bpp) else 0
            if filt == 0:
                out = val
            elif filt == 1:
                out = (val + a) & 0xFF
            elif filt == 2:
                out = (val + b) & 0xFF
            elif filt == 3:
                out = (val + ((a + b) >> 1)) & 0xFF
            elif filt == 4:
                out = (val + paeth(a, b, c)) & 0xFF
            else:
                raise ValueError(f"Unknown PNG filter {filt}")
            recon[row_off + x] = out
        src_off += stride

    rgba = bytearray(width * height * 4)
    if color_type == 6:
        rgba[:] = recon
    elif color_type == 2:
        for i in range(width * height):
            rgba[i * 4] = recon[i * 3]
            rgba[i * 4 + 1] = recon[i * 3 + 1]
            rgba[i * 4 + 2] = recon[i * 3 + 2]
            rgba[i * 4 + 3] = 255
    elif color_type == 4:
        for i in range(width * height):
            g = recon[i * 2]
            rgba[i * 4] = g
            rgba[i * 4 + 1] = g
            rgba[i * 4 + 2] = g
            rgba[i * 4 + 3] = recon[i * 2 + 1]
    elif color_type == 0:
        for i in range(width * height):
            g = recon[i]
            rgba[i * 4] = g
            rgba[i * 4 + 1] = g
            rgba[i * 4 + 2] = g
            rgba[i * 4 + 3] = 255
    return width, height, bytes(rgba)


def write_tga(path, width, height, rgba_bytes):
    """Write uncompressed 32-bit BGRA TGA, top-to-bottom origin (descriptor 0x28)."""
    header = struct.pack(
        "<BBBHHBHHHHBB",
        0, 0, 2,
        0, 0, 0,
        0, 0,
        width, height,
        32, 0x28,
    )
    out = bytearray(width * height * 4)
    for i in range(0, len(rgba_bytes), 4):
        out[i] = rgba_bytes[i + 2]
        out[i + 1] = rgba_bytes[i + 1]
        out[i + 2] = rgba_bytes[i]
        out[i + 3] = rgba_bytes[i + 3]
    with open(path, "wb") as f:
        f.write(header)
        f.write(out)


def write_png(path, width, height, rgba_bytes):
    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw.extend(rgba_bytes[y * stride:(y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", idat))
        f.write(chunk(b"IEND", b""))


def crop_and_resize_rgba(src, sw, sh, sx0, sy0, sx1, sy1, dw, dh):
    """High-quality area-averaged / bilinear crop-and-resize using premultiplied alpha."""
    dst = bytearray(dw * dh * 4)
    cw = max(1.0, float(sx1 - sx0))
    ch = max(1.0, float(sy1 - sy0))
    scale_x = cw / dw
    scale_y = ch / dh
    ss_x = max(1, min(6, int(math.ceil(scale_x))))
    ss_y = max(1, min(6, int(math.ceil(scale_y))))
    inv = 1.0 / (ss_x * ss_y)

    for dy in range(dh):
        for dx in range(dw):
            pr = pg = pb = pa = 0.0
            for oy in range(ss_y):
                fy_src = sy0 + (dy + (oy + 0.5) / ss_y) * scale_y - 0.5
                y0 = int(math.floor(fy_src))
                y1 = y0 + 1
                wy = fy_src - y0
                y0c = 0 if y0 < 0 else (sh - 1 if y0 >= sh else y0)
                y1c = 0 if y1 < 0 else (sh - 1 if y1 >= sh else y1)
                for ox in range(ss_x):
                    fx_src = sx0 + (dx + (ox + 0.5) / ss_x) * scale_x - 0.5
                    x0 = int(math.floor(fx_src))
                    x1 = x0 + 1
                    wx = fx_src - x0
                    x0c = 0 if x0 < 0 else (sw - 1 if x0 >= sw else x0)
                    x1c = 0 if x1 < 0 else (sw - 1 if x1 >= sw else x1)

                    i00 = (y0c * sw + x0c) * 4
                    i10 = (y0c * sw + x1c) * 4
                    i01 = (y1c * sw + x0c) * 4
                    i11 = (y1c * sw + x1c) * 4

                    w00 = (1.0 - wx) * (1.0 - wy)
                    w10 = wx * (1.0 - wy)
                    w01 = (1.0 - wx) * wy
                    w11 = wx * wy

                    a00 = src[i00 + 3] / 255.0
                    a10 = src[i10 + 3] / 255.0
                    a01 = src[i01 + 3] / 255.0
                    a11 = src[i11 + 3] / 255.0

                    pa += (a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11)
                    pr += (src[i00] * a00 * w00 + src[i10] * a10 * w10 + src[i01] * a01 * w01 + src[i11] * a11 * w11) / 255.0
                    pg += (src[i00 + 1] * a00 * w00 + src[i10 + 1] * a10 * w10 + src[i01 + 1] * a01 * w01 + src[i11 + 1] * a11 * w11) / 255.0
                    pb += (src[i00 + 2] * a00 * w00 + src[i10 + 2] * a10 * w10 + src[i01 + 2] * a01 * w01 + src[i11 + 2] * a11 * w11) / 255.0

            pa *= inv
            if pa > 0.0005:
                r = clamp(pr * inv / pa)
                g = clamp(pg * inv / pa)
                b = clamp(pb * inv / pa)
            else:
                r = g = b = 0.0
            di = (dy * dw + dx) * 4
            dst[di] = int(round(r * 255.0))
            dst[di + 1] = int(round(g * 255.0))
            dst[di + 2] = int(round(b * 255.0))
            dst[di + 3] = int(round(clamp(pa) * 255.0))
    return bytes(dst)


def gaussian_blur_1ch(src, width, height, sigma):
    radius = max(1, int(math.ceil(sigma * 2.5)))
    weights = [math.exp(-(k * k) / (2.0 * sigma * sigma)) for k in range(-radius, radius + 1)]
    wsum = sum(weights)
    weights = [w / wsum for w in weights]

    tmp = [0.0] * (width * height)
    for y in range(height):
        row = y * width
        for x in range(width):
            acc = 0.0
            for k in range(-radius, radius + 1):
                sx = x + k
                if 0 <= sx < width:
                    acc += src[row + sx] * weights[k + radius]
            tmp[row + x] = acc

    dst = [0.0] * (width * height)
    for y in range(height):
        for x in range(width):
            acc = 0.0
            for k in range(-radius, radius + 1):
                sy = y + k
                if 0 <= sy < height:
                    acc += tmp[sy * width + x] * weights[k + radius]
            dst[y * width + x] = acc
    return dst


def morph_filter_1ch(src, width, height, radius, mode="erode"):
    """Separable circular-ish min (erode) or max (dilate) filter using fast 2-pass box."""
    # Two-pass square filter with radius r, approximated nicely when paired with Gaussian AA
    tmp = [0.0] * (width * height)
    is_max = (mode == "dilate")
    for y in range(height):
        row = y * width
        for x in range(width):
            x0 = max(0, x - radius)
            x1 = min(width - 1, x + radius)
            val = src[row + x0]
            if is_max:
                for sx in range(x0 + 1, x1 + 1):
                    v = src[row + sx]
                    if v > val:
                        val = v
            else:
                for sx in range(x0 + 1, x1 + 1):
                    v = src[row + sx]
                    if v < val:
                        val = v
            tmp[row + x] = val

    dst = [0.0] * (width * height)
    for y in range(height):
        y0 = max(0, y - radius)
        y1 = min(height - 1, y + radius)
        row = y * width
        for x in range(width):
            val = tmp[y0 * width + x]
            if is_max:
                for sy in range(y0 + 1, y1 + 1):
                    v = tmp[sy * width + x]
                    if v > val:
                        val = v
            else:
                for sy in range(y0 + 1, y1 + 1):
                    v = tmp[sy * width + x]
                    if v < val:
                        val = v
            dst[row + x] = val
    return dst


def circular_erode_1ch(src, width, height, radius):
    """Exact circular morphological erosion for crisp rounded rim thickness."""
    offsets = []
    r2 = radius * radius
    # Sub-sample ring/disk sparsely for fast runtime at high res (step=2 on large radii)
    step = 2 if radius >= 10 else 1
    for dy in range(-radius, radius + 1, step):
        for dx in range(-radius, radius + 1, step):
            if dx * dx + dy * dy <= r2:
                offsets.append((dx, dy))

    dst = [0.0] * (width * height)
    for y in range(height):
        row = y * width
        for x in range(width):
            if src[row + x] <= 0.01:
                continue
            m = 1.0
            for dx, dy in offsets:
                sx = x + dx
                sy = y + dy
                if sx < 0 or sx >= width or sy < 0 or sy >= height:
                    m = 0.0
                    break
                val = src[sy * width + sx]
                if val < m:
                    m = val
                    if m <= 0.02:
                        break
            dst[row + x] = m
    return dst


def extract_moon_tiers(moon_png, sizes=(128, 64, 32), glow_scale=1.55):
    """Extract silky-smooth pre-filtered mip-tier TGAs directly from the 1024x1024 source.

    Returns dict: { size: (moon_active, moon_glow, moon_inactive) }.
    Because WoW does not auto-generate mipmaps for uncompressed TGAs, supplying
    128, 64, and 32 tiers keeps small moons razor-smooth with zero aliasing.
    """
    sw, sh, src = read_png_rgba(moon_png)

    raw_mask = [0.0] * (sw * sh)
    glow_rgb_raw = bytearray(sw * sh * 4)

    for y in range(sh):
        for x in range(sw):
            i = (y * sw + x) * 4
            r = src[i] / 255.0
            g = src[i + 1] / 255.0
            b = src[i + 2] / 255.0
            mx = max(r, g, b)
            lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

            body_score = lum * 0.58 + g * 0.52
            raw_mask[y * sw + x] = smoothstep(0.30, 0.46, body_score)

            glow_a = smoothstep(0.015, 0.42, mx)
            glow_rgb_raw[i] = src[i]
            glow_rgb_raw[i + 1] = src[i + 1]
            glow_rgb_raw[i + 2] = src[i + 2]
            glow_rgb_raw[i + 3] = int(round(glow_a * 255.0))

    closed = morph_filter_1ch(morph_filter_1ch(raw_mask, sw, sh, 2, "dilate"), sw, sh, 2, "erode")
    smooth_blur = gaussian_blur_1ch(closed, sw, sh, 3.6)
    body_mask = [smoothstep(0.42, 0.62, v) for v in smooth_blur]

    min_x, max_x = sw, 0
    min_y, max_y = sh, 0
    for y in range(sh):
        row = y * sw
        for x in range(sw):
            if body_mask[row + x] > 0.25:
                if x < min_x: min_x = x
                if x > max_x: max_x = x
                if y < min_y: min_y = y
                if y > max_y: max_y = y

    if max_x <= min_x or max_y <= min_y:
        raise ValueError("Could not detect crescent moon body in moon_active_raw.png")

    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    cx = (min_x + max_x + 1) * 0.5
    cy = (min_y + max_y + 1) * 0.5
    body_span = max(bw, bh)
    active_crop = body_span / 0.80

    ax0 = cx - active_crop * 0.5
    ay0 = cy - active_crop * 0.5
    ax1 = cx + active_crop * 0.5
    ay1 = cy + active_crop * 0.5

    # Full-res MoonActive buffer
    inner_erode_active = gaussian_blur_1ch(circular_erode_1ch(body_mask, sw, sh, 10), sw, sh, 4.0)
    active_src = bytearray(sw * sh * 4)
    for y in range(sh):
        row = y * sw
        for x in range(sw):
            idx = row + x
            a = body_mask[idx]
            if a <= 0.002:
                continue
            i = idx * 4
            r = src[i] / 255.0
            g = src[i + 1] / 255.0
            b = src[i + 2] / 255.0
            edge_polish = clamp(1.0 - inner_erode_active[idx], 0.0, 1.0) * 0.28
            active_src[i] = int(round(clamp(r * 1.04 + edge_polish * 0.86) * 255.0))
            active_src[i + 1] = int(round(clamp(g * 1.04 + edge_polish * 0.90) * 255.0))
            active_src[i + 2] = int(round(clamp(b * 1.06 + edge_polish * 1.00) * 255.0))
            active_src[i + 3] = int(round(a * 255.0))
    active_src = bytes(active_src)

    def build_inactive_src(rim_fraction):
        rim_px = max(14, int(round(body_span * rim_fraction)))
        inner_solid = circular_erode_1ch(body_mask, sw, sh, rim_px)
        inner_solid_aa = gaussian_blur_1ch(inner_solid, sw, sh, 3.8)
        outer_aa = gaussian_blur_1ch(body_mask, sw, sh, 2.5)
        buf = bytearray(sw * sh * 4)
        for y in range(sh):
            ny = (y - ay0) / active_crop
            row = y * sw
            for x in range(sw):
                idx = row + x
                a = body_mask[idx]
                ao = outer_aa[idx]
                out_a = clamp(max(a * 0.88, ao * 0.92), 0.0, 1.0)
                if out_a <= 0.002:
                    continue
                nx = (x - ax0) / active_crop
                sheen = 0.82 + 0.28 * (1.0 - smoothstep(0.08, 0.92, ny * 0.72 + nx * 0.28))
                outer_edge = clamp((ao - a) * 2.4, 0.0, 1.0)
                rim_band = a * clamp(1.0 - smoothstep(0.15, 0.85, inner_solid_aa[idx]), 0.0, 1.0)
                rim_mix = clamp(max(outer_edge * 0.92, rim_band * 0.94), 0.0, 1.0)
                cr, cg, cb = 0.035, 0.030, 0.058
                rr = clamp(0.70 * sheen)
                rg = clamp(0.68 * sheen)
                rb = clamp(0.84 * sheen)
                i = idx * 4
                buf[i] = int(round(clamp(lerp(cr, rr, rim_mix)) * 255.0))
                buf[i + 1] = int(round(clamp(lerp(cg, rg, rim_mix)) * 255.0))
                buf[i + 2] = int(round(clamp(lerp(cb, rb, rim_mix)) * 255.0))
                buf[i + 3] = int(round(out_a * 255.0))
        return bytes(buf)

    inactive_src_std = build_inactive_src(0.036)
    # Slightly fuller rim on 32x32 tier so ~1.5px metallic rim stays crisp & unbroken at 14-21px on screen
    inactive_src_tiny = build_inactive_src(0.056)

    # Full-res glow crop bounds
    glow_crop = active_crop * glow_scale
    gx0 = cx - glow_crop * 0.5
    gy0 = cy - glow_crop * 0.5
    gx1 = cx + glow_crop * 0.5
    gy1 = cy + glow_crop * 0.5

    mask_src = bytearray(sw * sh * 4)
    for idx in range(sw * sh):
        v = int(round(body_mask[idx] * 255.0))
        i = idx * 4
        mask_src[i] = mask_src[i + 1] = mask_src[i + 2] = mask_src[i + 3] = v
    mask_src = bytes(mask_src)
    glow_rgb_bytes = bytes(glow_rgb_raw)

    # Build base glow at max(sizes) (128), then cleanly downsample smaller glow tiers
    base_sz = max(sizes)
    raw_glow_base = crop_and_resize_rgba(glow_rgb_bytes, sw, sh, gx0, gy0, gx1, gy1, base_sz, base_sz)
    padded_mask_rgba = crop_and_resize_rgba(mask_src, sw, sh, gx0, gy0, gx1, gy1, base_sz, base_sz)
    pmask = [padded_mask_rgba[i * 4 + 3] / 255.0 for i in range(base_sz * base_sz)]

    g_tight = gaussian_blur_1ch(pmask, base_sz, base_sz, 2.8)
    g_mid = gaussian_blur_1ch(pmask, base_sz, base_sz, 7.2)
    g_wide = gaussian_blur_1ch(pmask, base_sz, base_sz, 13.5)

    glow_base = bytearray(base_sz * base_sz * 4)
    for y in range(base_sz):
        v = (y + 0.5) / base_sz * 2.0 - 1.0
        for x in range(base_sz):
            u = (x + 0.5) / base_sz * 2.0 - 1.0
            idx = y * base_sz + x
            i = idx * 4
            edge_box = max(abs(u), abs(v))
            edge_r = math.hypot(u, v)
            border_fade = (1.0 - smoothstep(0.72, 0.99, edge_r)) * (1.0 - smoothstep(0.84, 0.99, edge_box))
            raw_a = raw_glow_base[i + 3] / 255.0
            bloom_a = clamp(g_tight[idx] * 0.92 + g_mid[idx] * 1.18 + g_wide[idx] * 0.88, 0.0, 1.0)
            intensity = clamp((bloom_a * 0.84 + raw_a * 0.42) * border_fade, 0.0, 1.0)
            core = clamp(g_tight[idx] * 1.1, 0.0, 1.0)
            glow_base[i] = int(round(lerp(0.82, 1.00, core) * 255.0))
            glow_base[i + 1] = int(round(lerp(0.62, 0.92, core) * 255.0))
            glow_base[i + 2] = 255
            glow_base[i + 3] = int(round(intensity * 255.0))
    glow_base = bytes(glow_base)

    tiers = {}
    for sz in sizes:
        m_act = crop_and_resize_rgba(active_src, sw, sh, ax0, ay0, ax1, ay1, sz, sz)
        inact_src = inactive_src_tiny if sz <= 32 else inactive_src_std
        m_inact = crop_and_resize_rgba(inact_src, sw, sh, ax0, ay0, ax1, ay1, sz, sz)
        if sz == base_sz:
            m_glow = glow_base
        else:
            m_glow = crop_and_resize_rgba(glow_base, base_sz, base_sz, 0, 0, base_sz, base_sz, sz, sz)
        tiers[sz] = (m_act, m_glow, m_inact)

    return tiers


def process_energy_assets(energy_png, out_w=512, out_h=64):
    """Extract high-contrast cosmic EnergyFill + additive glowing EnergyGlow beam/sparkles."""
    sw, sh, src = read_png_rgba(energy_png)

    # Crop central 46% vertically where the bright swirling core beam & nebula live
    y0 = sh * 0.27
    y1 = sh * 0.73
    cropped = crop_and_resize_rgba(src, sw, sh, 0, y0, sw, y1, out_w, out_h)

    fill_out = bytearray(out_w * out_h * 4)
    glow_out = bytearray(out_w * out_h * 4)

    for y in range(out_h):
        ny = (y + 0.5) / out_h  # 0..1
        cy = abs(ny - 0.5) * 2.0  # 0 (center) .. 1 (top/bottom edges)
        v_core_fade = 1.0 - smoothstep(0.35, 1.0, cy)

        for x in range(out_w):
            i = (y * out_w + x) * 4
            r = cropped[i] / 255.0
            g = cropped[i + 1] / 255.0
            b = cropped[i + 2] / 255.0

            lum = 0.24 * r + 0.36 * g + 0.40 * b

            # Preserve DRAMATIC contrast in EnergyFill (deep shadows -> glowing center beam)
            # so nebula swirls pop crisply even at WoW's compact 10-12px ManaBar height!
            contrast = smoothstep(0.06, 0.78, lum)
            # Subtle S-curve boost while keeping dark background veins clearly dark (~0.14)
            base_v = 0.14 + 0.86 * (contrast ** 1.12)

            # Slight tint retention so Nano Banana's fuchsia/indigo variation feels rich while staying tintable
            fr = clamp(lerp(base_v, clamp(r * 1.18), 0.26))
            fg = clamp(lerp(base_v * 0.88, clamp(g * 1.05), 0.20))
            fb = clamp(lerp(min(1.0, base_v * 1.08), clamp(b * 1.22), 0.28))

            fill_out[i] = int(round(fr * 255.0))
            fill_out[i + 1] = int(round(fg * 255.0))
            fill_out[i + 2] = int(round(fb * 255.0))
            fill_out[i + 3] = 255

            # Extract bright central energy stream + luminous cosmic sparkles for ADD overlay
            beam = smoothstep(0.38, 0.90, lum)
            hot_core = smoothstep(0.62, 0.98, lum)
            sparkle_alpha = clamp((beam * 0.85 + hot_core * 0.65) * (0.45 + 0.55 * v_core_fade), 0.0, 1.0)
            # Add a subtle horizontal center sheen right down the middle of the bar
            center_sheen = math.exp(-((cy * cy) / (2.0 * 0.24 * 0.24))) * 0.34
            ga = clamp(sparkle_alpha + center_sheen, 0.0, 1.0)

            gr = lerp(0.88, 1.00, hot_core)
            gg = lerp(0.58, 0.94, hot_core)
            gb = 1.00

            glow_out[i] = int(round(gr * 255.0))
            glow_out[i + 1] = int(round(gg * 255.0))
            glow_out[i + 2] = int(round(gb * 255.0))
            glow_out[i + 3] = int(round(ga * 255.0))

    return bytes(fill_out), bytes(glow_out)


def generate_moon_flash(size=128):
    buf = bytearray(size * size * 4)
    ang = math.radians(18.0)
    ca, sa = math.cos(ang), math.sin(ang)
    for y in range(size):
        v = (y + 0.5) / size * 2.0 - 1.0
        for x in range(size):
            u = (x + 0.5) / size * 2.0 - 1.0
            r_dist = math.hypot(u, v)
            if r_dist > 0.98:
                continue
            core = math.exp(-(r_dist * r_dist) / (2.0 * 0.14 * 0.14))
            halo = math.exp(-(r_dist * r_dist) / (2.0 * 0.30 * 0.30)) * 0.50
            ru = u * ca - v * sa
            rv = u * sa + v * ca
            ray_x = math.exp(-(rv * rv) / (2.0 * 0.026 * 0.026)) * math.exp(-abs(ru) / 0.42)
            ray_y = math.exp(-(ru * ru) / (2.0 * 0.026 * 0.026)) * math.exp(-abs(rv) / 0.42)
            border_fade = 1.0 - smoothstep(0.65, 0.98, r_dist)
            intensity = clamp((core + halo + (ray_x + ray_y) * 0.58) * border_fade, 0.0, 1.0)
            cr = lerp(0.84, 1.0, core)
            cg = lerp(0.76, 1.0, core)
            i = (y * size + x) * 4
            buf[i] = int(round(cr * 255.0))
            buf[i + 1] = int(round(cg * 255.0))
            buf[i + 2] = 255
            buf[i + 3] = int(round(intensity * 255.0))
    return bytes(buf)


def generate_energy_spark(width=64, height=64):
    buf = bytearray(width * height * 4)
    for y in range(height):
        ny = (y + 0.5) / height * 2.0 - 1.0
        v_fade = 1.0 - smoothstep(0.32, 0.98, abs(ny))
        v_core = math.exp(-(ny * ny) / (2.0 * 0.44 * 0.44))
        for x in range(width):
            nx = (x + 0.5) / width * 2.0 - 1.0
            h_fade = 1.0 - smoothstep(0.45, 0.98, abs(nx))
            core = math.exp(-(nx * nx) / (2.0 * 0.075 * 0.075)) * v_core
            bloom = math.exp(-(nx * nx) / (2.0 * 0.28 * 0.28)) * v_fade * 0.78
            intensity = clamp((core * 1.25 + bloom) * h_fade * v_fade, 0.0, 1.0)
            hot = clamp(core * 1.15, 0.0, 1.0)
            r = lerp(0.88, 1.00, hot)
            g = lerp(0.60, 0.96, hot)
            i = (y * width + x) * 4
            buf[i] = int(round(r * 255.0))
            buf[i + 1] = int(round(g * 255.0))
            buf[i + 2] = 255
            buf[i + 3] = int(round(intensity * 255.0))
    return bytes(buf)


def blend_over(dst, dw, dh, src, sw, sh, dx, dy, tint=(1.0, 1.0, 1.0), alpha_mul=1.0, additive=False):
    tr, tg, tb = tint
    for y in range(sh):
        ty = dy + y
        if ty < 0 or ty >= dh:
            continue
        for x in range(sw):
            tx = dx + x
            if tx < 0 or tx >= dw:
                continue
            si = (y * sw + x) * 4
            sa = (src[si + 3] / 255.0) * alpha_mul
            if sa <= 0.001:
                continue
            sr = (src[si] / 255.0) * tr
            sg = (src[si + 1] / 255.0) * tg
            sb = (src[si + 2] / 255.0) * tb
            di = (ty * dw + tx) * 4
            dr = dst[di] / 255.0
            dg = dst[di + 1] / 255.0
            db = dst[di + 2] / 255.0
            if additive:
                nr = clamp(dr + sr * sa)
                ng = clamp(dg + sg * sa)
                nb = clamp(db + sb * sa)
            else:
                nr = dr * (1.0 - sa) + sr * sa
                ng = dg * (1.0 - sa) + sg * sa
                nb = db * (1.0 - sa) + sb * sa
            dst[di] = int(round(nr * 255.0))
            dst[di + 1] = int(round(ng * 255.0))
            dst[di + 2] = int(round(nb * 255.0))
            dst[di + 3] = 255


def fill_rect(dst, dw, dh, x0, y0, x1, y1, r, g, b, a=1.0):
    for y in range(max(0, y0), min(dh, y1)):
        for x in range(max(0, x0), min(dw, x1)):
            di = (y * dw + x) * 4
            dr, dg, db = dst[di] / 255.0, dst[di + 1] / 255.0, dst[di + 2] / 255.0
            dst[di] = int(round(lerp(dr, r, a) * 255.0))
            dst[di + 1] = int(round(lerp(dg, g, a) * 255.0))
            dst[di + 2] = int(round(lerp(db, b, a) * 255.0))
            dst[di + 3] = 255


def draw_moon_row(canvas, pw, ph, cx_start, cy, spacing, moon_sz, active, glow, inactive, flash, m_size=128):
    glow_sz = int(round(moon_sz * 1.55))
    flash_sz = int(round(moon_sz * 1.35))
    active_r = crop_and_resize_rgba(active, m_size, m_size, 0, 0, m_size, m_size, moon_sz, moon_sz)
    glow_r = crop_and_resize_rgba(glow, m_size, m_size, 0, 0, m_size, m_size, glow_sz, glow_sz)
    inactive_r = crop_and_resize_rgba(inactive, m_size, m_size, 0, 0, m_size, m_size, moon_sz, moon_sz)
    flash_r = crop_and_resize_rgba(flash, 128, 128, 0, 0, 128, 128, flash_sz, flash_sz)

    for i in range(5):
        cx = int(round(cx_start + i * spacing))
        blend_over(canvas, pw, ph, inactive_r, moon_sz, moon_sz,
                   cx - moon_sz // 2, cy - moon_sz // 2)
        if i < 4:
            blend_over(canvas, pw, ph, glow_r, glow_sz, glow_sz,
                       cx - glow_sz // 2, cy - glow_sz // 2,
                       tint=(0.58, 0.28, 1.00), alpha_mul=0.95, additive=True)
            blend_over(canvas, pw, ph, active_r, moon_sz, moon_sz,
                       cx - moon_sz // 2, cy - moon_sz // 2,
                       tint=(0.94, 0.95, 1.00), alpha_mul=1.0)
            if i == 3:
                blend_over(canvas, pw, ph, flash_r, flash_sz, flash_sz,
                           cx - flash_sz // 2, cy - flash_sz // 2,
                           tint=(0.86, 0.68, 1.00), alpha_mul=0.45, additive=True)


def draw_energy_bar(canvas, pw, ph, bx, by, bw, bh, fill, e_glow, spark):
    fill_rect(canvas, pw, ph, bx - 2, by - 2, bx + bw + 2, by + bh + 2, 0.58, 0.52, 0.72, 1.0)
    fill_rect(canvas, pw, ph, bx, by, bx + bw, by + bh, 0.05, 0.02, 0.09, 1.0)

    fill_w = int(bw * 0.85)
    fill_r = crop_and_resize_rgba(fill, 512, 64, 0, 0, 512, 64, bw, bh)
    glow_r = crop_and_resize_rgba(e_glow, 512, 64, 0, 0, 512, 64, bw, bh)
    fill_crop = bytearray(fill_w * bh * 4)
    glow_crop = bytearray(fill_w * bh * 4)
    for y in range(bh):
        fill_crop[y * fill_w * 4:(y + 1) * fill_w * 4] = fill_r[y * bw * 4:y * bw * 4 + fill_w * 4]
        glow_crop[y * fill_w * 4:(y + 1) * fill_w * 4] = glow_r[y * bw * 4:y * bw * 4 + fill_w * 4]

    blend_over(canvas, pw, ph, fill_crop, fill_w, bh, bx, by, tint=(0.72, 0.22, 1.00))
    blend_over(canvas, pw, ph, glow_crop, fill_w, bh, bx, by, tint=(0.93, 0.66, 1.00), alpha_mul=0.72, additive=True)

    sp_w, sp_h = max(16, int(bh * 1.4)), max(20, int(bh * 1.9))
    spark_r = crop_and_resize_rgba(spark, 64, 64, 0, 0, 64, 64, sp_w, sp_h)
    blend_over(canvas, pw, ph, spark_r, sp_w, sp_h,
               bx + fill_w - sp_w // 2, by + bh // 2 - sp_h // 2,
               tint=(0.96, 0.78, 1.00), additive=True)


def render_preview(out_path, tiers, flash, fill, e_glow, spark):
    """Show 2x zoomed horizontal row (128 tier), 28px strip (64 tier), and 16px tiny strip (32 tier)."""
    pw, ph = 540, 320
    canvas = bytearray(pw * ph * 4)
    for y in range(ph):
        ny = y / ph
        for x in range(pw):
            nx = x / pw
            wave = math.sin(nx * 14.0 + ny * 6.0) * 0.010 + math.cos(ny * 18.0 - nx * 9.0) * 0.008
            i = (y * pw + x) * 4
            canvas[i] = int(clamp(0.04 + wave) * 255)
            canvas[i + 1] = int(clamp(0.08 + wave * 1.2) * 255)
            canvas[i + 2] = int(clamp(0.10 + wave) * 255)
            canvas[i + 3] = 255

    # Mock TargetFrame bar stack + portrait (2x zoom)
    bar_x0, bar_x1, bar_top = 48, 320, 114
    fill_rect(canvas, pw, ph, bar_x0, bar_top, bar_x1, bar_top + 24, 0.36, 0.24, 0.06, 0.96)
    fill_rect(canvas, pw, ph, bar_x0, bar_top + 26, bar_x1, bar_top + 56, 0.14, 0.12, 0.10, 0.95)
    fill_rect(canvas, pw, ph, bar_x0 + 2, bar_top + 28, bar_x0 + 225, bar_top + 54, 0.14, 0.42, 0.12, 0.92)
    fill_rect(canvas, pw, ph, bar_x0, bar_top + 58, bar_x1, bar_top + 74, 0.09, 0.09, 0.12, 0.95)
    fill_rect(canvas, pw, ph, bar_x0 - 2, bar_top - 2, bar_x1 + 2, bar_top, 0.56, 0.44, 0.24, 1.0)
    fill_rect(canvas, pw, ph, bar_x0 - 2, bar_top + 74, bar_x1 + 2, bar_top + 76, 0.56, 0.44, 0.24, 1.0)
    fill_rect(canvas, pw, ph, bar_x0 - 2, bar_top - 2, bar_x0, bar_top + 76, 0.56, 0.44, 0.24, 1.0)
    fill_rect(canvas, pw, ph, bar_x1, bar_top - 2, bar_x1 + 2, bar_top + 76, 0.56, 0.44, 0.24, 1.0)

    # Portrait circle with non-overlapping 5-moon arc preview (scaled ~1.5x)
    pcx, pcy, pr_out, pr_in = 356, 150, 44, 36
    for y in range(pcy - pr_out - 2, pcy + pr_out + 3):
        for x in range(pcx - pr_out - 2, pcx + pr_out + 3):
            if 0 <= x < pw and 0 <= y < ph:
                d = math.hypot(x - pcx, y - pcy)
                i = (y * pw + x) * 4
                if d <= pr_in:
                    canvas[i], canvas[i + 1], canvas[i + 2] = 30, 26, 32
                elif d <= pr_out:
                    canvas[i], canvas[i + 1], canvas[i + 2] = 165, 22, 18

    # 128 tier horizontal row above bar (2x zoom = 64px moons)
    a128, g128, i128 = tiers[128]
    draw_moon_row(canvas, pw, ph, bar_x0 + 20, bar_top - 42, 58, 64, a128, g128, i128, flash, m_size=128)

    # Non-overlapping portrait arc (64 tier, 24px moons around portrait)
    a64, g64, i64 = tiers[64]
    p_sz = 24
    p_gsz = int(round(p_sz * 1.55))
    pa_r = crop_and_resize_rgba(a64, 64, 64, 0, 0, 64, 64, p_sz, p_sz)
    pg_r = crop_and_resize_rgba(g64, 64, 64, 0, 0, 64, 64, p_gsz, p_gsz)
    pi_r = crop_and_resize_rgba(i64, 64, 64, 0, 0, 64, 64, p_sz, p_sz)
    radius = 52
    step_rad = math.radians(29)
    center_rad = math.radians(22)
    for k in range(5):
        ang = center_rad - (k - 2.0) * step_rad
        cx = int(round(pcx + math.cos(ang) * radius))
        cy = int(round(pcy - math.sin(ang) * radius))
        blend_over(canvas, pw, ph, pi_r, p_sz, p_sz, cx - p_sz // 2, cy - p_sz // 2)
        if k < 4:
            blend_over(canvas, pw, ph, pg_r, p_gsz, p_gsz, cx - p_gsz // 2, cy - p_gsz // 2,
                       tint=(0.58, 0.28, 1.0), alpha_mul=0.95, additive=True)
            blend_over(canvas, pw, ph, pa_r, p_sz, p_sz, cx - p_sz // 2, cy - p_sz // 2,
                       tint=(0.94, 0.95, 1.0), alpha_mul=1.0)

    # Right-side 1:1 mip-tier comparison: 28px (64 tier) + 16px (32 tier) + 12px energy bar
    draw_moon_row(canvas, pw, ph, 412, 200, 27, 28, a64, g64, i64, flash, m_size=64)
    a32, g32, i32 = tiers[32]
    draw_moon_row(canvas, pw, ph, 424, 240, 18, 16, a32, g32, i32, flash, m_size=32)
    draw_energy_bar(canvas, pw, ph, 396, 266, 124, 12, fill, e_glow, spark)

    # 2x zoomed Energy Bar below TargetFrame
    draw_energy_bar(canvas, pw, ph, 48, 234, 320, 26, fill, e_glow, spark)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    write_png(out_path, pw, ph, bytes(canvas))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--moon-png", required=True)
    parser.add_argument("--energy-png", required=True)
    parser.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "Media"))
    parser.add_argument("--preview", default=None)
    args = parser.parse_args()

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    print("Processing pre-filtered moon mip tiers (128, 64, 32)...")
    tiers = extract_moon_tiers(args.moon_png, sizes=(128, 64, 32), glow_scale=1.55)
    for sz in (128, 64, 32):
        suffix = "" if sz == 128 else str(sz)
        m_act, m_glow, m_inact = tiers[sz]
        write_tga(os.path.join(out_dir, f"MoonActive{suffix}.tga"), sz, sz, m_act)
        write_tga(os.path.join(out_dir, f"MoonGlow{suffix}.tga"), sz, sz, m_glow)
        write_tga(os.path.join(out_dir, f"MoonInactive{suffix}.tga"), sz, sz, m_inact)

    print("Generating MoonFlash.tga...")
    moon_flash = generate_moon_flash(128)
    write_tga(os.path.join(out_dir, "MoonFlash.tga"), 128, 128, moon_flash)

    print("Processing high-contrast EnergyFill.tga & additive EnergyGlow.tga...")
    energy_fill, energy_glow = process_energy_assets(args.energy_png, out_w=512, out_h=64)
    write_tga(os.path.join(out_dir, "EnergyFill.tga"), 512, 64, energy_fill)
    write_tga(os.path.join(out_dir, "EnergyGlow.tga"), 512, 64, energy_glow)

    print("Generating EnergySpark.tga (64x64)...")
    energy_spark = generate_energy_spark(64, 64)
    write_tga(os.path.join(out_dir, "EnergySpark.tga"), 64, 64, energy_spark)

    if args.preview:
        print(f"Writing preview PNG to {args.preview}...")
        render_preview(args.preview, tiers, moon_flash, energy_fill, energy_glow, energy_spark)

    print(f"Done. Wrote 13 TGA textures to {out_dir}")


if __name__ == "__main__":
    main()
