//@ pragma DefaultEnv QT_QUICK_BACKEND = software
import QtQuick
import Quickshell

// Точка входа:  qs -c kiroshi
// Панель создаётся по одному экземпляру на каждый монитор.
ShellRoot {
    // прогреваем синглтон обоев: при создании он восстанавливает
    // выбранные обои и поднимает hyprpaper, не дожидаясь открытия меню
    readonly property var wallpaper: Wallpaper

    Variants {
        model: Quickshell.screens
        delegate: Bar {}
    }

    Variants {
        model: WidgetPrefs.settingsLoaded && WidgetPrefs.desktopWidgetsEnabled ? Quickshell.screens : []
        delegate: BoundComponent {
            required property var modelData
            source: "DesktopWidgets.qml"
        }
    }

    Launcher {}
    // Release the layer and its contents only after PanelEntrance has
    // finished the closing animation. Reopening during it reuses the layer.
    component Popup: LazyLoader {
        id: popup
        required property bool requested
        property bool retained: false
        active: requested || retained
        readonly property Connections presentation: Connections {
            target: popup.item
            function onVisibleChanged() { popup.retained = popup.item?.visible === true }
        }
    }
    Popup { id: panels; requested: Ui.panelOpen; source: "Panels.qml" }
    Popup { id: audio; requested: Ui.audioOpen; source: "AudioPanel.qml" }
    Toasts {}
    AsciiOsd {}
    AsciiBoot {}
    ToolWindows {}
}
