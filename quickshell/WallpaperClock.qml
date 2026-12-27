pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// The strokes follow the wallpaper's character grid and use its own tiles.
// Fill thin/dark areas with high-density # cells in the current accent.
Item {
    id: clock
    required property var picture
    required property var grid
    required property color ink
    SystemClock { id: minute; precision: SystemClock.Minutes }
    property string digits: Qt.formatTime(minute.date,"hhmm")
    readonly property var glyphs: [
        [14,17,19,21,25,17,14], [4,12,4,4,4,4,14],
        [14,17,1,2,4,8,31], [30,1,1,14,1,1,30],
        [2,6,10,18,31,2,2], [31,16,16,30,1,1,30],
        [14,16,16,30,17,17,14], [31,1,2,4,8,8,8],
        [14,17,17,14,17,17,14], [14,17,17,15,1,1,14]
    ]
    readonly property var layout: {
        const g = grid
        if (!g || !width || !height) return null
        const unit = Math.min(width*0.015,height*0.029)
        const cols = Math.max(1,Math.round(unit/g.cw))
        const rows = Math.max(1,Math.round(unit/g.ch))
        // At least one whole source cell per stroke, including on a small image.
        if (g.cw*cols*25 > width*0.90 || g.ch*rows*7 > height*0.60) return null
        const left = Math.round((width/2-g.x)/g.cw-12.5*cols)
        const top = Math.round((height/2-g.y)/g.ch-3.5*rows)
        const x = Math.round(g.x+left*g.cw), y = Math.round(g.y+top*g.ch)
        return {g,cols,rows,x,y,dx:g.x+left*g.cw-x,dy:g.y+top*g.ch-y,
                pad:Math.max(2,Math.ceil(unit*0.42))}
    }
    onDigitsChanged: stamp.requestPaint()
    onLayoutChanged: stamp.requestPaint()
    onInkChanged: stamp.requestPaint()
    Canvas {
        id: stamp
        objectName: "wallpaperClock"
        readonly property var dataGrid: clock.layout
        x: dataGrid ? dataGrid.x-dataGrid.pad : 0
        y: dataGrid ? dataGrid.y-dataGrid.pad : 0
        width: dataGrid ? Math.ceil(dataGrid.g.cw*25*dataGrid.cols)+dataGrid.pad*2+1 : 0
        height: dataGrid ? Math.ceil(dataGrid.g.ch*7*dataGrid.rows)+dataGrid.pad*2+1 : 0
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const m = dataGrid
            if (!m || clock.picture.status !== Image.Ready || !/^\d{4}$/.test(clock.digits)) return
            const g = m.g
            const ctx = getContext("2d")
            const xx = col => m.pad+Math.round(m.dx+col*g.cw)
            const yy = row => m.pad+Math.round(m.dy+row*g.ch)
            const cells = []
            for (let i=0;i<4;++i) {
                const digit = clock.glyphs[Number(clock.digits[i])]
                for (let j=0;j<7;++j) {
                    for (let k=0;k<5;++k) {
                        if (digit[j] & (16>>k)) cells.push([[0,6,14,20][i]+k,j])
                    }
                }
            }
            cells.push([12,2],[12,4])
            ctx.save()
            ctx.clearRect(0,0,width,height)
            // Darken a narrow outline only. The area between digits is untouched.
            ctx.fillStyle = "rgba(0,0,0,0.82)"
            for (const [i,j] of cells) {
                const x0=xx(i*m.cols), y0=yy(j*m.rows)
                ctx.fillRect(x0-m.pad,y0-m.pad,xx((i+1)*m.cols)-x0+2*m.pad,yy((j+1)*m.rows)-y0+2*m.pad)
            }
            ctx.beginPath()
            for (const [i,j] of cells) {
                const x0=xx(i*m.cols), y0=yy(j*m.rows)
                ctx.rect(x0,y0,xx((i+1)*m.cols)-x0,yy((j+1)*m.rows)-y0)
            }
            ctx.clip()
            const sx=(x-g.x)/g.scale, sy=(y-g.y)/g.scale
            ctx.drawImage(clock.picture,sx,sy,width/g.scale,height/g.scale,0,0,width,height)
            ctx.globalCompositeOperation = "lighter"
            ctx.drawImage(clock.picture,sx,sy,width/g.scale,height/g.scale,0,0,width,height)
            const tint=clock.ink
            const dense = Qt.rgba(0.60+0.40*tint.r,0.60+0.40*tint.g,0.60+0.40*tint.b,1)
            ctx.globalCompositeOperation = "source-over"
            for (const [i,j] of cells) {
                for (let r=j*m.rows;r<(j+1)*m.rows;++r) {
                    for (let c=i*m.cols;c<(i+1)*m.cols;++c) {
                        // Retain the original tile in every third cell. Replace
                        // the others completely, so two glyphs never overlap.
                        if ((c+r)%3 === 0 && m.rows*m.cols >= 3) continue
                        const left=xx(c), top=yy(r)
                        const w=xx(c+1)-left, h=yy(r+1)-top
                        const stroke=Math.max(1,Math.round(Math.min(w,h)*0.15))
                        ctx.fillStyle = "#000000"
                        ctx.fillRect(left,top,w,h)
                        ctx.fillStyle = dense
                        for (const t of [0.27,0.65]) {
                            ctx.fillRect(left+Math.floor(t*w),top,stroke,Math.max(1,h-1))
                            ctx.fillRect(left,top+Math.floor(t*h),Math.max(1,w-1),stroke)
                        }
                    }
                }
            }
            ctx.restore()
        }
    }
}
