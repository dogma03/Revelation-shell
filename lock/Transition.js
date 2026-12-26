.pragma library
.import "Cells.js" as Cells

const {min, max, floor, round, sqrt, ceil} = Math

function ease(a,b,x) {
    const u = max(0,min(1,(x-a)/(b-a)))
    return u*u*(3-2*u)
}

// Stratify the occupied cells of the first, paused frame. This also handles
// teletext's 2x3 sub-cells, which have colours instead of Unicode characters.
function destinations(grid, layout, mosaic, palette) {
    const w = grid.w*(mosaic ? 2 : 1), h = grid.h*(mosaic ? 3 : 1)
    const cw = layout.cw/(mosaic ? 2 : 1), ch = layout.ch/(mosaic ? 3 : 1)
    const x0 = floor((layout.width-w*cw)/2), y0 = floor((layout.height-h*ch)/2)
    const cells = []
    for (let i=0; i<w*h; ++i) {
        if (mosaic ? !grid.tiles?.[i] : grid.chars[i] === " ") continue
        const x = x0+(i%w+0.5)*cw, y = y0+(floor(i/w)+0.5)*ch
        if (x < 0 || x >= layout.width || y < 0 || y >= layout.height) continue
        cells.push({x,y, glyph:mosaic ? "█" : grid.chars[i],
                    ink:palette[mosaic ? grid.tiles[i]-1 : grid.inks[i]]})
    }
    return cells
}

function geometry(width,height) {
    const cols = max(1,min(112,round(width/13),round(sqrt(1850*1.72*width/height))))
    const rows = max(1,min(72,round(height/22),floor(1850/cols)))
    return {cols, rows, dx:width/cols, dy:height/rows}
}

function particles(pixels, shape, targets) {
    const {cols,rows,dx,dy} = shape
    const ramp = "·.:+oxO%▒▓█"
    const count = cols*rows, result = []
    for (let i=0; i<count; ++i) {
        const col = i%cols, row = floor(i/cols)
        // Pick the brightest of four samples. Black gaps in ASCII wallpaper
        // should not turn a coloured letter into a grey particle.
        let light = -1, best = 0
        for (let s=0; s<4; ++s) {
            const k = 4*((2*row+(s>>1))*2*cols+2*col+(s&1))
            const luminance = (pixels[k]*0.3+pixels[k+1]*0.59+pixels[k+2]*0.11)*pixels[k+3]/255
            if (light < luminance) { light = luminance; best = k }
        }
        const a = floor(i*targets.length/count), b = floor((i+1)*targets.length/count)
        const destination = b > a ? targets[a+floor(Cells.noise(i)*(b-a))] : null
        result.push({
            x:(col+0.5)*dx, y:(row+0.5)*dy, destination,
            ink:Qt.rgba(pixels[best]/255,pixels[best+1]/255,pixels[best+2]/255,pixels[best+3]/255),
            glyph:ramp[min(ramp.length-1, floor(sqrt(max(0,light)/255)*ramp.length))],
            lag:0.11*col/cols+0.12*row/rows+0.10*Cells.noise(i+11),
            drift:(Cells.noise(i+66)-0.5)*dx*5, lift:(0.5+Cells.noise(i+22))*dy*2.4
        })
    }
    return result
}
