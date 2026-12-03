// Five-cell glyphs, seven scanlines high. Generate the same ink mask for both screens.
const shapes = {
    K: [17,18,20,24,20,18,17], I: [31,4,4,4,4,4,31],
    R: [30,17,17,30,20,18,17], O: [14,17,17,17,17,17,14],
    S: [15,16,16,14,1,1,30], H: [17,17,17,31,17,17,17]
}
const width = 82
const height = 7
const colors = ["#8af1e0", "#55dfce", "#31ccbb", "#1db8ab", "#14a89e", "#10998f", "#118b83"]
const glyphs = ["█", "▓", "▒", "░", "⠿", "⠶", "⡇", "⢸", "╬", "╳", "◈", "✦", "∷", "⌁"]
function cells() {
    const points = []
    Array.from("KIROSHI").forEach((letter, index) => {
        const rows = shapes[letter]
        for (let y = 0; y < height; y++) {
            for (let bit = 0; bit < 5; bit++) {
                if (!(rows[y] & (16 >> bit))) continue
                for (let half = 0; half < 2; half++) {
                    const x = index * 12 + bit * 2 + half
                    const above = y > 0 && (rows[y - 1] & (16 >> bit))
                    const below = y < 6 && (rows[y + 1] & (16 >> bit))
                    const ink = !above && below ? "▄" : above && !below ? "▀" : "█"
                    points.push({x, y, ink, seed: ((x * 71 + y * 137) % 193) / 193})
                }
            }
        }
    })
    return points
}

// Coordinates are measured in logo cells, so fronts meet the same strokes at any size.
const fields = [
    {glyphs: "∿≈≋", phase: (x,y,t) => Math.hypot(x+22*Math.cos(t/21), y-6*Math.sin(t/14))/5-t/8},
    {glyphs: "╱╳╲", phase: (x,y,t) => (Math.abs(x*Math.cos(t/29)+y*Math.sin(t/29))+Math.abs(y*Math.cos(t/29)-x*Math.sin(t/29)))/7-t/9},
    {glyphs: "⠂⠒⠶", phase: (x,y,t) => (Math.hypot(x-19,y)+Math.hypot(x+19,y))/8-t/10},
    {glyphs: "┄┈┉", phase: (x,y,t) => y/4+1.9*Math.sin(x/9+t/12)-t/18},
    {glyphs: "·∷⠿", phase: (x,y,t) => Math.sin(x/9+t/22)*2+Math.cos(y/7-t/18)*1.8+Math.sin((x+y)/10+t/26)},
    {glyphs: "⌁∴✧", phase: (x,y,t) => Math.atan2(y,x)*3/Math.PI+Math.hypot(x,y)/8-t/12},
    {glyphs: "┊╎╫", phase: (x,y,t) => x/8+Math.sin(y/5+t/10)*Math.cos(x/12)-t/12},
    {glyphs: "⋰⋱◇", phase: (x,y,t) => Math.max(Math.abs(x+13*Math.sin(t/23))/7, Math.abs(y+4*Math.cos(t/17))/4)-t/11}
]
function nextField(previous) {
    if (previous === undefined) return Math.floor(Math.random()*fields.length)
    return (previous + 1 + Math.floor(Math.random()*(fields.length-1))) % fields.length
}
function front(field,x,y,t) {
    const phase = field.phase(x,y,t)
    return 1 - Math.min(1, 5*Math.abs(phase-Math.round(phase)))
}
function traceField(ctx,field,w,h,unit,row,frame,palette) {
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
            ctx.fillText(field.glyphs[Math.min(2,Math.floor((intensity-0.5)*6))],w/2+x*unit,h/2+y*unit)
        }
    }
    ctx.globalAlpha = 1
}

// Each take arrives from a different trajectory, resolves into the word,
// holds while a highlight passes, then disperses into the following take.
function paint(ctx, w, h, points, frame, take, animated, fieldIndex, palette) {
    ctx.clearRect(0, 0, w, h)
    if (!w || !h) return
    const unit = Math.min(w / (width + 4), h / 16)
    const row = 1.75 * unit
    ctx.font = "bold " + Math.max(1, Math.floor(1.65 * unit)) + "px monospace"
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    const field = fields[fieldIndex]
    if (animated) traceField(ctx,field,w,h,unit,row,frame,palette)
    for (const p of points) {
        const originX = w / 2 + (p.x - (width - 1) / 2) * unit
        const originY = h / 2 + (p.y - 3) * row
        const delay = (take === 0 ? p.x / width : p.seed) * 12
        let spread = animated ? Math.max(0, (35 + delay - frame) / 35, (frame - 94 - delay) / 32) : 0
        spread = Math.min(1, spread) ** 2
        let dx = 0, dy = 0
        const angle = p.seed * Math.PI * 2
        if (spread > 0) {
            switch (take) {
            case 0: // Streams of braille condense from opposite sides.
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
            // The passing contour lifts the stroke and leaves a colored impression behind it.
            const shade = (Math.floor(frame/5)+p.x+p.y) % colors.length
            ctx.fillStyle = colors[shade]
            ctx.fillText("░",originX+dx,originY+dy+row*contact)
            switch (fieldIndex) {
            case 1: // Shear neighboring scanlines in opposite directions.
            case 6:
                dx += (p.y%2 ? 1 : -1)*unit*1.4*contact
                break
            case 2: // Pull each half of the word toward its nearest focus.
                dx += Math.sign((p.x < width/2 ? width/4 : 3*width/4)-p.x)*unit*contact
                break
            case 5: // Deflect the stroke along the tangent of the spiral.
                dx -= (p.y-3)*unit*0.28*contact
                dy += (p.x-width/2)*row*0.018*contact
                break
            case 7: // Stamp a second edge when the square wave crosses a letter.
                ctx.fillText("▒",originX+dx+unit*contact,originY+dy)
                break
            default:
                dy -= row*0.52*contact
            }
        }
        ctx.fillStyle = contact > 0.68 ? "#c4fff1"
            : animated && energized ? colors[(p.x+p.y+Math.floor(frame/3))%colors.length]
            : colors[p.y]
        ctx.fillText(glyph, originX + dx, originY + dy)
    }
}
