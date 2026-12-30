// Block lettering from the greeter, including its two shaded trailing rows.
const lettering = [
    "▄████▄ ▄█████ ▄▄   ▄▄ ▄█████ ▄▄     ▄██▄  ██████ ████ ▄████▄ ▄▄   ▄▄",
    "██  ██ ██     ██   ██ ██     ██    ▄█▀▀█▄ ▀▀██▀▀  ██  ██  ██ ██▄  ██",
    "██ ▄██ ██     ██   ██ ██     ██    ██  ██   ██    ██  ██  ██ ███▄ ██",
    "████▀  █████  ██   ██ █████  ██    ██████   ██    ██  ██  ██ ██▀█▄██",
    "██ ██▄ ██     ▀█▄ ▄█▀ ██     ██    ██  ██   ██    ██  ██  ██ ██ ▀███",
    "██  ██ ██      ▀█▄█▀  ██     ██    ██  ██   ██    ██  ██  ██ ██  ▀██",
    "▓█  ██ ▀█████   ▀█▀   ▀█████ ▀████ ██  ██   ██   ████ ▀████▀ ██   ██",
    "▒▓  ▀▓  ▀▀▀      ▒     ▀▀▀    ▀▀   ▓▒  ▓▒   ▓▒    ▒░   ▀▀▀▀  ▓▒   ▓▒",
    "░▒   ░   ░       ░      ░      ░   ▒░  ░░   ░░    ░      ░   ▒░   ░░"
]
const amiga = [
    "    ____    _____  _   __   _____   __       ___   ______   ____   ____     _   __",
    "   / __ \\  / ___/ | | / /  / ___/  / /      /   | /_  __/  /  _/  / __ \\   / | / /",
    "  / /_/ / / __/   | |/ /  / __/   / /      / /| |  / /     / /   / / / /  /  |/ / ",
    " / _, _/ / /___   |   /  / /___  / /___   / ___ | / /    _/ /_  / /_/ /  / /|  /  ",
    "/_/ |_|  \\____/   |__/   \\____/  \\____/  /_/  |_|/_/     /___/  \\____/  /_/ |_/   "
]
const newskool = [
    "$$$$o. o$$$$$ $$   $$ o$$$$$ $$    .o$$o. $$$$$$ $$$$ .o$$o. $$.  $$",
    "$$  $$ $$     $$   $$ $$     $$    $$  $$   $$    $$  $$  $$ $$$o $$",
    "$$$$'  $$$$'  $$   $$ $$$$'  $$    $$$$$$   $$    $$  $$  $$ $$`$$$$",
    "$$ `$o $$     `$o.o$' $$     $$    $$  $$   $$    $$  $$  $$ $$ `$$$",
    "$$  $$ `$$$$$   `$'   `$$$$$ `$$$$ $$  $$   $$   $$$$ `o$$o' $$  `$$"
]
const styles = [lettering, amiga, newskool]
const colors = ["#a4a8b2", "#e7e9ed", "#e7e9ed", "#a4a8b2", "#e7e9ed"]
const alphabets = ["█▓▒░▀▄▌▐", "/_\\|-=", ".o$$S'`"]
function cells(style) {
    const points = []
    styles[style].forEach((line, y) => {
        for (let x = 0; x < line.length; x++) {
            if (line[x] === " ") continue
            points.push({x, y, ink: line[x], seed: ((x * 71 + y * 137) % 193) / 193})
        }
    })
    return points
}

// Coordinates are measured in logo cells, so fronts meet the same strokes at any size.
const fields = [
    {glyphs: "░▒▓", phase: (x,y,t) => Math.hypot(x+22*Math.cos(t/21), y-6*Math.sin(t/14))/5-t/8},
    {glyphs: "▌▐█", phase: (x,y,t) => (Math.abs(x*Math.cos(t/29)+y*Math.sin(t/29))+Math.abs(y*Math.cos(t/29)-x*Math.sin(t/29)))/7-t/9},
    {glyphs: "░▒█", phase: (x,y,t) => (Math.hypot(x-19,y)+Math.hypot(x+19,y))/8-t/10},
    {glyphs: "▄▀█", phase: (x,y,t) => y/4+1.9*Math.sin(x/9+t/12)-t/18},
    {glyphs: "░▒▓", phase: (x,y,t) => Math.sin(x/9+t/22)*2+Math.cos(y/7-t/18)*1.8+Math.sin((x+y)/10+t/26)},
    {glyphs: "░▓█", phase: (x,y,t) => Math.atan2(y,x)*3/Math.PI+Math.hypot(x,y)/8-t/12},
    {glyphs: "▌▐▓", phase: (x,y,t) => x/8+Math.sin(y/5+t/10)*Math.cos(x/12)-t/12},
    {glyphs: "▀▄█", phase: (x,y,t) => Math.max(Math.abs(x+13*Math.sin(t/23))/7, Math.abs(y+4*Math.cos(t/17))/4)-t/11}
]
function nextField(previous) {
    if (previous === undefined) return Math.floor(Math.random()*fields.length)
    return (previous + 1 + Math.floor(Math.random()*(fields.length-1))) % fields.length
}
function front(field,x,y,t) {
    const phase = field.phase(x,y,t)
    return 1 - Math.min(1, 5*Math.abs(phase-Math.round(phase)))
}
function traceField(ctx,field,w,h,unit,row,frame,palette,style) {
    const cols = Math.ceil(w/(unit*2)), rows = Math.ceil(h/row)
    ctx.globalAlpha = 0.52
    for (let j=0; j<rows; j++) {
        const y = (j+0.5-rows/2)*row/unit
        for (let i=0; i<cols; i++) {
            const x = (i+0.5-cols/2)*2
            const intensity = front(field,x,y,frame)
            if (intensity < 0.5) continue
            const shade = Math.floor(intensity*16+Math.abs(x)/5+frame/8)
            ctx.fillStyle = palette[shade%palette.length]
            ctx.fillText(style ? alphabets[style][shade % alphabets[style].length] : field.glyphs[Math.min(2,Math.floor((intensity-0.5)*6))],w/2+x*unit,h/2+y*unit)
        }
    }
    ctx.globalAlpha = 1
}

