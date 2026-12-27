pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "Gallery.js" as Gallery
import "Glyphs.js" as Glyphs
import "Teletext.js" as Teletext

Rectangle {
    id: saver
    FileView {
        id: preset
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/wallpaper-preset"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: wal.custom = text().trim().startsWith("custom:")
        onLoadFailed: wal.custom = false
    }
    WalPalette { id: wal; custom: false }
    color: WidgetPrefs.tone(wal.scheme?.special.background ?? "#0c0d10")
    readonly property color foreground: WidgetPrefs.tone(wal.scheme?.special.foreground ?? "#e7e9ed")
    readonly property color accent: WidgetPrefs.tone(WidgetPrefs.accent || wal.scheme?.colors.color4 || "#a4a8b2")
    readonly property color secondary: wal.scheme?.colors.color6 ? WidgetPrefs.tone(wal.scheme.colors.color6) : foreground
    readonly property var tones: [
        wal.blend(color, accent, 0.55).toString(), accent.toString(),
        wal.blend(accent, secondary, 0.5).toString(), secondary.toString(),
        foreground.toString(), secondary.toString(), accent.toString(),
        wal.blend(accent, foreground, 0.5).toString()
    ]
    // Express both the luminance ramp and ANSI inks in the desktop palette.
    // Very dark terminal inks (especially color0) can match the background.
    function contrast(ink) {
        const delta = 0.30 * (ink.r - color.r) + 0.59 * (ink.g - color.g) + 0.11 * (ink.b - color.b)
        return Math.abs(delta) < 0.18 ? wal.blend(ink, foreground, 0.32) : ink
    }
    readonly property var inks: {
        const main = contrast(accent), other = contrast(secondary)
        const ramp = [
            wal.blend(color, main, 0.24), wal.blend(color, main, 0.40),
            wal.blend(color, main, 0.58), wal.blend(color, main, 0.79),
            main, other, wal.blend(main, foreground, 0.66), foreground
        ]
        const fallback = [ramp[1], other, main, ramp[6], main, ramp[3], other, foreground]
        for (let i = 0; i < 8; ++i) {
            const hex = wal.scheme?.colors["color" + i]
            const ink = i === 4 ? main : /^#[0-9a-f]{6}$/i.test(hex) ? WidgetPrefs.tone(hex) : fallback[i]
            ramp.push(contrast(ink))
        }
        return ramp.map(c => c.toString())
    }
    readonly property bool kana: WidgetPrefs.installedFonts.some(name => name.includes("Noto Sans CJK"))
    property bool preview: false
    property bool paused: false
    property bool previewGallery: false
    readonly property bool photoRequested: WidgetPrefs.ascii("asciiPhoto") && !WidgetPrefs.presenting
        && !(preview && previewGallery)
    readonly property bool photoActive: photoRequested && !!photo.item?.ready
    readonly property bool galleryVisible: !photoRequested || !!photo.item?.failed
    function replay() {
        if (photoActive) photo.item.replay()
        else {
            previewGallery = false
            frame = 0
            if (position === 0) introDone = false
        }
        paused = false
    }
    property var playlist: Gallery.playlist(preview)
    property int position: 0
    readonly property var selection: playlist[position]
    readonly property var group: Gallery.groups[selection.group]
    readonly property bool classic: !!group.classic
    readonly property var eye: Gallery.eyeScene(selection)
    readonly property real frameSeconds: 0.085
    readonly property real endFrame: eye ? eye.duration / frameSeconds : 140
    readonly property bool animated: preview || !WidgetPrefs.savingPower
    property int styleIndex: Math.floor(Math.random() * 3)
    // Keep the original scene and banner timings, independent of refresh rate.
    property real frame: 4
    function nextScene() {
        if (position + 1 === playlist.length) {
            playlist = Gallery.playlist()
            position = 0
        } else ++position
        if (classic) styleIndex = (styleIndex + 1) % 3
        frame = 0
    }
    property bool introDone: false
    function browse(styleStep, sceneStep) {
        if (preview && photoActive) previewGallery = true
        introDone = true
        const count = Gallery.groups.length
        const style = (selection.group + styleStep + count) % count
        const size = Gallery.groups[style].scenes.length
        const variant = styleStep ? 0 : (selection.index + sceneStep + size) % size
        position = playlist.findIndex(item => item.group === style && item.index === variant)
        frame = paused ? 60 : 4
    }
    onSelectionChanged: scene.requestPaint()
    onFrameChanged: scene.requestPaint()
    onVisibleChanged: {
        if (visible) scene.requestPaint()
        else introDone = true
    }
    onPausedChanged: if (paused) introDone = true
    onAnimatedChanged: scene.requestPaint()

    Timer {
        id: tick
        interval: saver.preview || WidgetPrefs.powerMode === "performance" ? 33 : 50
        property double previous: 0
        onRunningChanged: previous = Date.now()
        running: saver.visible && saver.galleryVisible && saver.animated && !saver.paused && !intro.active
        repeat: true
        onTriggered: {
            const now = Date.now()
            const elapsed = previous ? Math.max(0, Math.min(150, now - previous)) : interval
            previous = now
            const next = saver.frame + elapsed / (1000 * saver.frameSeconds)
            if (next >= saver.endFrame) saver.nextScene()
            else saver.frame = next
        }
    }
    Item {
        anchors.fill: parent
        visible: saver.galleryVisible
        opacity: tick.running ? Math.min(1, (saver.frame + 1) / 5, (saver.endFrame - saver.frame) / 5) : 1
        Canvas {
            id: scene
            anchors.fill: parent
            antialiasing: true
            opacity: saver.classic ? 0.58 : 1
            readonly property real dpr: Screen.devicePixelRatio
            readonly property var layout: Gallery.layout(Math.round(width*dpr), Math.round(height*dpr), dpr, saver.group)
            readonly property int cols: layout.cols
            readonly property int lines: layout.lines
            readonly property var palette: saver.eye
                ? saver.eye.palette(saver.color, saver.foreground, saver.accent, saver.secondary, wal.blend)
                : saver.classic ? saver.tones : saver.inks
            readonly property var atlas: Glyphs.atlas(layout.cw, layout.ch, WidgetPrefs.asciiFont, palette)
            property var buffer
            onAtlasChanged: requestPaint()
            // Qt can discard the backing image while the canvas is hidden.
            onAvailableChanged: if (!available) atlas.previous = null
            onVisibleChanged: if (!visible) atlas.previous = null
            onPaint: {
                if (!visible || layout.width < 32 || layout.height < 32) return
                if (!buffer || buffer.w !== cols || buffer.h !== lines)
                    buffer = Gallery.grid(cols, lines, saver.kana)
                const seconds = saver.eye && !saver.animated ? saver.eye.still : saver.frame * saver.frameSeconds
                Gallery.render(buffer, saver.selection, seconds, saver.styleIndex)
                const ctx = getContext("2d")
                // Match the physical coordinates used by getImageData, including
                // after moving a preview between displays with different scales.
                ctx.resetTransform()
                ctx.scale(1/dpr, 1/dpr)
                if (saver.group.mosaic) Teletext.paint(ctx, buffer, palette, layout, atlas)
                else Glyphs.paint(ctx, buffer, layout, atlas, saver.classic, true)
            }
        }
        Loader {
            anchors.centerIn: parent
            active: saver.classic && saver.galleryVisible
            sourceComponent: KiroshiBanner {
                availableWidth: Math.max(1, Math.min(saver.width * 0.9, saver.height * 2.1, 1150))
                height: Math.min(saver.height, availableWidth * 0.49)
                sceneColors: saver.tones
                styleIndex: saver.styleIndex
                animated: saver.animated
                frame: saver.frame
            }
        }
    }
    Loader {
        id: intro
        anchors.fill: parent
        active: saver.galleryVisible && !saver.introDone && saver.visible && !saver.paused && saver.position === 0
            && saver.frame <= 6 && WidgetPrefs.asciiTransition
        sourceComponent: WallpaperTransition {
            firstFrame: scene.buffer
            layout: scene.layout
            palette: scene.palette
            backdrop: saver.color
            mosaic: !!saver.group.mosaic
            dpr: scene.dpr
            onFinished: saver.introDone = true
        }
    }
    Loader {
        id: photo
        anchors.fill: parent
        active: saver.visible && saver.photoRequested
        visible: saver.photoActive
        sourceComponent: PhotoScene {
            animated: saver.animated
            paused: saver.paused
            face: WidgetPrefs.asciiFont
            speed: WidgetPrefs.asciiSpeed
        }
    }
}
