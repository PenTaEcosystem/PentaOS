// Chụp từng màn hình của bộ cài (chạy cùng may-gia.py). qml6 chup.qml -- <thư mục ảnh> <rộng> <cao>
import QtQuick
import QtQuick.Window
import "../ui"
Item {
    id: goc
    readonly property var a: Qt.application.arguments.slice(Qt.application.arguments.indexOf("--") + 1)
    property var w
    property int i: 0
    property var ds: [["hoi", {}], ["o", {}], ["o", { chon: 0 }], ["taiKhoan", {}], ["taiKhoan", { nhap: true }], ["xacNhan", {}], ["cai", {}], ["xong", {}], ["loi", {}]]
    Main { id: m; visibility: Window.Windowed; width: Number(goc.a[1]); height: Number(goc.a[2]) }
    function tim(it, t) { if (!it) return null; if (it.nhan === t && it.visible) return it; for (const c of it.children || []) { const r = tim(c, t); if (r) return r } return null }
    Timer {
        interval: 900; repeat: true; running: true
        property bool dat: false
        onTriggered: {
            if (!dat) {
                if (goc.i >= goc.ds.length) return Qt.quit()
                const [t, o] = goc.ds[goc.i]
                m.trang = t
                if (o.chon !== undefined) m.oChon = m.dsO[o.chon]
                if (o.nhap) { goc.tim(m.contentItem, "Tên của bạn").text = "Nguyen An"; goc.tim(m.contentItem, "Mật khẩu").text = "matkhau123"; goc.tim(m.contentItem, "Gõ lại mật khẩu").text = "matkhau12" }
                if (t === "cai") m.tienDo = { phanTram: 43, buoc: "Chép PentaOS vào máy" }
                if (t === "loi") m.tienDo = { phanTram: 43, buoc: "", loi: "Ổ này đang được mở." }
                dat = true
            } else {
                m.contentItem.grabToImage(r => { r.saveToFile(goc.a[0] + "/" + goc.i + "-" + goc.ds[goc.i][0] + ".png"); goc.i++; dat = false })
                dat = false; stop(); Qt.callLater(start)
            }
        }
    }
}
