// Thẻ lựa chọn lớn ở màn hình đầu: tên, một câu tóm tắt, các dòng "việc: kết quả"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

AbstractButton {
    id: t
    property real s: 1
    property string tomTat
    property string nut
    property bool chinh: false
    property var dong: []          // [[việc, kết quả, cần chú ý?], ...]
    padding: 26 * s
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    background: Rectangle {
        radius: 16 * t.s; color: t.hovered || t.visualFocus ? "#262626" : "#202020"
        border.width: t.visualFocus ? 2 : 1; border.color: t.hovered || t.visualFocus ? "#8a8a8a" : "#3a3a3a"
    }
    contentItem: ColumnLayout {
        spacing: 0
        Text { text: t.text; color: "#f2f2f2"; font.family: "Noto Serif"; font.pixelSize: 25 * t.s }
        Text {
            Layout.fillWidth: true; Layout.topMargin: 6 * t.s; Layout.bottomMargin: 16 * t.s
            text: t.tomTat; color: "#b4b4b4"; font.pixelSize: 14.5 * t.s; wrapMode: Text.WordWrap
        }
        Repeater {
            model: t.dong
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: 0
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#333333" }
                RowLayout {
                    Layout.fillWidth: true; Layout.topMargin: 9 * t.s; Layout.bottomMargin: 9 * t.s; spacing: 12 * t.s
                    Text {
                        Layout.preferredWidth: 118 * t.s; Layout.alignment: Qt.AlignTop
                        text: modelData[0]; color: "#9a9a9a"; font.pixelSize: 13.5 * t.s; wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                        text: modelData[1]; color: modelData[2] ? "#f0a8a2" : "#ececec"; font.pixelSize: 13.5 * t.s; wrapMode: Text.WordWrap
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        Rectangle {
            Layout.fillWidth: true; Layout.topMargin: 14 * t.s; implicitHeight: 44 * t.s; radius: 10 * t.s
            color: t.chinh ? "#ececec" : "transparent"; border.width: t.chinh ? 0 : 1; border.color: "#5a5a5a"
            Text { anchors.centerIn: parent; text: t.nut; font.pixelSize: 15 * t.s; font.weight: Font.Medium; color: t.chinh ? "#151515" : "#ececec" }
        }
    }
}
