// Nút bấm. kieu: "chinh" (sáng), "thuong" (viền), "nguyHiem" (đỏ)
import QtQuick
import QtQuick.Controls

Button {
    id: n
    property string kieu: "thuong"
    property real s: 1
    padding: 12 * s; leftPadding: 22 * s; rightPadding: 22 * s
    opacity: enabled ? 1 : 0.4
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    contentItem: Text {
        text: n.text; font.pixelSize: 15 * n.s; font.weight: Font.Medium
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        color: n.kieu === "chinh" ? "#151515" : n.kieu === "nguyHiem" ? "#ffffff" : "#ececec"
    }
    background: Rectangle {
        radius: 10 * n.s
        color: n.kieu === "chinh" ? (n.hovered ? "#ffffff" : "#ececec")
             : n.kieu === "nguyHiem" ? (n.hovered ? "#d0433b" : "#b8352e")
             : (n.hovered ? "#2b2b2b" : "transparent")
        border.width: n.kieu === "thuong" ? 1 : 0; border.color: "#4a4a4a"
        Rectangle {
            anchors.fill: parent; anchors.margins: -4 * n.s; radius: 13 * n.s
            color: "transparent"; border.width: 2; border.color: "#9a9a9a"; visible: n.visualFocus
        }
    }
}
