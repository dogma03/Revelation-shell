import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: test
    readonly property string first: Quickshell.env("FIRST")
    readonly property string last: Quickshell.env("LAST")
    readonly property string external: Quickshell.env("EXTERNAL")
    readonly property var picker: panel.item && Array.from(panel.item.children).find(c => c instanceof PalettePicker)
    readonly property var editor: picker && Array.from(picker.children).find(c => c instanceof WallpaperFilter)
    readonly property var grid: panel.item && Array.from(panel.item.children).find(c => c instanceof GridView)

    FloatingWindow {
        visible: true
        implicitWidth: 630
        implicitHeight: 760
        Loader {
            id: panel
            active: Ui.wallpaperOpen
            sourceComponent: WallpaperContent { width: 590 }
        }
    }
    FileView {
        id: hold
        path: Quickshell.env("HOME") + "/hold"
        printErrors: false
        blockWrites: true
    }
    FileView {
        id: saved
        path: Wallpaper.reader.path
        blockWrites: true
        atomicWrites: true
    }
    function check(ok, message) {
        if (!ok) {
            Qt.quit()
            throw new Error("Step " + driver.step + " " + message)
        }
    }
    function selected(path) {
        check(panel.item.selection === path && picker.imagePath === path && editor.imagePath === path,
              "expected " + path + ", got " + picker.imagePath)
    }
    Connections {
        target: Wallpaper
        function onSelectionChanged() {
            if (driver.step >= 4 && driver.step <= 7)
                test.check(Wallpaper.selection === test.last, "earlier render displaced the last click")
        }
    }
    Timer {
        id: driver
        interval: 40
        running: true
        repeat: true
        property int step: 0
        onTriggered: {
            switch (step) {
            case 0:
                if (Wallpaper.changingWallpaper || !Wallpaper.current || !WidgetPrefs.settingsLoaded) return
                Wallpaper.releaseGallery.interval = 80
                Ui.toggleWallpaper(null)
                break
            case 1:
                test.check(!Wallpaper.ready, "listing should be delayed")
                test.selected(test.first)
                test.editor.effect = "dim"
                test.editor.edited()
                Wallpaper.refresh()
                break
            case 2: {
                if (!Wallpaper.ready || Wallpaper.changingWallpaper) return
                const tile = test.grid.itemAtIndex(40)
                test.check(tile?.isCurrent && tile.y >= test.grid.contentY &&
                           tile.y + tile.height <= test.grid.contentY + test.grid.height, "reveal saved tile")
                test.check(Wallpaper.filterSettings.join(" ") === "dim 36", "edit before listing")
                hold.setText("hold")
                WidgetPrefs.save("asciiWallpaper", true)
                break
            }
            case 3:
                if (!Wallpaper.changingWallpaper) return
                panel.item.chooseWallpaper(test.last)
                test.editor.effect = "sepia"
                test.editor.strength = 67
                test.editor.edited()
                test.picker.choosePreset("Soft")
                test.selected(test.last)
                Ui.closeAll()
                break
            case 4:
                if (Wallpaper.ready || Wallpaper.lister.running) return
                test.check(!panel.item && Wallpaper.changingWallpaper, "discard only the chooser")
                Ui.toggleWallpaper(null)
                break
            case 5:
                test.selected(test.last)
                test.check(test.picker.preset === "Soft" && test.editor.effect === "sepia" &&
                           test.editor.strength === 67, "restore pending edits")
                Wallpaper.refresh()
                hold.setText("")
                break
            case 6:
                if (!Wallpaper.ready || Wallpaper.changingWallpaper) return
                test.selected(test.last)
                test.check(Wallpaper.current === test.last && test.grid.itemAtIndex(41)?.isCurrent,
                           "commit new image in ASCII mode")
                test.picker.choosePreset("Vibrant")
                break
            case 7:
                if (Wallpaper.changingWallpaper) return
                test.selected(test.last)
                WidgetPrefs.save("asciiWallpaper", false)
                break
            case 8:
                if (Wallpaper.redrawDelay.running || Wallpaper.redrawRequested || Wallpaper.changingWallpaper) return
                test.selected(test.last)
                // Another instance may apply a file outside the gallery.
                saved.setText(test.external + "\n")
                break
            case 9:
                if (Wallpaper.current !== test.external) return
                test.selected(test.external)
                test.check(!test.grid.itemAtIndex(40)?.isCurrent, "ignore identical basenames")
                panel.item.chooseWallpaper(test.external + ".missing")
                break
            case 10:
                if (Wallpaper.changingWallpaper) return
                test.check(!!Wallpaper.failure, "failed setter")
                test.selected(test.external)
                console.log("Wallpaper selection passed")
                Qt.quit()
            }
            ++step
        }
    }
}
