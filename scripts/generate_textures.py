"""Generate procedural 32-bit BGRA TGA textures for Moonbar (WoW Forever).

Uses only Python 3 standard library (no Pillow required).
Outputs:
  Media/MoonActive.tga    (128x128) - Silver-lavender crescent moon with lunar surface detail
  Media/MoonGlow.tga      (128x128) - Soft crescent-conforming bloom (for ADD blend)
  Media/MoonInactive.tga  (128x128) - Dark translucent crescent with silver rim outline
  Media/MoonFlash.tga     (128x128) - Crisp radial star/flare burst for gain flash (ADD)
  Media/EnergyFill.tga    (256x32)  - Luminous grayscale cosmic nebula bar fill (tintable)
  Media/EnergySpark.tga   (32x64)   - Bright vertical edge spark fading cleanly on all borders (ADD)
And optionally a composite PNG preview if --preview <path> is given.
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


def smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 0.0 if x < edge0 else 1.0
    t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def hash2(ix, iy, seed=0):
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 16)) & 0xFFFFFFFF
    return n / 4294967295.0


def value_noise(x, y, seed=0):
    ix = math.floor(x)
    iy = math.floor(y)
    fx = x - ix
    fy = y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    a = hash2(ix, iy, seed)
    b = hash2(ix + 1, iy, seed)
    c = hash2(ix, iy + 1, seed)
    d = hash2(ix + 1, iy + 1, seed)
    return lerp(lerp(a, b, ux), lerp(c, d, ux), uy)


def fbm(x, y, octaves=4, seed=0):
    total = 0.0
    amp = 0.5
    freq = 1.0
    norm = 0.0
    for i in range(octaves):
        total += value_noise(x * freq, y * freq, seed + i * 31) * amp
        norm += amp
        freq *= 2.03
        amp *= 0.5
    return total / norm


def write_tga(path, width, height, rgba_bytes):
    """Write uncompressed 32-bit BGRA TGA, top-to-bottom origin (descriptor 0x28)."""
    header = struct.pack(
        "<BBBHHBHHHHBB",
        0,       # id length
        0,       # color map type
        2,       # uncompressed true-color image
        0, 0, 0, # color map spec
        0, 0,    # x/y origin
        width,
        height,
        32,      # bits per pixel
        0x28,    # 8-bit alpha + top-left origin
    )
    out = bytearray(width * height * 4)
    for i in range(0, len(rgba_bytes), 4):
        r = rgba_bytes[i]
        g = rgba_bytes[i + 1]
        b = rgba_bytes[i + 2]
        a = rgba_bytes[i + 3]
        out[i] = b
        out[i + 1] = g
        out[i + 2] = r
        out[i + 3] = a
    with open(path, "wb") as f:
        f.write(header)
        f.write(out)


def write_png(path, width, height, rgba_bytes):
    """Minimal pure-Python RGBA PNG writer."""
    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type None
        raw.extend(rgba_bytes[y * stride:(y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", idat))
        f.write(chunk(b"IEND", b""))


def crescent_sdf(u, v):
    """Signed distance field for a tilted crescent moon in [-1, 1] UV space.

    Negative values are inside the moon. Horns point toward upper-right
    to match the reference image silhouette.
    """
    angle = math.radians(-16.0)
    ca = math.cos(angle)
    sa = math.sin(angle)
    ru = u * ca - v * sa
    rv = u * sa + v * ca

    # Center visual mass inside texture canvas
    ru += 0.04
    rv -= 0.01

    # Outer disc radius & inner cutout disc (slightly bolder for small UI clarity)
    r_outer = 0.56
    r_inner = 0.44
    cx_in = 0.24
    cy_in = -0.105

    d_outer = math.hypot(ru, rv) - r_outer
    d_inner = math.hypot(ru - cx_in, rv - cy_in) - r_inner

    return max(d_outer, -d_inner)


def sample_moon_active(u, v):
    d = crescent_sdf(u, v)
    aa = 0.012
    cov = 1.0 - smoothstep(-aa, aa, d)
    if cov <= 0.001:
        return (0.0, 0.0, 0.0, 0.0)

    # Distance inside crescent for bevel/rim lighting
    depth = clamp(-d / 0.17, 0.0, 1.0)
    rim = 1.0 - smoothstep(0.0, 0.052, -d)

    # Soft lunar surface mottling & subtle craters
    n1 = fbm(u * 5.8 + 3.1, v * 5.8 + 1.7, octaves=4, seed=11)
    n2 = fbm(u * 11.5 - 2.3, v * 11.5 + 4.9, octaves=3, seed=29)
    lunar_tex = 0.78 + 0.28 * n1 + 0.12 * (n2 - 0.5)

    # Gradient: icy silver-white at upper/inner curve to luminous lavender-blue in outer belly
    grad_y = smoothstep(-0.55, 0.58, v + u * 0.20)
    base_r = lerp(0.96, 0.66, grad_y)
    base_g = lerp(0.97, 0.72, grad_y)
    base_b = 1.00

    belly_glow = smoothstep(0.0, 0.75, depth) * 0.18

    r = base_r * lunar_tex + rim * 0.34 + belly_glow
    g = base_g * lunar_tex + rim * 0.32 + belly_glow
    b = base_b * (0.95 + 0.14 * lunar_tex) + rim * 0.38 + belly_glow * 1.12

    inner_bevel = smoothstep(0.015, 0.068, -d)
    r *= lerp(1.06, 0.96 + 0.10 * n1, inner_bevel)
    g *= lerp(1.05, 0.95 + 0.10 * n1, inner_bevel)
    b *= lerp(1.08, 1.00 + 0.09 * n1, inner_bevel)

    return (clamp(r), clamp(g), clamp(b), cov)


def generate_moon_glow(width=128, height=128):
    """True multi-scale Gaussian Outer Glow from the crescent silhouette mask.

    Produces a dreamy, artifact-free violet aura identical to a Photoshop
    Outer Glow with no dark ring inside the cutout.
    """
    # Evaluate crescent at GLOW_SCALE so drawing MoonGlow at 1.48x overlay size
    # aligns the aura pixel-for-pixel with MoonActive while leaving generous bloom padding.
    glow_scale = 1.48
    mask = [0.0] * (width * height)
    for y in range(height):
        v = ((y + 0.5) / height) * 2.0 - 1.0
        for x in range(width):
            u = ((x + 0.5) / width) * 2.0 - 1.0
            d = crescent_sdf(u * glow_scale, v * glow_scale)
            mask[y * width + x] = 1.0 - smoothstep(-0.015, 0.015, d)

    def blur_1d(src, sigma, horizontal):
        radius = max(1, int(math.ceil(sigma * 2.6)))
        weights = [math.exp(-(k * k) / (2.0 * sigma * sigma)) for k in range(-radius, radius + 1)]
        wsum = sum(weights)
        weights = [w / wsum for w in weights]
        dst = [0.0] * (width * height)
        if horizontal:
            for y in range(height):
                row = y * width
                for x in range(width):
                    acc = 0.0
                    for k in range(-radius, radius + 1):
                        sx = x + k
                        if 0 <= sx < width:
                            acc += src[row + sx] * weights[k + radius]
                    dst[row + x] = acc
        else:
            for y in range(height):
                for x in range(width):
                    acc = 0.0
                    for k in range(-radius, radius + 1):
                        sy = y + k
                        if 0 <= sy < height:
                            acc += src[sy * width + x] * weights[k + radius]
                    dst[y * width + x] = acc
        return dst

    def gaussian_blur(src, sigma):
        return blur_1d(blur_1d(src, sigma, True), sigma, False)

    # Three-tier outer glow: crisp rim bloom + mid violet halo + soft wide atmosphere
    g_tight = gaussian_blur(mask, 3.8)
    g_mid = gaussian_blur(mask, 7.8)
    g_wide = gaussian_blur(mask, 15.0)

    buf = bytearray(width * height * 4)
    for y in range(height):
        v = ((y + 0.5) / height) * 2.0 - 1.0
        for x in range(width):
            u = ((x + 0.5) / width) * 2.0 - 1.0
            idx = y * width + x
            val = g_tight[idx] * 1.05 + g_mid[idx] * 1.25 + g_wide[idx] * 0.92

            # Clean fade before square edges so ADD blend never shows borders
            edge_box = max(abs(u), abs(v))
            edge_r = math.hypot(u, v)
            border_fade = (1.0 - smoothstep(0.72, 0.99, edge_r)) * (1.0 - smoothstep(0.84, 0.99, edge_box))

            intensity = clamp(val * border_fade, 0.0, 1.0)
            core = clamp(g_tight[idx] * 1.15, 0.0, 1.0)
            r = lerp(0.82, 1.00, core)
            g = lerp(0.62, 0.92, core)
            b = 1.00

            oi = idx * 4
            buf[oi] = int(round(r * 255.0))
            buf[oi + 1] = int(round(g * 255.0))
            buf[oi + 2] = int(round(b * 255.0))
            buf[oi + 3] = int(round(intensity * 255.0))
    return bytes(buf)


def sample_moon_inactive(u, v):
    d = crescent_sdf(u, v)
    aa = 0.012
    cov = 1.0 - smoothstep(-aa, aa, d)
    # Thin outer rim halo just on the border for crisp silhouette
    outer_rim = (1.0 - smoothstep(0.0, 0.022, abs(d))) * 0.92
    if cov <= 0.001 and outer_rim <= 0.001:
        return (0.0, 0.0, 0.0, 0.0)

    # Dark charcoal-violet inner body with subtle inner bevel shading
    bevel = smoothstep(0.0, 0.09, -d)
    inner_line = (1.0 - smoothstep(0.018, 0.052, abs(d + 0.036))) * 0.30

    r = lerp(0.18, 0.055, bevel)
    g = lerp(0.16, 0.045, bevel)
    b = lerp(0.24, 0.085, bevel)

    body_a = cov * 0.78

    # Silver-grey rim stroke
    rim_r, rim_g, rim_b = 0.56, 0.52, 0.66
    rim_mix = clamp(outer_rim * 0.72 + inner_line * cov, 0.0, 1.0)

    out_r = lerp(r, rim_r, rim_mix)
    out_g = lerp(g, rim_g, rim_mix)
    out_b = lerp(b, rim_b, rim_mix)
    out_a = clamp(max(body_a, outer_rim * 0.85), 0.0, 1.0)
    return (clamp(out_r), clamp(out_g), clamp(out_b), out_a)


def sample_moon_flash(u, v):
    r_dist = math.hypot(u, v)
    if r_dist > 0.98:
        return (0.0, 0.0, 0.0, 0.0)

    # Soft central burst + subtle 4-point celestial star rays
    core = math.exp(-r_dist * r_dist / (2.0 * 0.14 * 0.14))
    halo = math.exp(-r_dist * r_dist / (2.0 * 0.32 * 0.32)) * 0.48

    # Diagonal star rays tilted gently
    ang = math.radians(20.0)
    ru = u * math.cos(ang) - v * math.sin(ang)
    rv = u * math.sin(ang) + v * math.cos(ang)
    ray_x = math.exp(-(rv * rv) / (2.0 * 0.028 * 0.028)) * math.exp(-abs(ru) / 0.38)
    ray_y = math.exp(-(ru * ru) / (2.0 * 0.028 * 0.028)) * math.exp(-abs(rv) / 0.38)

    border_fade = 1.0 - smoothstep(0.65, 0.98, r_dist)
    intensity = clamp((core + halo + (ray_x + ray_y) * 0.55) * border_fade, 0.0, 1.0)

    cr = lerp(0.84, 1.0, core)
    cg = lerp(0.76, 1.0, core)
    cb = 1.0
    return (cr, cg, cb, intensity)


def render_supersampled(width, height, sampler, ss=4):
    """Render an image with ss x ss supersampling."""
    buf = bytearray(width * height * 4)
    inv_ss2 = 1.0 / (ss * ss)
    for y in range(height):
        for x in range(width):
            pr = pg = pb = pa = 0.0
            for sy in range(ss):
                v = ((y + (sy + 0.5) / ss) / height) * 2.0 - 1.0
                for sx in range(ss):
                    u = ((x + (sx + 0.5) / ss) / width) * 2.0 - 1.0
                    r, g, b, a = sampler(u, v)
                    # Premultiply RGB by alpha when averaging to avoid dark fringes
                    pr += r * a
                    pg += g * a
                    pb += b * a
                    pa += a
            pa *= inv_ss2
            if pa > 0.0005:
                inv_a = inv_ss2 / pa
                r = clamp(pr * inv_a)
                g = clamp(pg * inv_a)
                b = clamp(pb * inv_a)
            else:
                r = g = b = 0.0
            idx = (y * width + x) * 4
            buf[idx] = int(round(r * 255.0))
            buf[idx + 1] = int(round(g * 255.0))
            buf[idx + 2] = int(round(b * 255.0))
            buf[idx + 3] = int(round(clamp(pa) * 255.0))
    return bytes(buf)


def generate_energy_fill(width=256, height=32):
    """Generate a smooth, billowy grayscale cosmic nebula bar fill texture.

    Tinting this texture with any StatusBarColor (e.g. cosmic violet) produces
    a rich luminous energy stream with silky mist clouds and subtle depth.
    """
    buf = bytearray(width * height * 4)
    for y in range(height):
        ny = (y + 0.5) / height  # 0 (top) .. 1 (bottom)
        cy = (ny - 0.5) * 2.0    # -1 .. 1

        # Smooth glowing horizontal core band + gentle top specular highlight
        band = math.exp(-(cy * cy) / (2.0 * 0.72 * 0.72))
        top_sheen = math.exp(-((ny - 0.22) ** 2) / (2.0 * 0.18 * 0.18)) * 0.18
        edge_vig = 1.0 - smoothstep(0.62, 1.0, abs(cy)) * 0.28

        for x in range(width):
            nx = (x + 0.5) / width
            # Periodic horizontal coords so the texture wraps smoothly
            theta = nx * math.tau
            px = math.cos(theta) * 1.45 + 4.0
            py = math.sin(theta) * 1.45 + 4.0

            # Billowy horizontal domain-warped nebula clouds (no harsh diagonal streaks)
            warp_x = fbm(px * 1.15, py * 1.15 + cy * 0.55, octaves=3, seed=7)
            warp_y = fbm(px * 1.15 + 5.2, py * 1.15 - cy * 0.55, octaves=3, seed=13)
            clouds = fbm(px * 1.65 + (warp_x - 0.5) * 1.4, py * 1.65 + (warp_y - 0.5) * 1.2 + cy * 0.9, octaves=4, seed=19)
            mist = fbm(px * 2.8 + (warp_y - 0.5) * 0.8, py * 2.8 + cy * 0.65, octaves=3, seed=43)

            ribbon = smoothstep(0.26, 0.78, clouds)
            haze = smoothstep(0.40, 0.86, mist) * 0.24

            # Slightly brighten the right-side stream slightly for directional energy feel
            flow = 0.94 + 0.10 * math.sin(nx * math.tau - 1.2)
            lum = ((0.44 + 0.44 * ribbon + haze) * (0.74 + 0.34 * band) + top_sheen) * edge_vig * flow

            # Neutral-warm-white nebula with subtle magenta/violet channel balance
            r = clamp(lum * 1.02 + haze * 0.16)
            g = clamp(lum * 0.86 + top_sheen * 0.50 + haze * 0.08)
            b = clamp(lum * 1.08 + haze * 0.20)

            idx = (y * width + x) * 4
            buf[idx] = int(round(r * 255.0))
            buf[idx + 1] = int(round(g * 255.0))
            buf[idx + 2] = int(round(b * 255.0))
            buf[idx + 3] = 255
    return bytes(buf)


def generate_energy_spark(width=32, height=64):
    """Bright vertical lilac-white spark fading cleanly to alpha=0 on all 4 edges."""
    buf = bytearray(width * height * 4)
    for y in range(height):
        ny = (y + 0.5) / height * 2.0 - 1.0
        v_fade = (1.0 - smoothstep(0.35, 0.98, abs(ny)))
        v_core = math.exp(-(ny * ny) / (2.0 * 0.48 * 0.48))

        for x in range(width):
            nx = (x + 0.5) / width * 2.0 - 1.0
            h_fade = (1.0 - smoothstep(0.42, 0.98, abs(nx)))

            # Crisp bright vertical needle + soft violet outer bloom
            core = math.exp(-(nx * nx) / (2.0 * 0.10 * 0.10)) * v_core
            bloom = math.exp(-(nx * nx) / (2.0 * 0.34 * 0.34)) * v_fade * 0.68

            intensity = clamp((core * 1.15 + bloom) * h_fade * v_fade, 0.0, 1.0)
            hot = clamp(core * 1.1, 0.0, 1.0)
            r = lerp(0.84, 1.00, hot)
            g = lerp(0.56, 0.96, hot)
            b = 1.00

            idx = (y * width + x) * 4
            buf[idx] = int(round(r * 255.0))
            buf[idx + 1] = int(round(g * 255.0))
            buf[idx + 2] = int(round(b * 255.0))
            buf[idx + 3] = int(round(intensity * 255.0))
    return bytes(buf)


def blend_over(dst, dw, dh, src, sw, sh, dx, dy, tint=(1.0, 1.0, 1.0), alpha_mul=1.0, additive=False):
    """Blit RGBA buffer src onto dst with optional nearest/bilinear resize via exact coordinates."""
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


def resize_bilinear(src, sw, sh, dw, dh):
    dst = bytearray(dw * dh * 4)
    for y in range(dh):
        sy = (y + 0.5) * sh / dh - 0.5
        y0 = max(0, min(sh - 1, int(math.floor(sy))))
        y1 = min(sh - 1, y0 + 1)
        fy = clamp(sy - y0)
        for x in range(dw):
            sx = (x + 0.5) * sw / dw - 0.5
            x0 = max(0, min(sw - 1, int(math.floor(sx))))
            x1 = min(sw - 1, x0 + 1)
            fx = clamp(sx - x0)

            i00 = (y0 * sw + x0) * 4
            i10 = (y0 * sw + x1) * 4
            i01 = (y1 * sw + x0) * 4
            i11 = (y1 * sw + x1) * 4
            di = (y * dw + x) * 4
            for c in range(4):
                top = lerp(src[i00 + c], src[i10 + c], fx)
                bot = lerp(src[i01 + c], src[i11 + c], fx)
                dst[di + c] = int(round(clamp(lerp(top, bot, fy), 0.0, 255.0)))
    return bytes(dst)


def render_preview(out_path, active, glow, inactive, flash, fill, spark):
    pw, ph = 520, 230
    canvas = bytearray(pw * ph * 4)
    # Dark slate-violet textured backdrop matching WoW dungeon/night ground
    for y in range(ph):
        ny = y / ph
        for x in range(pw):
            nx = x / pw
            n = fbm(nx * 6.0, ny * 3.0, octaves=3, seed=99)
            r = lerp(0.08, 0.14, n)
            g = lerp(0.07, 0.12, n)
            b = lerp(0.11, 0.17, n)
            i = (y * pw + x) * 4
            canvas[i] = int(r * 255)
            canvas[i + 1] = int(g * 255)
            canvas[i + 2] = int(b * 255)
            canvas[i + 3] = 255

    # Draw 5 moons (4 active glowing + 1 inactive dark)
    moon_sz = 64
    glow_sz = int(round(moon_sz * 1.48))
    glow_r = resize_bilinear(glow, 128, 128, glow_sz, glow_sz)
    active_r = resize_bilinear(active, 128, 128, moon_sz, moon_sz)
    inactive_r = resize_bilinear(inactive, 128, 128, moon_sz, moon_sz)
    flash_r = resize_bilinear(flash, 128, 128, int(moon_sz * 1.25), int(moon_sz * 1.25))

    start_x = 64
    gap = 82
    base_y = 48
    for i in range(5):
        cx = start_x + i * gap + moon_sz // 2
        cy = base_y + moon_sz // 2
        if i < 4:
            blend_over(
                canvas, pw, ph, glow_r, glow_sz, glow_sz,
                cx - glow_sz // 2, cy - glow_sz // 2,
                tint=(0.56, 0.28, 1.00), alpha_mul=0.90, additive=True,
            )
            blend_over(
                canvas, pw, ph, active_r, moon_sz, moon_sz,
                cx - moon_sz // 2, cy - moon_sz // 2,
                tint=(0.92, 0.94, 1.00), alpha_mul=1.0,
            )
            if i == 3:
                fs = int(moon_sz * 1.25)
                blend_over(
                    canvas, pw, ph, flash_r, fs, fs,
                    cx - fs // 2, cy - fs // 2,
                    tint=(0.82, 0.62, 1.00), alpha_mul=0.45, additive=True,
                )
        else:
            blend_over(
                canvas, pw, ph, inactive_r, moon_sz, moon_sz,
                cx - moon_sz // 2, cy - moon_sz // 2,
                tint=(1.0, 1.0, 1.0), alpha_mul=1.0,
            )

    # Draw cosmic violet energy bar (85% full) with obsidian backdrop & edge spark
    bx, by, bw, bh = 60, 160, 400, 28
    for y in range(by - 2, by + bh + 2):
        for x in range(bx - 2, bx + bw + 2):
            i = (y * pw + x) * 4
            if x < bx or x >= bx + bw or y < by or y >= by + bh:
                # Subtle silver-lavender frame border
                canvas[i] = 148
                canvas[i + 1] = 136
                canvas[i + 2] = 178
                canvas[i + 3] = 255
            else:
                canvas[i] = 15
                canvas[i + 1] = 5
                canvas[i + 2] = 26
                canvas[i + 3] = 255

    fill_w = int(bw * 0.85)
    fill_r = resize_bilinear(fill, 256, 32, bw, bh)
    # Crop to 85%
    fill_crop = bytearray(fill_w * bh * 4)
    for y in range(bh):
        src_off = y * bw * 4
        dst_off = y * fill_w * 4
        fill_crop[dst_off:dst_off + fill_w * 4] = fill_r[src_off:src_off + fill_w * 4]

    blend_over(
        canvas, pw, ph, fill_crop, fill_w, bh, bx, by,
        tint=(0.66, 0.18, 0.98), alpha_mul=1.0,
    )

    spark_w, spark_h = 20, bh + 16
    spark_r = resize_bilinear(spark, 32, 64, spark_w, spark_h)
    blend_over(
        canvas, pw, ph, spark_r, spark_w, spark_h,
        bx + fill_w - spark_w // 2, by + bh // 2 - spark_h // 2,
        tint=(0.92, 0.70, 1.00), alpha_mul=1.0, additive=True,
    )

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    write_png(out_path, pw, ph, bytes(canvas))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "Media"))
    parser.add_argument("--preview", default=None)
    args = parser.parse_args()

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    print("Generating MoonActive.tga...")
    moon_active = render_supersampled(128, 128, sample_moon_active, ss=4)
    write_tga(os.path.join(out_dir, "MoonActive.tga"), 128, 128, moon_active)

    print("Generating MoonGlow.tga...")
    moon_glow = generate_moon_glow(128, 128)
    write_tga(os.path.join(out_dir, "MoonGlow.tga"), 128, 128, moon_glow)

    print("Generating MoonInactive.tga...")
    moon_inactive = render_supersampled(128, 128, sample_moon_inactive, ss=4)
    write_tga(os.path.join(out_dir, "MoonInactive.tga"), 128, 128, moon_inactive)

    print("Generating MoonFlash.tga...")
    moon_flash = render_supersampled(128, 128, sample_moon_flash, ss=3)
    write_tga(os.path.join(out_dir, "MoonFlash.tga"), 128, 128, moon_flash)

    print("Generating EnergyFill.tga...")
    energy_fill = generate_energy_fill(256, 32)
    write_tga(os.path.join(out_dir, "EnergyFill.tga"), 256, 32, energy_fill)

    print("Generating EnergySpark.tga...")
    energy_spark = generate_energy_spark(32, 64)
    write_tga(os.path.join(out_dir, "EnergySpark.tga"), 32, 64, energy_spark)

    if args.preview:
        print(f"Generating preview PNG at {args.preview}...")
        render_preview(
            args.preview,
            moon_active,
            moon_glow,
            moon_inactive,
            moon_flash,
            energy_fill,
            energy_spark,
        )

    print(f"Done. Wrote 6 TGA textures to {out_dir}")


if __name__ == "__main__":
    main()
