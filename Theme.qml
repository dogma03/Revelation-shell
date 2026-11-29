pragma Singleton
import QtQuick

// ---------------------------------------------------------------
//  ЕДИНЫЙ ФАЙЛ НАСТРОЕК. Меняешь здесь — меняется вся оболочка.
//  Палитра взята из kiroshi-shell (config/quickshell/Theme.qml).
// ---------------------------------------------------------------
QtObject {

    // ---- палитра -------------------------------------------------
    readonly property color bg:       "#081020"   // фон панелей
    readonly property color surface:  "#0e1a30"   // карточки
    readonly property color surfaceA: "#e60e1a30"  // карточки с альфой
    readonly property color line:     "#16233a"   // разделители, рамки
    readonly property color fg:       "#c9d1db"   // основной текст
    readonly property color muted:    "#8fa3b8"   // вторичный текст
    readonly property color dim:      "#3a4a63"   // подписи, пустые воркспейсы
    readonly property color accent:   "#4fa3ae"   // акцент (бирюза)
    readonly property color warn:     "#ffa62b"   // предупреждение (батарея)
    readonly property color alert:    "#e60000"   // ошибка, критично

    // ---- типографика ---------------------------------------------
    // Терминальный вид: всё моноширинным.
    // Если поставишь шрифты из kiroshi-shell — можно выставить
    //   ui: "Rajdhani"   text: "Tektur"
    readonly property string mono: "JetBrainsMono Nerd Font Mono"
    readonly property string ui:   "JetBrainsMono Nerd Font Mono"
    readonly property string text: "JetBrainsMono Nerd Font Mono"
    readonly property int fontSize: 12
    readonly property int letterSpacing: 1

    // ---- геометрия ------------------------------------------------
    readonly property int barHeight: 30
    readonly property int pad: 10
    readonly property int gap: 6
    readonly property int radius: 0        // 0 = строго терминально, без скруглений

    // ---- поведение ------------------------------------------------
    readonly property string barPosition: "top"     // "top" или "bottom"
    readonly property string brand: "KIROSHI"       // "" — скрыть логотип
    readonly property bool kanjiWeekday: true       // 金 вместо Fri
    readonly property bool blinkCursor: true        // мигающий блок в конце бара
    readonly property bool showCpu: true
    readonly property bool showMem: true
    readonly property bool showBat: true
    readonly property bool showVolume: true
    readonly property bool showMedia: true
    readonly property bool showWallpaper: true
    readonly property bool showPower: true
    readonly property int mediaMaxWidth: 220
    readonly property int telemetryInterval: 2      // сек. между замерами, см. scripts/telemetry.sh

    // ---- уведомления ---------------------------------------------
    readonly property bool showNotifications: true
    readonly property int toastWidth: 340           // ширина всплывающего тоста
    readonly property int toastTimeout: 6           // сек. для уведомлений с timeout=-1
    readonly property int toastMax: 3               // сколько тостов видно одновременно
    readonly property int notifHistoryMax: 60       // глубина истории

    // ---- трей / сеть / bluetooth / раскладка ---------------------
    readonly property bool showTray: true
    readonly property bool showWifi: true
    readonly property bool showBluetooth: true
    readonly property bool showLayout: true
    readonly property int panelWidth: 400           // панели уведомлений / wifi / bt

    // ---- лаунчер ---------------------------------------------------
    readonly property int launcherWidth: 640
    readonly property int launcherRows: 8           // сколько строк видно
    readonly property int launcherRowHeight: 30
}
