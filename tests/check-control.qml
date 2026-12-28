// test_control.py stages this scene with an isolated config and local imports.
import QtQuick
import Quickshell
import "control" as Control

ShellRoot {
    id: check
    readonly property var prefs: Control.WidgetPrefs
    property int step: 0
    property int style: 0
    property string committed: ""
    Control.ControlPalette { id: colors }
    FloatingWindow {
        implicitWidth: 260
        implicitHeight: 120
        Control.WallpaperPreview {
            id: wall
            imagePath: Quickshell.env("HOME") + "/wall.ppm"
            effect: "none"
            strength: 0
            textColor: colors.ink
        }
        Control.PanelEntrance {
            id: card
            anchors.fill: parent
            requested: false
            color: colors.surface
            effectInk: colors.accent
        }
    }

    function verify(value, message) {
        if (!value) throw new Error(message)
    }
    function advance() {
        if (!prefs.settingsLoaded || card.animating) return
        switch (step) {
        case 0:
            if (!colors.wal.scheme) return
            verify(colors.background.toString() === "#090910" && colors.accent.toString() === "#99bbcc", "palette")
            verify(prefs.panelEffect === "slide", "legacy ASCII preference")
            verify(prefs.asciiWidgets.length === 9 && prefs.isAsciiWidget("topology") && prefs.isAsciiWidget("artSigil")
                    && prefs.isAsciiWidget("lifetime") && prefs.position(prefs.widgetByKey.get("lifetime")) === 0, "widget catalog")
            verify(prefs.asciiWallpaperMode === "plain", "wallpaper off by default")
            verify(JSON.stringify(prefs.wallpaperStyles) === Quickshell.env("WALLPAPER_STYLES"), "style catalog")
            verify(prefs.wallpaperStyleNames[prefs.wallpaperStyles.indexOf("matrix")] === "Матрица", "style in Russian")
            prefs.save("language", "en")
            verify(prefs.wallpaperStyleNames[prefs.wallpaperStyles.indexOf("matrix")] === "Matrix", "style in English")
            prefs.saveValues({language:"ru", asciiWallpaperStyle:"bad", asciiWallpaperSize:42, asciiWallpaper:true})
            verify(prefs.asciiWallpaperMode === "classic/normal", "wallpaper defaults")
            prefs.saveValues({asciiWallpaperStyle:"block", asciiWallpaperSize:"fine"})
            prefs.saveValues({widgetOrder:["ram","stale","ram","cpu"],ram:3,cpu:3})
            const zones = prefs.widgetZones
            verify(zones[3][0][0] === "ram" && zones[3][1][0] === "cpu", "first valid occurrence")
            verify(zones.reduce((n, items) => n + items.length, 0) === prefs.catalog.length, "complete catalog")
            prefs.placeWidget("artPlanet", 1, 0)
            prefs.placeWidget("artPlanet", 2, 0)
            prefs.saveValues({asciiEnabled:false, panelStyle:"ascii", panelSpeed:0.5, accent:"#efbb56"})
            verify(!prefs.enabled("artPlanet") && prefs.panelEffect === "slide", "ASCII off")
            verify(prefs.asciiWallpaperMode === "block/fine", "independent wallpaper settings")
            verify(colors.accent.toString() === "#efbb56", "manual accent")
            prefs.save("asciiEnabled", true)
            verify(prefs.enabled("artPlanet") && prefs.widgetZones[2][0][0] === "artPlanet", "layout preserved")
            prefs.editorOutput = "DP-1"
            prefs.placeWidget("artPlanet",4,0)
            verify(prefs.widgetZones[4][0][0] === "artPlanet","individual monitor")
            verify(prefs.zonesFor("DP-2")[2][0][0] === "artPlanet","untouched screen")
            prefs.editorOutput = ""
            prefs.placeWidget("ram",1,0)
            verify(prefs.position(prefs.catalog.find(i => i[0] === "ram"),"DP-1") === 3,"independent layout")
            prefs.editorOutput = "DP-1"
            prefs.resetWidgets()
            verify(!prefs.hasLayout("DP-1") && prefs.widgetZones[1][0][0] === "ram","return to shared")
            prefs.editorOutput = ""
            prefs.coveredOutputs = Quickshell.screens.map(s => s.name)
            verify(!prefs.enabled("artPlanet"),"covered screens")
            prefs.coveredOutputs = []
            verify(prefs.enabled("artPlanet"),"uncovered screens")
            verify(prefs.panelDuration("ascii") === 480, "slow setting")
            step = 1
            break
        case 1:
            prefs.saveValues({panelStyle:prefs.panelStyles[style], panelSpeed:3})
            verify(card.effect === prefs.panelStyles[style] && card.duration > 0, "effect")
            card.requested = true
            step = 2
            break
        case 2:
            verify(card.present && card.progress === 1, "opening " + card.effect)
            card.requested = false
            step = 3
            break
        case 3:
            verify(!card.present && card.progress === 0, "closing " + card.effect)
            step = ++style < prefs.panelStyles.length ? 1 : 4
            break
        case 4:
            prefs.save("panelAnimations", false)
            verify(card.duration === 0 && prefs.panelStyle === "unfold", "effect preserved")
            card.requested = true
            step = 5
            break
        case 5:
            verify(card.present && card.progress === 1, "instant open")
            prefs.saveValues({panelAnimations:true, powerMode:"eco"})
            verify(card.duration === 0, "power saving")
            card.requested = false
            step = 6
            break
        case 6:
            verify(!card.present, "instant close")
            verify(!wall.failed, "wallpaper preview failure")
            if (!wall.interactive) return
            verify(wall.zoomed && wall.rendered.startsWith("data:image/png;base64,"), "native crop")
            committed = wall.rendered
            wall.highlightedStyle = prefs.wallpaperStyles.indexOf("matrix")
            step = 7
            break
        case 7:
            verify(!wall.failed, "comparison failure")
            if (!wall.interactive) return
            verify(wall.comparing && committed !== wall.rendered, "hover preview")
            verify(prefs.asciiWallpaperMode === "block/fine", "hover keeps applied wallpaper")
            wall.highlightedStyle = -1
            verify(wall.ready && wall.rendered === committed && !wall.comparing, "cancel comparison")
            step = 8
            break
        case 8:
            // The cached URL is immediately restored, then Qt decodes it asynchronously.
            if (!wall.interactive) return
            wall.inspect(100, 45)
            step = 9
            break
        case 9:
            verify(!wall.failed, "wallpaper overview failure")
            if (!wall.interactive) return
            verify(!wall.zoomed && wall.rendered !== committed
                && wall.rendered.startsWith("data:image/png;base64,"), "wallpaper overview")
            wall.inspect(0, wall.height/2)
            verify(!wall.zoomed, "outside picture")
            wall.inspect(wall.width/2, wall.height/2)
            verify(wall.zoomed && Math.abs(wall.samplePoint.x - 0.5) < 0.001
                && Math.abs(wall.samplePoint.y - 0.5) < 0.001, "manual focus")
            step = 10
            break
        case 10:
            verify(!wall.failed, "manual crop failure")
            if (!wall.interactive) return
            wall.inspect(0, 0)
            verify(wall.ready && !wall.zoomed, "overview cached")
            prefs.save("asciiWallpaper", false)
            verify(wall.original && prefs.asciiWallpaperSize === "fine", "wallpaper switch")
            console.log("Control checks passed")
            Qt.quit()
        }
    }
    Timer {
        interval: 25
        running: true
        repeat: true
        onTriggered: {
            try { check.advance() }
            catch (error) { console.error(error.message); Qt.quit() }
        }
    }
}
