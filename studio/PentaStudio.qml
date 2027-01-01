import QtQuick
import QtQuick.Window
import QtWebEngine

// Cửa sổ PentaStudio: giao diện web do penta-studio phục vụ (URL là tham số cuối).
Window {
    id: win
    title: "PentaStudio"
    width: 1180; height: 820
    minimumWidth: 860; minimumHeight: 600
    visible: true
    color: "#0b0d10"

    WebEngineView {
        anchors.fill: parent
        backgroundColor: "#0b0d10"
        url: "http://127.0.0.1:3920/"
        onNewWindowRequested: function (r) { Qt.openUrlExternally(r.requestedUrl) }
    }
}
