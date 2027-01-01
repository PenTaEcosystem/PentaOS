// Ô nhập có nhãn phía trên và dòng ghi chú (hoặc lỗi) phía dưới
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: o
    property real s: 1
    property string nhan
    property string ghiChu
    property string loi
    property alias text: f.text
    property alias echoMode: f.echoMode
    property alias input: f
    spacing: 5 * s
    Text { text: o.nhan; color: "#ececec"; font.pixelSize: 14 * o.s }
    TextField {
        id: f
        Layout.fillWidth: true
        font.pixelSize: 16 * o.s; color: "#ececec"; padding: 10 * o.s; leftPadding: 12 * o.s
        selectByMouse: true; selectionColor: "#5a5a5a"; placeholderTextColor: "#6f6f6f"
        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        background: Rectangle {
            radius: 8 * o.s; color: "#262626"; border.width: f.activeFocus ? 2 : 1
            border.color: o.loi ? "#d0655e" : f.activeFocus ? "#bdbdbd" : "#4a4a4a"
        }
    }
    Text {
        Layout.fillWidth: true; wrapMode: Text.WordWrap
        text: o.loi || o.ghiChu; visible: text !== ""
        color: o.loi ? "#ee8d86" : "#9a9a9a"; font.pixelSize: 12.5 * o.s
    }
}
