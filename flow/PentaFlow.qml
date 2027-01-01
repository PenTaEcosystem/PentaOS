import QtQuick
import QtQuick.Window
import QtWebEngine

// Cửa sổ PentaFlow: giao diện web do penta-flow phục vụ.
Window {
    title: "PentaFlow"
    width: 1320; height: 840
    minimumWidth: 960; minimumHeight: 600
    visible: true
    color: "#0b0d10"

    WebEngineView {
        anchors.fill: parent
        backgroundColor: "#0b0d10"
        url: "http://127.0.0.1:3930/"
        onNewWindowRequested: function (r) { Qt.openUrlExternally(r.requestedUrl) }
    }
}
