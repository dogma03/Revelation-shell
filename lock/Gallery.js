.pragma library
.import "Cells.js" as Cells
.import "Eye.js" as Eye
.import "Braille.js" as Braille
.import "Ansi.js" as Ansi
.import "Raster.js" as Raster
.import "TypeArt.js" as TypeArt
.import "Lines.js" as Lines
.import "CodeRain.js" as CodeRain
.import "Wireframe.js" as Wireframe
.import "Shading.js" as Shading
.import "Petscii.js" as Petscii
.import "Teletext.js" as Teletext
.import "Isometric.js" as Isometric
.import "Fluid.js" as Fluid
.import "Patterns.js" as Patterns

const groups = [
    { name: "Eye", ru: "Глаз", eyes: Eye.variants, scenes: Eye.variants.map(item => item.draw),
      cellWidth: 7, maxCells: 10800 },
    { name: "Braille Art", ru: "Брайль", scenes: Braille.scenes },
    { name: "ANSI Art", ru: "ANSI-графика", scenes: Ansi.scenes },
    { name: "Demoscene", ru: "Демосцена", scenes: Raster.demo, maxCells: 10800 },
    { name: "FIGlet", ru: "FIGlet", scenes: TypeArt.figlet, maxColumns: 160 },
    { name: "Line Art", ru: "Линии", scenes: Lines.scenes },
    { name: "Glitch ASCII", ru: "ASCII-глитч", scenes: TypeArt.glitch, maxColumns: 160 },
    { name: "Dithering", ru: "Дизеринг", scenes: Raster.dithering, maxCells: 10800 },
    { name: "Matrix", ru: "Матрица", scenes: CodeRain.scenes },
    { name: "Wireframe", ru: "Каркасная графика", scenes: Wireframe.scenes },
    { name: "ASCII Shading", ru: "ASCII-светотень", scenes: Shading.scenes, maxCells: 10800 },
    { name: "PETSCII", ru: "PETSCII", scenes: Petscii.scenes, maxColumns: 128 },
    { name: "Teletext", ru: "Телетекст", scenes: Teletext.scenes, mosaic: true },
    { name: "Isometric ASCII", ru: "Изометрия", scenes: Isometric.scenes, maxColumns: 144 },
    { name: "ASCII Fluid", ru: "Потоки", scenes: Fluid.scenes, maxCells: 10800 },
    { name: "Classic", ru: "Классика", scenes: Patterns.effects, classic: true, maxColumns: 160, maxCells: 9000 }
]

function eyeScene(item) {
    const variants = groups[item.group].eyes
    return variants ? variants[item.index] : null
}

function shuffledIndices(items) {
    const order = items.map((_, i) => i)
    for (let i = order.length - 1; i > 0; --i) {
        const j = Math.floor(Math.random() * (i + 1))
        const swap = order[i]
        order[i] = order[j]
        order[j] = swap
    }
    return order
}

// Visit each style once per round. Space the larger classic collection
// evenly between new scenes, without repeating a scene until the next cycle.
function playlist(preview) {
    const classic = groups.length - 1
    const variants = groups.map(group => shuffledIndices(group.scenes))
    const modern = variants.slice(0, classic)
    const total = modern.reduce((sum, list) => sum + list.length, 0)
    const oldCount = variants[classic].length
    const result = []
    let debt = 0
    // Distribute shorter styles across the cycle (e.g. one eye per half).
    const rounds = Math.max(...modern.map(list => list.length))
    for (let round=1; round<=rounds; ++round) {
        const order = shuffledIndices(modern).filter(group => {
            const count = groups[group].scenes.length
            return count-modern[group].length < Math.ceil(count*round/rounds)
        })
        if (result.length && result[result.length - 1].group === order[0]) order.reverse()
        for (const group of order) {
            result.push({group, index: modern[group].pop()})
            debt += oldCount
            while (debt >= total) {
                result.push({group: classic, index: variants[classic].pop()})
                debt -= total
            }
        }
    }
    // Start the preview with the wandering gaze, keeping every scene once.
    if (!preview) return result
    const start = result.findIndex(item => item.index === 0 && eyeScene(item))
    return result.slice(start).concat(result.slice(0, start))
}

function grid(width, height, kana) {
    const buffer = Cells.grid(width, height)
    buffer.kana = kana
    return buffer
}

// Increasing the cell size on large displays keeps the per-frame work bounded.
// The canvas always covers the output at native resolution. Fixed-size sprites
// and lettering get larger cells so their proportions survive the wider grid.
function layout(width, height, dpr, group) {
    const aspect = group.classic ? 2 : Cells.aspect
    const base = Math.min(Math.round((group.cellWidth || 9)*dpr), Math.floor(width/64), Math.floor(height/(28*aspect)))
    const budget = Math.ceil(Math.sqrt(width*height / ((group.maxCells || 16384)*aspect)))
    let cw = Math.max(1, base, budget, Math.ceil(width/(group.maxColumns || 320)))
    let ch = Math.max(1, Math.round(cw*aspect))
    if (group.mosaic) {
        // Each teletext cell consists of two columns of three separated tiles.
        cw = 2*Math.max(cw, Math.ceil(width/160))
        ch = 3*Math.max(1, Math.round(cw*aspect/3))
    }
    const cols = Math.max(group.mosaic ? 32 : 64, Math.ceil(width/cw))
    const lines = Math.max(group.mosaic ? 14 : 28, Math.ceil(height/ch))
    return {width, height, cw, ch, cols, lines}
}

function render(buffer, selection, seconds, style) {
    const group = groups[selection.group]
    buffer.clear()
    if (group.classic) Patterns.draw(buffer, selection.index, seconds/0.17, style)
    else group.scenes[selection.index](buffer, seconds)
}
