.pragma library

// Scene coordinates use a 9:16 cell. The renderer chooses its actual pixel size.
// Ink 0..7 runs from shadow to foreground; 8..15 are the theme's ANSI colors.
const tau = 2 * Math.PI
const aspect = 16 / 9
const {abs, min, max, round, floor, sin, cos} = Math

function wrap(value, limit) { return (value % limit + limit) % limit }
function clamp(value) { return max(0, min(1, value)) }
function noise(seed) {
    const n = sin(seed * 127.1 + 31.7) * 43758.5453
    return n - floor(n)
}
function grid(width, height) { return new Grid(width, height) }

function Grid(width, height) {
    this.w = width
    this.h = height
    this.cx = (width - 1) / 2
    this.cy = (height - 1) / 2
    this.radius = min(this.cx / aspect, this.cy)
    this.chars = new Array(width * height)
    this.inks = new Uint8Array(width * height)
    this.sprites = new Array(width * height)
}

Grid.prototype.clear = function() {
    this.chars.fill(" ")
}

Grid.prototype.put = function(x, y, ch, ink) {
    x = round(x)
    y = round(y)
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return
    const index = y * this.w + x
    this.chars[index] = ch
    this.inks[index] = ink
}

Grid.prototype.text = function(x, y, value, ink) {
    for (let i = 0; i < value.length; ++i)
        if (value[i] !== " ") this.put(x + i, y, value[i], ink)
}

Grid.prototype.rect = function(x, y, width, height, ch, ink) {
    const x0 = max(0, round(x)), x1 = min(this.w, round(x + width))
    const y0 = max(0, round(y)), y1 = min(this.h, round(y + height))
    for (let row = y0; row < y1; ++row) {
        const offset = row * this.w
        for (let i = offset + x0; i < offset + x1; ++i) {
            this.chars[i] = ch
            this.inks[i] = ink
        }
    }
}

Grid.prototype.line = function(x, y, x2, y2, ch, ink) {
    const dx = x2 - x, dy = y2 - y
    const steps = max(1, Math.ceil(max(abs(dx), abs(dy))))
    if (!ch) {
        if (abs(dy) * 3 < abs(dx)) ch = "─"
        else if (abs(dx) < abs(dy) * 0.6) ch = "│"
        else ch = dx * dy > 0 ? "╲" : "╱"
    }
    for (let i = 0; i <= steps; ++i)
        this.put(x + dx * i / steps, y + dy * i / steps, ch, ink)
}

Grid.prototype.ellipse = function(x, y, rx, ry, ch, ink) {
    const steps = max(12, Math.ceil(tau * max(rx, ry)))
    for (let i = 0; i < steps; ++i) {
        const a = tau * i / steps
        this.put(x + rx*cos(a), y + ry*sin(a), ch, ink)
    }
}

Grid.prototype.stars = function(time, count) {
    for (let i = 0; i < count; ++i) {
        const light = sin(time * 2 + i * 41)
        this.put(noise(i) * this.w, noise(i + 101) * this.h,
                 light > 0.94 ? "+" : "·", light > 0.85 ? 3 : 1)
    }
}

Grid.prototype.shade = function(x, y, value, ramp) {
    const level = clamp(value)
    const ch = ramp[round(level * (ramp.length - 1))]
    if (ch !== " ") this.put(x, y, ch, round(7 * level))
}