// Each take arrives from a different trajectory, resolves into the word,
// holds while a highlight passes, then disperses into the following take.
function paint(ctx, w, h, points, frame, take, animated, fieldIndex, palette, style) {
    ctx.clearRect(0, 0, w, h)
    if (!w || !h) return
    const glyphs = alphabets[style]
    const width = styles[style][0].length
    const middle = (styles[style].length - 1) / 2
    const unit = Math.min(w / (width + 4), h / 11)
    const row = style ? unit * 1.75 : unit
    ctx.font = "bold " + Math.max(1, Math.floor(1.65 * unit)) + "px monospace"
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    const field = fields[fieldIndex]
    if (animated) traceField(ctx,field,w,h,unit,row,frame,palette,style)
    for (const p of points) {
        const originX = w / 2 + (p.x - (width - 1) / 2) * unit
        const originY = h / 2 + (p.y - middle) * row
        const delay = (take === 0 ? p.x / width : p.seed) * 12
        let spread = animated ? Math.max(0, (35 + delay - frame) / 35, (frame - 94 - delay) / 32) : 0
        spread = Math.min(1, spread) ** 2
        let dx = 0, dy = 0
        const angle = p.seed * Math.PI * 2
        if (spread > 0) {
            switch (take) {
            case 0: // Streams of blocks condense from opposite sides.
                dx = (p.y % 2 ? 1 : -1) * w * spread
                dy = Math.sin(angle + frame / 8) * row * spread
                break
            case 1: // Digital rain settles into individual letters.
                dy = -h * spread * (0.4 + p.seed)
                dx = Math.sin(frame / 9 + angle) * unit * 4 * spread
                break
            case 2: { // Rotate and expand the entire field around its optical center.
                const a = spread * 2.8, scale = 1 + 2 * spread
                const x = originX - w / 2, y = originY - h / 2
                dx = scale * (x * Math.cos(a) - y * Math.sin(a)) - x
                dy = scale * (x * Math.sin(a) + y * Math.cos(a)) - y
                break
            }
            case 3: // Refraction breaks each scanline into a travelling wave.
                dx = Math.sin(p.y + frame / 10) * w * 0.45 * spread
                dy = Math.sin(p.x / 9 + frame / 7) * h * 0.40 * spread
                break
            default: // A radial burst leaves fine sparks around the letterforms.
                dx = Math.cos(angle) * w * spread * 0.7
                dy = Math.sin(angle) * h * spread * 0.7
            }
        }
        const energized = spread > 0.015
        const glyph = energized ? glyphs[(Math.floor(frame / 3 + p.seed * 50) + take * 3) % glyphs.length] : p.ink
        const contact = animated ? front(field,(originX+dx-w/2)/unit,(originY+dy-h/2)/unit,frame) : 0
        if (contact > 0) {
            // The passing contour lifts the stroke and leaves a shaded impression behind it.
            const shade = (Math.floor(frame/5)+p.x+p.y) % palette.length
            ctx.fillStyle = palette[shade]
            ctx.fillText(style ? glyphs[0] : "░",originX+dx,originY+dy+row*contact)
            switch (fieldIndex) {
            case 1: // Shear neighboring scanlines in opposite directions.
            case 6:
                dx += (p.y%2 ? 1 : -1)*unit*1.4*contact
                break
            case 2: // Pull each half of the word toward its nearest focus.
                dx += Math.sign((p.x < width/2 ? width/4 : 3*width/4)-p.x)*unit*contact
                break
            case 5: // Deflect the stroke along the tangent of the spiral.
                dx -= (p.y-middle)*unit*0.28*contact
                dy += (p.x-width/2)*row*0.018*contact
                break
            case 7: // Stamp a second edge when the square wave crosses a letter.
                ctx.fillText(style ? glyphs[1] : "▒",originX+dx+unit*contact,originY+dy)
                break
            default:
                dy -= row*0.52*contact
            }
        }
        ctx.fillStyle = contact > 0.68 ? palette[1]
            : animated && energized ? palette[(p.x+p.y+Math.floor(frame/3)) % palette.length]
            : palette[p.y > 6 ? 3 : 4]
        if (style) {
            ctx.fillText(glyph, originX + dx, originY + dy)
            continue
        }
        const x = Math.round(originX + dx - unit / 2)
        const y = Math.round(originY + dy - row / 2)
        const size = Math.ceil(unit)
        const half = Math.ceil(size / 2)
        // Solid cells share edges regardless of font bearings and display scale.
        switch (glyph) {
        case "█": ctx.fillRect(x, y, size, size); break
        case "▀": ctx.fillRect(x, y, size, half); break
        case "▄": ctx.fillRect(x, y + size - half, size, half); break
        case "▌": ctx.fillRect(x, y, half, size); break
        case "▐": ctx.fillRect(x + size - half, y, half, size); break
        default: ctx.fillText(glyph, originX + dx, originY + dy)
        }
    }
}
