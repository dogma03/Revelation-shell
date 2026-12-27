import QtQuick
import QtTest
import "../lock/Gallery.js" as Gallery
import "../lock/Glyphs.js" as Glyphs
import "../lock/Teletext.js" as Teletext
import "../lock/TypeArt.js" as Lettering
import "../lock/Wordmark.js" as Wordmark

TestCase {
    name: "AsciiSaver"

    function test_wordmark() {
        for (const style of Wordmark.styles)
            verify(style.every(line => line.length === style[0].length))
        for (const width of [64,112,160]) {
            const g = Gallery.grid(width,28,false)
            g.clear()
            Lettering.typewriter(g,4)
            verify(g.chars.join("").includes("REVELATION"))
            const letters = new Set()
            Lettering.each(g,(x,y,p) => {
                verify(x >= 0 && x < width && y >= 0 && y < g.h)
                letters.add(p.letter)
            })
            compare(letters.size,10)
        }
    }

    function test_playlist() {
        const total = Gallery.groups.reduce((n, group) => n + group.scenes.length, 0)
        for (let cycle = 0; cycle < 8; ++cycle) {
            const preview = cycle % 2 === 0
            const items = Gallery.playlist(preview)
            const seen = new Set()
            compare(items.length, total)
            verify(!Gallery.groups[items[0].group].classic)
            if (preview) {
                compare(items[0].group, 0)
                compare(items[0].index, 0)
            }
            for (let i = 0; i < items.length; ++i) {
                const item = items[i]
                verify(typeof Gallery.groups[item.group].scenes[item.index] === "function")
                if (i) verify(item.group !== items[i - 1].group)
                seen.add(item.group + "/" + item.index)
            }
            compare(seen.size, total)
        }
    }

    function test_frames_data() {
        return [
            { tag: "portrait", width: 64, height: 64 },
            { tag: "desktop", width: 112, height: 36 },
            { tag: "wide", width: 144, height: 28 }
        ]
    }

    function test_grid_resolution() {
        const hd = Gallery.layout(1920, 1200, 1, Gallery.groups[1])
        compare(hd.cols, 214)
        compare(hd.lines, 75)
        for (const group of Gallery.groups) {
            for (const [w,h,dpr] of [[900,540,1], [1920,1200,1], [1920,1080,1], [1080,1920,1],
                                      [2560,1440,1.25], [3840,2160,2], [5120,1440,1]]) {
                const m = Gallery.layout(w,h,dpr,group)
                verify([m.cols, m.lines, m.cw, m.ch].every(n => Number.isInteger(n) && n > 0))
                verify(m.cols*m.cw >= w && m.lines*m.ch >= h, group.name)
                verify(m.cols*m.lines <= 17000, group.name)
                if (group.mosaic) {
                    compare(m.cw % 2, 0)
                    compare(m.ch % 3, 0)
                }
            }
        }
    }

    function test_wandering_gaze() {
        const scene = Gallery.playlist(true)[0]
        const eye = Gallery.eyeScene(scene)
        compare(eye.duration,18)
        const g = Gallery.grid(161,55,false)
        function iris(t) {
            Gallery.render(g,scene,t,0)
            let x = 0, y = 0, count = 0
            for (let i=0; i<g.chars.length; ++i) {
                if (g.chars[i] === " " || (g.inks[i] >> 2) !== 1) continue
                x += i%g.w-g.cx
                y += Math.floor(i/g.w)-g.cy
                ++count
            }
            verify(g.inks.every(ink => ink < 12))
            return {x:x/(count || 1), y:y/(count || 1), count}
        }
        const center = iris(eye.still)
        verify(center.count > 200 && Math.abs(center.x) < 2)
        const first = g.chars.join("")
        verify(iris(1.4).x < -12)
        compare(iris(3.18).count,0)
        verify(iris(5).x > 12)
        verify(iris(6.5).y > iris(9).y+3)
        verify(iris(14).x < -12)
        compare(iris(eye.duration).count,center.count)
        compare(g.chars.join(""),first)
    }

    function test_gaze_palette() {
        const eye = Gallery.eyeScene({group:0,index:0})
        function blend(a,b,k) {
            return Qt.rgba(a.r+(b.r-a.r)*k, a.g+(b.g-a.g)*k, a.b+(b.b-a.b)*k, 1)
        }
        function iris(accent,secondary) {
            const palette = eye.palette(Qt.color("#170a17"),Qt.color("#c5c1c5"),
                                        Qt.color(accent),Qt.color(secondary),blend)
            compare(palette.length,16)
            return palette.slice(4,8).map(c => Qt.color(c))
        }
        const purple = iris("#887988","#cbc1b4")
        const teal = iris("#00dea4","#cbc1b4")
        const gray = iris("#555555","#cccccc")
        verify(purple[2].r > purple[2].g && purple[2].b > purple[2].g)
        verify(teal[2].g > teal[2].b && teal[2].b > teal[2].r)
        verify(teal[3].toString() !== iris("#00dea4","#75dafa")[3].toString())
        compare(gray[2].r,gray[2].g)
        compare(gray[2].g,gray[2].b)
    }

    function test_eye_timeline() {
        const scene = {group:0,index:1}
        const eye = Gallery.eyeScene(scene)
        compare(eye.duration,42)
        compare(Gallery.eyeScene({group:1,index:0}),null)
        const g = Gallery.grid(161,55,false)
        function sample(t) {
            Gallery.render(g,scene,t,0)
            const areas = [0,0,0,0]
            let irisX = 0
            for (let i = 0; i < g.chars.length; ++i) {
                if (g.chars[i] === " ") continue
                const band = g.inks[i] >> 2
                ++areas[band]
                if (band === 1) irisX += i%g.w-g.cx
            }
            verify(g.chars.every(ch => typeof ch === "string" && ch.length === 1))
            verify(g.inks.every(ink => ink < 16))
            return {areas, irisX}
        }

        compare(sample(0).areas[1],0)
        verify(sample(3).irisX < 0)
        verify(sample(3.8).irisX > 0)
        compare(sample(4.12).areas[1],0)
        const open = sample(eye.still)
        verify(open.areas[1] > 200)
        verify(open.areas[2] > 200)
        compare(open.areas[3],0)
        compare(g.chars[g.cy*g.w+g.cx]," ")
        const dive = sample(18)
        verify(dive.areas[1] > open.areas[1])
        verify(dive.areas[3] > 0)
        const sky = sample(eye.duration-1)
        compare(sky.areas[0],0)
        verify(sky.areas[2] > 100)
        verify(sky.areas[3] > dive.areas[3])
        // The nebula has two separate bright lobes above its center.
        function pink(x) {
            const i = (g.cy-9)*g.w+g.cx+x
            return g.chars[i] !== " " && g.inks[i] >= 13
        }
        verify([-15,-14,-13,-12,-11,-10,-9].some(pink))
        verify([9,10,11,12,13,14,15].some(pink))
        verify(!pink(0))
    }

    function test_eye_replay() {
        const g = Gallery.grid(129,45,false)
        function frame(t) {
            Gallery.render(g,{group:0,index:1},t,0)
            return g.chars.map((ch,i) => ch === " " ? " " : ch+g.inks[i]).join("")
        }
        const first = frame(36.2)
        verify(first !== frame(36.65))
        frame(0)
        compare(first,frame(36.2))
    }

    function test_classic_fractional_frames() {
        const group = Gallery.groups.length-1
        const grid = Gallery.grid(160, 50, false)
        for (let index = 0; index < Gallery.groups[group].scenes.length; ++index) {
            for (let style = 0; style < 3; ++style) {
                Gallery.render(grid, {group, index}, 1.37+style*3.11, style)
                compare(grid.chars.join("").length, grid.w*grid.h, "classic " + index)
                verify(grid.inks.every(ink => ink < 8), "classic " + index)
            }
        }
    }

    function test_rasterise_once_per_glyph_and_ink() {
        const layout = Gallery.layout(900,540,1,Gallery.groups[0])
        const grid = Gallery.grid(layout.cols,layout.lines,false)
        const atlas = Glyphs.atlas(layout.cw,layout.ch,"monospace",["#ffffff","#888888"])
        let samples = 0, sheets = 0, copies = 0
        const ctx = {
            clearRect() {},
            fillText() { ++samples },
            getImageData() { ++sheets; return {} },
            drawImage(sheet, sx, sy, sw, sh, dx, dy, dw, dh) {
                verify(!!sheet)
                verify([sx,sy,dx,dy].every(Number.isInteger))
                compare(sw,dw)
                compare(sh,dh)
                ++copies
            }
        }
        grid.clear()
        grid.text(4,6,"AA",0)
        grid.put(6,6,"A",1)
        Glyphs.paint(ctx,grid,layout,atlas,false)
        compare(samples,2)
        compare(sheets,1)
        compare(copies,3)
        grid.clear()
        grid.put(5,7,"A",1)
        Glyphs.paint(ctx,grid,layout,atlas,false)
        compare(samples,2)
        compare(sheets,1)
        compare(copies,4)
    }

    function test_gaze_repaints_only_changed_cells() {
        const grid = Gallery.grid(10,4,false)
        let layout = {width:90,height:64}
        const atlas = Glyphs.atlas(9,16,"monospace",["#ffffff","#888888"])
        let copies = 0, clears = 0
        const ctx = {
            clearRect() { ++clears },
            fillText() {},
            getImageData() { return {} },
            drawImage() { ++copies }
        }
        function paint(expectedClears, expectedCopies) {
            copies = clears = 0
            Glyphs.paint(ctx,grid,layout,atlas,false,true)
            compare(clears,expectedClears)
            compare(copies,expectedCopies)
        }
        grid.clear()
        grid.text(1,1,"AB",0)
        paint(2,2) // scratch sheet, then full frame
        paint(0,0)
        grid.put(1,1,"B",0)
        paint(1,1)
        grid.put(1,1," ",0)
        paint(1,0)
        grid.put(1,1,"A",1)
        paint(2,2) // preparing a new ink invalidates the old image
        layout = {width:91,height:64}
        paint(1,2) // recenter after resizing
        paint(0,0)
        atlas.previous = null
        paint(1,2)
    }

    function test_classic_dirty_spans() {
        const grid = Gallery.grid(10,4,false)
        const layout = {width:90,height:64}
        const atlas = Glyphs.atlas(9,16,"monospace",["#ffffff"])
        const cleared = [], painted = []
        const ctx = {
            clearRect(x,y,w,h) { cleared.push([x,y,w,h]) },
            fillText() {},
            getImageData() { return {} },
            drawImage(sheet,sx,sy,sw,sh,x,y) { painted.push([x,y,this.globalAlpha]) }
        }
        grid.clear()
        grid.text(7,0,"AAB",0)
        grid.text(0,1,"BA",0)
        Glyphs.paint(ctx,grid,layout,atlas,true,true)
        cleared.length = painted.length = 0
        grid.text(8,0,"BA",0)
        grid.put(0,1,"A",0)
        grid.put(1,1," ",0)
        Glyphs.paint(ctx,grid,layout,atlas,true,true)
        // Consecutive changed cells across a line break need separate rectangles.
        compare(cleared,[[72,0,18,16],[0,16,18,16]])
        compare(painted,[[72,0,Glyphs.rowAlpha(0,4)],[81,0,Glyphs.rowAlpha(0,4)],
                         [0,16,Glyphs.rowAlpha(1,4)]])
        compare(ctx.globalAlpha,1)
        cleared.length = painted.length = 0
        Glyphs.paint(ctx,grid,layout,atlas,false,true)
        compare(cleared,[[0,0,90,64]])
        compare(painted.length,4)
        verify(painted.every(cell => cell[2] === 1))
    }

    function test_mosaic_dirty_tiles() {
        const grid = Gallery.grid(2,1,false)
        const layout = {width:16,height:12,cw:8,ch:12}
        const cache = {}, palette = ["red","blue"]
        const cleared = [], painted = []
        const ctx = {
            clearRect(x,y,w,h) { cleared.push([x,y,w,h]) },
            fillRect(x,y,w,h) { painted.push([x,y,w,h,this.fillStyle]) }
        }
        function paint() {
            cleared.length = painted.length = 0
            Teletext.paint(ctx,grid,palette,layout,cache)
        }
        const mosaic = Teletext.tiles(grid)
        mosaic.put(0,0,0)
        mosaic.put(2,1,1)
        paint()
        compare(cleared,[[0,0,16,12]])
        compare(painted,[[0,0,3,3,"red"],[8,4,3,3,"blue"]])
        paint()
        compare(cleared.length + painted.length,0)
        mosaic.put(0,0,1)
        mosaic.put(2,1,-1)
        mosaic.put(3,2,0)
        paint()
        compare(cleared,[[0,0,3,3],[8,4,3,3]])
        compare(painted,[[0,0,3,3,"blue"],[12,8,3,3,"red"]])
        cache.previous = null
        paint()
        compare(cleared,[[0,0,16,12]])
        compare(painted.length,2)
    }

    function test_frames(data) {
        for (const group of Gallery.groups) {
            if (group.classic) continue
            const scale = group.mosaic ? 2 : 1
            const grid = Gallery.grid(data.width / scale, data.height / scale, data.tag === "desktop")
            for (let index = 0; index < group.scenes.length; ++index) {
                const label = group.name + " " + (index + 1)
                const frames = new Set()
                for (const time of [0, 2.47, 6.1, 10.9]) {
                    grid.clear()
                    group.scenes[index](grid, time)
                    if (group.mosaic) {
                        verify(grid.tiles.some(value => value > 0), label)
                        verify(grid.tiles.every(value => value <= 16), label)
                        frames.add(grid.tiles.join(","))
                    } else {
                        const glyphs = grid.chars.join("")
                        compare(glyphs.length, grid.w * grid.h, label)
                        verify(glyphs.trim().length > 0, label)
                        verify(grid.inks.every(ink => ink < 16), label)
                        frames.add(glyphs + grid.inks.join(","))
                    }
                }
                verify(frames.size > 1, label)
            }
        }
    }
}
