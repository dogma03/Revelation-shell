pragma ComponentBehavior: Bound
import QtQuick

// One cached variant of the *rendered glyphs*. CAVA only changes the opacity
// of these slices, never the original file, the wallpaper daemon or the grid.
Item {
    id: rhythm
    required property var picture
    required property var grid
    required property var levels
    readonly property int bands: 20
    function edge(i) {
        const g = grid
        if (!g || !i) return 0
        if (i === bands) return width
        return Math.round(g.x+Math.round((i*width/bands-g.x)/g.cw)*g.cw)
    }
    function energy(i) {
        const a = levels
        if (a.length !== bands) return 0
        // Blend adjacent bands, then keep six intensity steps above silence.
        // Small fluctuations don't invalidate an entire full-height stripe.
        const v = ((a[i-1] ?? a[i])+2*a[i]+(a[i+1] ?? a[i]))/32
        return Math.round(v*6)*0.14
    }
    Repeater {
        model: rhythm.bands
        Canvas {
            id: stripe
            required property int index
            objectName: "rhythmBand"+index
            x: rhythm.edge(index)
            width: Math.max(0,rhythm.edge(index+1)-x)
            height: rhythm.height
            opacity: rhythm.energy(index)
            readonly property var frame: rhythm.grid
            onFrameChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const g = frame
                if (!g || !width || !height || rhythm.picture.status !== Image.Ready) return
                const sourceX = (x-g.x)/g.scale, sourceY = -g.y/g.scale
                const sw = Math.min(g.w-sourceX,width/g.scale)
                const sh = Math.min(g.h-sourceY,height/g.scale)
                const ctx = getContext("2d")
                ctx.save()
                ctx.clearRect(0,0,width,height)
                // Add the same ink twice. Black spaces remain black.
                ctx.drawImage(rhythm.picture,sourceX,sourceY,sw,sh,0,0,width,height)
                ctx.globalCompositeOperation = "lighter"
                ctx.drawImage(rhythm.picture,sourceX,sourceY,sw,sh,0,0,width,height)
                ctx.globalCompositeOperation = "source-over"
                // Thin out individual character cells on loud beats. A stable
                // pattern avoids random flicker and keeps high notes distinct.
                ctx.fillStyle = "#000000"
                const start = Math.round((x-g.x)/g.cw)
                const end = Math.ceil((x+width-g.x)/g.cw)
                for (let row=Math.floor(-g.y/g.ch); g.y+row*g.ch<height; ++row) {
                    const y0 = Math.round(g.y+row*g.ch)
                    const y1 = Math.round(g.y+(row+1)*g.ch)
                    let seed = ((row+1)*2654435761 ^ (index+3)*91771) >>> 0
                    for (let col=start; col<end; ++col) {
                        seed = (Math.imul(1664525,seed)+1013904223) >>> 0
                        if ((seed >>> 24) > 36) continue
                        const x0 = Math.round(g.x+col*g.cw)
                        ctx.fillRect(x0-x,y0,Math.round(g.x+(col+1)*g.cw)-x0,y1-y0)
                    }
                }
                ctx.restore()
            }
        }
    }
}
