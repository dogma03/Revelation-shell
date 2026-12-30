pragma ComponentBehavior: Bound
import QtQuick
import "Transition.js" as Morph

// A temporary visual-only layer inside the already locked surface. Loading
// failures skip the effect. Neither input nor authentication waits for it.
Item {
    id: intro
    required property var firstFrame
    required property var layout
    required property var palette
    required property bool mosaic
    required property color backdrop
    required property real dpr
    signal finished()
    clip: true
    property real phase: 0
    property double started: 0
    readonly property bool ready: photo.status === Image.Ready && firstFrame !== undefined && !!firstFrame && width >= 64 && height >= 48
    onReadyChanged: if (ready) dust.requestPaint()
    WallpaperFrame {
        id: wallpaper
        onLoadedChanged: if (loaded && !info) Qt.callLater(intro.finished)
    }
    Rectangle {
        anchors.fill: parent
        color: intro.backdrop
        opacity: 1-Morph.ease(0.64,0.94,intro.phase)
    }
    Image {
        id: photo
        // Canvas.drawImage looks up the default cached image by URL. Keep its
        // native size and apply the same centre crop in both drawing paths.
        anchors.centerIn: parent
        readonly property real fit: Math.max(intro.width/Math.max(1,sourceSize.width),intro.height/Math.max(1,sourceSize.height))
        width: sourceSize.width*fit
        height: sourceSize.height*fit
        source: wallpaper.info?.url ?? ""
        asynchronous: true
        opacity: 1-Morph.ease(0.3,0.46,intro.phase)
        onStatusChanged: if (status === Image.Error) Qt.callLater(intro.finished)
    }
    Timer {
        interval: 520
        running: !intro.started
        onTriggered: intro.finished()
    }
    Timer {
        interval: 40; repeat: true; running: intro.started > 0
        onTriggered: {
            const t = (Date.now()-intro.started)/1550
            if (t < 0 || t >= 1) { intro.finished(); return }
            intro.phase = t
            dust.requestPaint()
        }
    }
    Canvas {
        id: dust
        anchors.fill: parent
        property var points: []
        property var shape
        onPaint: {
            if (!intro.ready) return
            const ctx = getContext("2d")
            const w = intro.layout.width, h = intro.layout.height
            ctx.resetTransform()
            ctx.scale(1/intro.dpr,1/intro.dpr)
            if (!intro.started) {
                if (w < 64 || h < 48) return
                shape = Morph.geometry(w,h)
                const sw = shape.cols*2, sh = shape.rows*2
                const iw = photo.sourceSize.width, ih = photo.sourceSize.height
                const scale = Math.max(w/iw,h/ih)
                ctx.drawImage(photo,(iw-w/scale)/2,(ih-h/scale)/2,w/scale,h/scale,0,0,sw,sh)
                const targets = Morph.destinations(intro.firstFrame,intro.layout,intro.mosaic,intro.palette)
                points = Morph.particles(ctx.getImageData(0,0,sw,sh).data,shape,targets)
                intro.started = Date.now()
            }
            const t = intro.phase
            const {dx,dy} = shape
            ctx.clearRect(0,0,w,h)
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            const size = Math.min(dx*1.6,dy)*0.9
            ctx.font = Math.max(5,Math.round(size+(intro.layout.ch*0.86-size)*Morph.ease(0.5,0.82,t)))+'px "'+WidgetPrefs.asciiFont+'"'
            for (const p of points) {
                const appear = Morph.ease(p.lag,p.lag+0.10,t)
                if (!appear) continue
                if (t < 0.46) {
                    ctx.globalAlpha = appear
                    ctx.fillStyle = intro.backdrop
                    ctx.fillRect(Math.floor(p.x-dx/2),Math.floor(p.y-dy/2),Math.ceil(dx)+1,Math.ceil(dy)+1)
                }
                const f = Morph.ease(0.26+p.lag*0.65,0.83+p.lag*0.34,t)
                const arc = 4*f*(1-f)
                const target = p.destination
                const x = p.x + ((target?.x ?? p.x)-p.x)*f + arc*p.drift
                const y = p.y + ((target?.y ?? p.y+dy*3)-p.y)*f - arc*p.lift
                ctx.globalAlpha = appear*(target ? 1-Morph.ease(0.84,1,t) : 1-Morph.ease(0.1,0.82,f))
                if (target && f > 0.68) {
                    ctx.fillStyle = target.ink
                    ctx.fillText(target.glyph,x,y)
                } else {
                    ctx.fillStyle = p.ink
                    ctx.fillText(p.glyph,x,y)
                }
            }
            ctx.globalAlpha = 1
        }
    }
}
