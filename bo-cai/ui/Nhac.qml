// Dòng nhắc ở cạnh trên màn hình trong lúc dùng thử, có nút Cài
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.plasma.plasma5support as P5

Window {
    id: win
    visible: true; color: "transparent"
    width: khung.implicitWidth; height: khung.implicitHeight
    property bool gon: false
    property bool sapDay: false
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.margins.top: 8
    LayerShell.Window.exclusionZone: 0          // nằm dưới thanh trên, không đè lên
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    May { id: may }
    P5.DataSource { id: chay; engine: "executable"; onNewData: n => disconnectSource(n) }
    Timer {
        interval: 15000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: may.goi("/tinh-trang", null, d => { if (d) win.sapDay = d.tamTrong < d.tamTong * 0.15 })
    }
    onSapDayChanged: if (sapDay) gon = false

    Rectangle {
        id: khung
        implicitWidth: hang.implicitWidth + 24; implicitHeight: hang.implicitHeight + 14
        radius: height / 2; color: win.sapDay ? "#3a1f1d" : "#1c1c1c"; border.width: 1; border.color: win.sapDay ? "#a34b44" : "#4a4a4a"
        RowLayout {
            id: hang
            anchors.centerIn: parent; spacing: 10
            Text {
                Layout.leftMargin: 8; color: "#ececec"; font.pixelSize: 14
                text: win.sapDay ? "Chỗ lưu tạm sắp hết, hãy đóng bớt ứng dụng hoặc khởi động lại" : win.gon ? "Dùng thử" : "Đang dùng thử, tắt máy là mất hết"
            }
            Nut { visible: !win.gon; s: 0.85; padding: 6; leftPadding: 14; rightPadding: 14; kieu: "chinh"; text: "Cài lên máy này"; onClicked: chay.connectSource("/usr/local/lib/penta-bo-cai/penta-hoi cai") }
            Nut { s: 0.85; padding: 6; leftPadding: 12; rightPadding: 12; text: win.gon ? "Mở" : "Thu gọn"; onClicked: win.gon = !win.gon }
        }
    }
}
