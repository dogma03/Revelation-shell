.pragma library

// All dimensions, including source rectangles for getImageData(), are in
// physical pixels. A glyph is rasterised only once per size and ink.
const {floor, ceil, round, min, max} = Math

function atlas(cw, ch, font, palette) {
    return {cw, ch, font, palette, tiles:Object.create(null)}
}

function drawGlyph(ctx, ch, ink, x, y, w, h) {
    ctx.fillStyle = ink
    const half = floor(w/2), mid = floor(h/2)
    switch (ch) {
    case "█": ctx.fillRect(x,y,w,h); break
    case "▀": ctx.fillRect(x,y,w,mid); break
    case "▄": ctx.fillRect(x,y+mid,w,h-mid); break
    case "▌": ctx.fillRect(x,y,half,h); break
    case "▐": ctx.fillRect(x+half,y,w-half,h); break
    case "▏": ctx.fillRect(x,y,max(1,round(w/8)),h); break
    case "░": case "▒": case "▓": {
        const pattern = ch === "░" ? Qt.Dense6Pattern : ch === "▒" ? Qt.Dense4Pattern : Qt.Dense2Pattern
        ctx.fillStyle = ctx.createPattern(ink,pattern)
        ctx.fillRect(x,y,w,h)
        break
    }
    default: ctx.fillText(ch, x+w/2, y+h/2)
    }
}

// Draw only missing glyphs, in batches, before painting the final frame.
// Padding keeps wide or overhanging fallback glyphs out of adjacent cells.
function prepare(ctx, cache, list, width, height) {
    const {cw, ch, font, palette} = cache
    const pad = ceil(cw/3)
    const dx = cw+2*pad, dy = ch+2*pad
    const cols = max(1,min(32,floor(width/dx),list.length))
    const size = cols * max(1,floor(height/dy))
    ctx.font = round(cw*5/3) + "px '" + font + "', monospace"
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    for (let start = 0; start < list.length; start += size) {
        const n = min(list.length - start, size)
        const sheetWidth = cols*dx, sheetHeight = ceil(n/cols)*dy
        ctx.clearRect(0,0,sheetWidth,sheetHeight)
        for (let i=0; i<n; ++i) {
            const tile = list[start+i]
            tile.x = (i%cols)*dx + pad
            tile.y = floor(i/cols)*dy + pad
            drawGlyph(ctx,tile.ch,palette[tile.ink],tile.x,tile.y,cw,ch)
        }
        const sheet = ctx.getImageData(0,0,sheetWidth,sheetHeight)
        for (let i=0; i<n; ++i) list[start+i].sheet = sheet
    }
}

function rowAlpha(y, height) {
    const distance = Math.abs((y+0.5)/height-0.5)
    return min(1, 0.22 + max(0, distance-0.10)*7)
}

function paint(ctx, grid, layout, cache, classic, incremental=false) {
    const {width, height} = layout
    const {cw, ch, tiles} = cache
    const x0 = floor((width-grid.w*cw)/2), y0 = floor((height-grid.h*ch)/2)
    const {chars, inks, sprites} = grid
    // Resolve every cell before clearing the scratch area. The second pass
    // copies cached glyphs at 1:1, without any texture scaling.
    let changed = incremental && cache.previous === sprites && cache.layout === layout
        && cache.classic === classic ? [] : null
    let occupied = 0
    const fresh = []
    for (let i=0; i<chars.length; ++i) {
        const c = chars[i]
        if (c === " ") {
            if (changed && sprites[i]) changed.push(i)
            sprites[i] = null
            continue
        }
        ++occupied
        if (changed && sprites[i]?.ch === c && sprites[i].ink === inks[i]) continue
        const key = c.charCodeAt(0)*16+inks[i]
        let tile = tiles[key]
        if (tile === undefined) {
            tile = tiles[key] = {ch:c, ink:inks[i], x:0, y:0, sheet:null}
            fresh.push(tile)
            changed = null
        }
        if (changed) changed.push(i)
        sprites[i] = tile
    }
    cache.previous = incremental ? sprites : null
    cache.layout = incremental ? layout : null
    cache.classic = classic
    // Preparing a new glyph overwrites part of the canvas. Only reuse the
    // previous frame when the entire image and its tile positions survived.
    if (fresh.length) prepare(ctx, cache, fresh, width, height)
    else if (changed && changed.length <= max(64, occupied * 0.7)) {
        // Moving sprites and blinking text usually touch just a few spans.
        // Dense transitions cost less as a single clear and a full repaint.
        for (let n=0; n<changed.length;) {
            const start = changed[n], row = floor(start/grid.w)
            const left = x0+(start%grid.w)*cw, top = y0+row*ch
            let end = start+1
            ++n
            while (n<changed.length && changed[n] === end && end < (row+1)*grid.w) {
                ++n
                ++end
            }
            ctx.clearRect(left,top,(end-start)*cw,ch)
            if (classic) ctx.globalAlpha = rowAlpha(row,grid.h)
            for (let i=start; i<end; ++i) {
                const cell = sprites[i]
                if (cell) ctx.drawImage(cell.sheet,cell.x,cell.y,cw,ch,left+(i-start)*cw,top,cw,ch)
            }
        }
        if (classic) ctx.globalAlpha = 1
        return
    }
    ctx.clearRect(0,0,width,height)
    for (let y=0; y<grid.h; ++y) {
        // Leave the center band under the classic wordmark quieter.
        if (classic) ctx.globalAlpha = rowAlpha(y,grid.h)
        const top = y0 + y*ch
        for (let x=0; x<grid.w; ++x) {
            const cell = sprites[y*grid.w+x]
            if (cell) ctx.drawImage(cell.sheet, cell.x, cell.y, cw, ch, x0+x*cw, top, cw, ch)
        }
    }
    ctx.globalAlpha = 1
}
