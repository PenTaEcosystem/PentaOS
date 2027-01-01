import QtQuick
import QtQuick.Controls

// Ô nhập một dòng.
TextField {
    color: win.cText
    placeholderTextColor: "#7a7a7a"
    font.pixelSize: 14
    leftPadding: 12
    rightPadding: 12
    implicitHeight: 38
    selectByMouse: true
    background: Rectangle { radius: 9; color: win.cField; border.color: parent.activeFocus ? "#5a5a5a" : win.cBorder }
}
