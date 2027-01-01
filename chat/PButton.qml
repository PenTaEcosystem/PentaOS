import QtQuick
import QtQuick.Controls

// Nút chữ đơn sắc dùng chung.
Rectangle {
    id: b
    property string text: ""
    property bool primary: false
    property bool danger: false
    signal clicked()
    implicitWidth: lbl.implicitWidth + 28
    implicitHeight: 34
    radius: 9
    color: primary ? (m.containsMouse ? "#ffffff" : win.cText) : (m.containsMouse ? win.cHover : "transparent")
    border.color: primary ? "transparent" : (danger ? "#7a3a3a" : win.cBorder)
    opacity: enabled ? 1 : 0.4
    Label {
        id: lbl
        anchors.centerIn: parent
        text: b.text
        font.pixelSize: 13
        color: b.primary ? win.cBg : (b.danger ? "#e08080" : win.cText)
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
