//@ pragma DefaultEnv QT_QUICK_BACKEND = software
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
        model: Quickshell.screens
        delegate: DesktopWidgets {}
    }

    Launcher {}
    Panels {}
    AudioPanel {}
    Toasts {}
    AsciiOsd {}
    AsciiBoot {}
    ToolWindows {}
}
