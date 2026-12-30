import QtQuick
import QtTest
import "../quickshell" as Revelation
Item {
    width: 150; height: 32
    Revelation.VolumeInput { id: target; anchors.fill: parent }
    SignalSpy { id: actions; target: target; signalName: "action" }
    SignalSpy { id: menu; target: target; signalName: "openMenu" }
    TestCase {
        name: "VolumeInput"
        when: windowShown
        function test_inputs() {
            mouseWheel(target, 5, 2, 0, 120)
            mouseWheel(target, 140, 30, 0, -120)
            mouseWheel(target, 55, 15, 0, 60)
            mouseWheel(target, 55, 15, 0, 60)
            mouseClick(target, 55, 15, Qt.RightButton)
            mouseClick(target, 55, 15, Qt.LeftButton)
            compare(actions.count, 4)
            compare(actions.signalArguments.map(a => a[0]).join(","), "up,down,up,mute")
            compare(menu.count, 1)
        }
    }
}
