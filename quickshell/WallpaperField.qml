pragma ComponentBehavior: Bound
import QtQuick

// Only Wayland hover events over exposed desktop reach this item. No global
// cursor feed, screenshot, mouse-button grabs or continuously running clock.
Item {
    id: field
    WallpaperFrame { id: wallpaper; follow: true }
    HoverHandler {
        id: pointer
        blocking: false
        onPointChanged: if (hovered) field.moveTo(point.position)
        onHoveredChanged: if (hovered) field.moveTo(point.position)
    }
    property point center
    function moveTo(position) {
        center = position
        patch.requestPaint()
    }
    // Match cell_size() in wallpaper-ascii.py, including Python's round-to-even
    // on half pixels. Draw the original coloured glyph tiles, never the photo.
    function cellSize(w, h, style, size) {
        const scale = Math.min(8, Math.max(1, Math.max(w,h)/1920))
        const round = x => x%1 === 0.5 ? 2*Math.round((x-0.5)/2) : Math.round(x)
        const pair = (style === "matrix" ? [[6,8],[8,10],[12,16]] : [[4,6],[6,8],[9,12]])
            [size === "fine" ? 0 : size === "large" ? 2 : 1]
        const cw = round(pair[0]*scale), ch = round(pair[1]*scale)
        if (style === "braille" || style === "teletext") {
            const pitch = round(cw/2)
            return [pitch*2, pitch*(style === "braille" ? 4 : 3)]
        }
        return [style === "petscii" ? ch : cw,ch]
    }
    // Release the full-resolution texture on desktops that are no longer
    // exposed. Keeping it briefly avoids re-decoding each time a tile is crossed.
    Timer { id: release; interval: 15000; onTriggered: picture.keep = false }
    Image {
        id: picture
        property bool keep: false
        visible: false
        asynchronous: true
        // Canvas.drawImage resolves the cached native image by its URL.
        cache: true
        source: keep && wallpaper.info?.ascii ? wallpaper.info.url : ""
        onStatusChanged: if (status === Image.Ready) patch.requestPaint()
    }
    property bool hovering: pointer.hovered
    onHoveringChanged: {
        if (hovering) {
            release.stop()
            picture.keep = true
        } else release.restart()
    }
    property real strength: hovering && picture.status === Image.Ready ? 1 : 0
    Behavior on strength { NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
    onStrengthChanged: patch.requestPaint()
    onWidthChanged: patch.requestPaint()
    onHeightChanged: patch.requestPaint()
    Canvas {
        id: patch
        readonly property int radius: 84
        x: Math.round(field.center.x)-radius
        y: Math.round(field.center.y)-radius
        width: radius*2; height: width
        visible: field.strength > 0 && picture.status === Image.Ready
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            if (!visible || !wallpaper.info?.ascii) return
            const w = picture.sourceSize.width, h = picture.sourceSize.height
            if (w <= 0 || h <= 0 || field.width < 1 || field.height < 1) return
            const [cw,ch] = field.cellSize(w,h,wallpaper.info.style,wallpaper.info.size)
            // swaybg 'fill' centre-crops the same file per output.
            const scale = Math.max(field.width/w,field.height/h)
            const ox = (field.width-w*scale)/2-x, oy = (field.height-h*scale)/2-y
            const ctx = getContext("2d")
            ctx.imageSmoothingEnabled = true
            ctx.clearRect(0,0,width,height)
            ctx.save()
            ctx.beginPath()
            ctx.arc(radius,radius,radius-1,0,2*Math.PI)
            ctx.clip()
            ctx.fillStyle = "#000000"
            ctx.fillRect(0,0,width,height)
            const sx = Math.max(0,Math.floor(-ox/(scale*cw))*cw)
            const sy = Math.max(0,Math.floor(-oy/(scale*ch))*ch)
            for (let v=sy; v<h && oy+v*scale<height; v+=ch) {
                for (let u=sx; u<w && ox+u*scale<width; u+=cw) {
                    const sw = Math.min(w-u,cw), sh = Math.min(h-v,ch)
                    const left = ox+u*scale, top = oy+v*scale
                    const dx = left+sw*scale/2-radius, dy = top+sh*scale/2-radius
                    const d = Math.sqrt(dx*dx+dy*dy)
                    if (d > radius+(sw+sh)*scale/2) continue
                    const falloff = Math.max(0,1-d/radius)
                    const stretch = field.strength*16*falloff*falloff/Math.max(1,d)
                    ctx.drawImage(picture,u,v,sw,sh,left+dx*stretch,top+dy*stretch,sw*scale,sh*scale)
                }
            }
            // Blend into the compositor's scaled wallpaper at the rim. The
            // two samplers can otherwise leave a fine circle at fractional scale.
            const fade = ctx.createRadialGradient(radius,radius,radius*0.48,radius,radius,radius-1)
            fade.addColorStop(0,"#000000")
            fade.addColorStop(1,"transparent")
            ctx.globalCompositeOperation = "destination-in"
            ctx.fillStyle = fade
            ctx.fillRect(0,0,width,height)
            ctx.restore()
        }
    }
}
