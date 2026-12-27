import QtQuick

Timer {
    id: test
    required property var host
    required property var navigation
    required property var column
    property int step: 0
    interval: 240
    repeat: true
    running: true
    function find(name) {
        navigation.destination = name
        return navigation.findItem(column)
    }
    function check(value,message) { if (!value) { Qt.quit(); throw new Error(message) } }
    onTriggered: {
        switch (step++) {
        case 0:
            check(find("externalMouse")?.enabled && !find("externalMouse").checked,"read touchpad")
            check(find("presenting")?.checked && !WidgetPrefs.presenting,"no manual override")
            find("externalMouse").click()
            break
        case 1:
            check(find("externalMouse").checked,"enable external mouse")
            find("externalMouse").click()
            break
        case 2:
            check(!find("externalMouse").checked,"restore touchpad")
            host.goTo("openrgb")
            break
        case 3:
            find("keyboardLightStyle").activated(3)
            check(find("keyboardLightStyle").currentText === "Dominant wallpaper hue","wallpaper source")
            check(!find("keyboardLightScreen") && !find("keyboardSlot-3") && find("keyboardLightBrighten"),
                  "wallpaper controls")
            find("keyboardLightStyle").activated(2)
            find("showCalibration").click()
            find("lightNotifications").click()
            find("lightLayout").click()
            break
        case 4:
            check(!find("keyboardLightScreen") && !!find("keyboardSlot-3"),"palette controls")
            check(new Set(host.lightColors).size >= 6,"built-in colors without a wallpaper palette")
            check(WidgetPrefs.lightColors("#222222",{colors:{color3:"#548fd2"}})[3] === "#548fd2","palette slot")
            find("keyboardSlot-3").click()
            check(find("test-notice").enabled,"cue test")
            find("test-notice").click()
            const blue = find("keyboardTune-blue")
            blue.value = 75
            blue.moved()
            WidgetPrefs.save("language","ru")
            break
        case 5:
            check(find("keyboardLightStyle").currentText === "Палитра системы","source translation")
            check(WidgetPrefs.lightCalibration.blue === 75 && find("lightLayout").checked,"saved levels")
            host.goTo("interaction")
            break
        case 6:
            check(!find("asciiMusic").checked && !find("asciiClock").checked,"first use")
            find("asciiClock").click()
            find("asciiMusic").click()
            break
        default:
            check(WidgetPrefs.asciiMusic && WidgetPrefs.asciiClock,"effects")
            console.log("Live controls passed")
            Qt.quit()
        }
    }
}
