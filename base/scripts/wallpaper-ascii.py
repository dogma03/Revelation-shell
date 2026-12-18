"""Render a wallpaper as colored monospace glyphs with the source image’s hues."""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps, ImageStat


def render(source):
    image = ImageOps.exif_transpose(source).convert("RGB")
    width, height = image.size
    # Work on a bounded character grid even for ultra-wide wallpapers.
    cell = max(3, (max(width, height) + 639) // 640)
    cols = max(1, (width + cell - 1) // cell)
    rows = max(1, (height + 2 * cell - 1) // (2 * cell))
    grid = image.resize((cols, rows), Image.Resampling.BOX)
    glyph_width = min(8, cell)
    glyph_height = glyph_width * 2
    canvas = Image.new("RGB", (cols * glyph_width, rows * glyph_height), (8, 9, 12))
    font = ImageFont.load_default()
    ramp = " .:-=+*#%@"
    glyphs = []
    for char in ramp:
        mask = Image.new("L", (8, 16))
        ImageDraw.Draw(mask).text((0, 1), char, font=font, fill=255)
        bold = mask.filter(ImageFilter.MaxFilter(3))
        mask = ImageOps.autocontrast(bold.resize((glyph_width, glyph_height), Image.Resampling.LANCZOS))
        coverage = ImageStat.Stat(mask).mean[0] / 255
        glyphs.append((mask, coverage))
    for y in range(rows):
        for x in range(cols):
            rgb = grid.getpixel((x, y))
            light = (299 * rgb[0] + 587 * rgb[1] + 114 * rgb[2]) / 255000
            mask, coverage = glyphs[round(light ** 0.6 * (len(ramp) - 1))]
            left, top = x * glyph_width, y * glyph_height
            # Scale all three channels together to preserve the sampled hue.
            gain = min(1.85, 255 / max(1, max(rgb)))
            ink = tuple(round(channel * gain) for channel in rgb)
            # Balance the average cell color against the brighter strokes. Keep
            # a little contrast in highlights where the ink cannot get brighter.
            shade = min(0.92, max(0, (1 - coverage * gain) / (1 - coverage))) if coverage < 1 else 1
            if coverage == 0:
                shade = 1
            background = tuple(round(channel * shade) for channel in rgb)
            box = (left, top, left + glyph_width, top + glyph_height)
            canvas.paste(background, box)
            canvas.paste(ink, box, mask)
    return canvas.resize(image.size, Image.Resampling.LANCZOS)


if __name__ == "__main__":
    with Image.open(sys.argv[1]) as source:
        render(source).save(sys.stdout.buffer, format="PNG")
