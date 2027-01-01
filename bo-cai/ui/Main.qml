// PentaOS trên ổ mang đi: hỏi Dùng thử hay Cài lên máy này, rồi cài.
// Chạy: penta-hoi [hoi|cai]   ("cai" = mở từ dòng nhắc khi đang dùng thử)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "logo"

Window {
    id: win
    title: "PentaOS"
    visible: true; visibility: Window.FullScreen
    color: "#171717"
    width: 1366; height: 768

    readonly property bool moTuDungThu: Qt.application.arguments.indexOf("cai") > 0
    readonly property real s: Math.max(0.8, Math.min(width / 1366, height / 768))
    property string trang: moTuDungThu ? "o" : "hoi"          // hoi | o | taiKhoan | xacNhan | cai | xong | loi
    property var dsO: []
    property var oChon: null
    property var mayNay: ({ coSac: true, uefi: true, bietO: true })
    property string baoLoi: ""
    property var tienDo: ({ phanTram: 0, buoc: "" })

    May { id: may }

    function quayLai() { if (moTuDungThu) Qt.quit(); else trang = "hoi" }
    function napO() {
        baoLoi = ""
        may.goi("/tinh-trang", null, (d, l) => { if (d) mayNay = d; else baoLoi = l })
        may.goi("/o-dia", null, (d, l) => {
            if (!d) { baoLoi = l; return }
            dsO = d
            if (oChon && !d.some(x => x.o === oChon.o && x.maO === oChon.maO && !x.lyDo)) oChon = null
        })
    }
    function batDauCai() {
        baoLoi = ""
        may.goi("/cai", { o: oChon.o, maO: oChon.maO, ten: tk.ten, tenMay: tk.tenMay, matKhau: tk.matKhau, muiGio: tk.muiGio, xacNhan: oXoa.text.trim() },
            (d, l) => { if (d) { tk.quenMatKhau(); trang = "cai" } else baoLoi = l })
    }
    function nguon(cach) { may.goi("/nguon", { cach: cach }, (d, l) => { if (!d) baoLoi = l }) }

    onTrangChanged: {
        baoLoi = ""
        if (trang === "o") napO()
        if (trang === "xacNhan") { oXoa.text = ""; oXoa.input.forceActiveFocus() }
        if (trang === "taiKhoan") tk.vao()
    }
    Component.onCompleted: {
        // mở lại giữa lúc đang cài thì về đúng màn hình tiến độ
        may.goi("/tien-do", null, d => { if (d && d.trangThai !== "cho") { tienDo = d; trang = d.trangThai === "dang" ? "cai" : d.trangThai } })
        if (trang === "o") napO()
    }
    onClosing: e => { if (trang === "cai") e.accepted = false }          // đang chép thì không cho đóng
    Timer {
        interval: 1000; repeat: true; running: win.trang === "cai"
        onTriggered: may.goi("/tien-do", null, d => {
            if (!d) return
            win.tienDo = d
            if (d.trangThai === "xong" || d.trangThai === "loi") win.trang = d.trangThai
        })
    }

    component Chu: Text { color: "#ececec"; font.pixelSize: 15 * win.s; wrapMode: Text.WordWrap; lineHeight: 1.25 }
    component DauDe: Text { color: "#f2f2f2"; font.family: "Noto Serif"; font.pixelSize: 30 * win.s; wrapMode: Text.WordWrap }
    // Khung chung của các bước cài: tên bước, nội dung, hàng nút ở dưới
    component Buoc: ColumnLayout {
        property string ma
        property string dauDe
        property string moTa
        property int so: 0
        default property alias noiDung: than.data
        property alias cacNut: hangNut.data
        visible: win.trang === ma
        anchors.centerIn: parent
        width: Math.min(win.width - 80 * win.s, 720 * win.s)
        spacing: 0
        Chu { visible: so > 0; text: "Bước " + so + " trên 3"; color: "#9a9a9a"; font.pixelSize: 13.5 * win.s }
        DauDe { Layout.fillWidth: true; Layout.topMargin: 4 * win.s; text: dauDe }
        Chu { Layout.fillWidth: true; Layout.topMargin: 8 * win.s; text: moTa; visible: moTa !== ""; color: "#b4b4b4" }
        ColumnLayout { id: than; Layout.fillWidth: true; Layout.topMargin: 22 * win.s; spacing: 14 * win.s }
        Chu { Layout.fillWidth: true; Layout.topMargin: 14 * win.s; text: win.baoLoi; visible: text !== ""; color: "#ee8d86" }
        RowLayout { id: hangNut; Layout.fillWidth: true; Layout.topMargin: 26 * win.s; spacing: 12 * win.s }
    }

    Rectangle { anchors.fill: parent; color: win.color }

    // ---- Màn hình đầu ----
    ColumnLayout {
        visible: win.trang === "hoi"
        anchors.centerIn: parent
        width: Math.min(win.width - 80 * win.s, 1000 * win.s)
        spacing: 0
        PentaLogo { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: 58 * win.s; Layout.preferredHeight: 58 * win.s; running: false }
        DauDe { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 10 * win.s; text: "Bạn muốn dùng PentaOS thế nào?" }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 26 * win.s; spacing: 20 * win.s
            TheChon {
                id: theThu
                s: win.s; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1; focus: true
                text: "Dùng thử"; nut: "Dùng thử"; chinh: true
                tomTat: "Vào PentaOS ngay để xem và làm quen."
                dong: [["Windows và file", "Giữ nguyên, PentaOS không mở ổ của máy"], ["Mật khẩu", "Không cần"],
                       ["Khi tắt máy", "Mất hết những gì đã làm, lần sau lại như mới", true], ["Ổ PentaOS", "Phải cắm suốt lúc dùng"]]
                KeyNavigation.right: theCai; KeyNavigation.tab: theCai
                onClicked: Qt.quit()
            }
            TheChon {
                id: theCai
                s: win.s; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1
                text: "Cài lên máy này"; nut: "Cài lên máy này"
                tomTat: "PentaOS thay thế hoàn toàn hệ điều hành đang có."
                dong: [["Windows và file", "Bị xóa hết trên ổ bạn chọn", true], ["Mật khẩu", "Bạn tự đặt ngay trong lúc cài"],
                       ["Khi tắt máy", "Giữ nguyên mọi thứ"], ["Ổ PentaOS", "Cài xong thì rút ra"]]
                KeyNavigation.left: theThu
                onClicked: win.trang = "o"
            }
        }
        Nut { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 20 * win.s; s: win.s; text: "Tắt máy"; onClicked: win.nguon("poweroff") }
        Chu { Layout.alignment: Qt.AlignHCenter; text: win.baoLoi; visible: text !== "" && win.trang === "hoi"; color: "#ee8d86" }
    }

    // ---- Bước 1: chọn ổ ----
    Buoc {
        ma: "o"; so: 1; dauDe: "Cài PentaOS lên ổ nào?"
        moTa: "Mọi thứ trên ổ bạn chọn sẽ bị xóa. Chưa có gì bị xóa ở bước này."
        Repeater {
            model: win.dsO
            AbstractButton {
                id: dongO
                required property var modelData
                readonly property bool dangChon: win.oChon !== null && win.oChon.o === modelData.o
                Layout.fillWidth: true; padding: 16 * win.s; enabled: !modelData.lyDo
                onClicked: win.oChon = modelData
                background: Rectangle {
                    radius: 12 * win.s; color: dongO.dangChon ? "#2b2b2b" : dongO.hovered ? "#242424" : "#202020"
                    border.width: dongO.dangChon || dongO.visualFocus ? 2 : 1; border.color: dongO.dangChon ? "#ececec" : dongO.visualFocus ? "#9a9a9a" : "#3a3a3a"
                }
                contentItem: RowLayout {
                    spacing: 16 * win.s; opacity: dongO.enabled ? 1 : 0.5
                    Rectangle {
                        Layout.preferredWidth: 20 * win.s; Layout.preferredHeight: 20 * win.s; radius: 10 * win.s
                        color: "transparent"; border.width: 2; border.color: dongO.dangChon ? "#ececec" : "#6a6a6a"
                        Rectangle { anchors.centerIn: parent; width: 10 * win.s; height: width; radius: width / 2; color: "#ececec"; visible: dongO.dangChon }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2 * win.s
                        Chu { Layout.fillWidth: true; text: dongO.modelData.ten + " · " + may.gb(dongO.modelData.dungLuong); font.weight: Font.Medium }
                        Chu {
                            Layout.fillWidth: true; font.pixelSize: 13.5 * win.s
                            readonly property var d: dongO.modelData
                            color: d.windows && !d.lyDo ? "#f0a8a2" : "#9a9a9a"
                            text: d.lyDo || (d.ngoai ? "Ổ cắm ngoài. " : "Ổ trong máy. ")
                                + (d.windows ? "Ổ này đang có Windows" : d.soPhanVung > 0 ? "Ổ này đang có dữ liệu" : "Ổ trống")
                        }
                    }
                }
            }
        }
        Chu {
            Layout.fillWidth: true; visible: win.dsO.length === 0 && win.baoLoi === ""; color: "#b4b4b4"
            text: !win.mayNay.bietO ? "Không xác định được ổ PentaOS đang chạy nên chưa thể cài an toàn."
                : "Không thấy ổ nào trong máy. Nếu máy có ổ SSD, vào BIOS đổi chế độ ổ đĩa từ RAID (Intel RST) sang AHCI rồi thử lại."
        }
        Chu { Layout.fillWidth: true; visible: !win.mayNay.uefi; color: "#f0a8a2"; text: "Máy đang khởi động kiểu cũ (Legacy). Vào BIOS bật UEFI rồi mới cài được." }
        cacNut: [
            Nut { s: win.s; text: "Quay lại"; onClicked: win.quayLai() },
            Nut { s: win.s; text: "Tìm lại ổ"; onClicked: win.napO() },
            Item { Layout.fillWidth: true },
            Nut { s: win.s; kieu: "chinh"; text: "Tiếp tục"; enabled: win.oChon !== null && win.mayNay.uefi; onClicked: win.trang = "taiKhoan" }
        ]
    }

    // ---- Bước 2: tên và mật khẩu ----
    Buoc {
        id: tk
        property alias ten: oTen.text
        property alias tenMay: oMay.text
        property alias matKhau: oMk.text
        property string muiGio: "Asia/Ho_Chi_Minh"
        readonly property string loiTen: /^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$/.test(ten) ? "" : "Chỉ dùng chữ không dấu, số và dấu cách."
        readonly property string loiMk: matKhau.length < 8 ? "Cần ít nhất 8 ký tự." : /^[ -~]{8,128}$/.test(matKhau) ? "" : "Chỉ dùng chữ không dấu, số và ký hiệu."
        readonly property string loiMk2: oMk2.text === matKhau ? "" : "Hai lần gõ chưa giống nhau."
        readonly property string loiMay: /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(tenMay) ? "" : "Chỉ dùng chữ không dấu, số và dấu gạch nối."
        function vao() {
            oTen.input.forceActiveFocus()
            if (chonGio.count === 0) may.goi("/mui-gio", null, d => { if (d) { chonGio.model = d; chonGio.currentIndex = d.indexOf(muiGio) } })
        }
        function quenMatKhau() { oMk.text = ""; oMk2.text = "" }
        ma: "taiKhoan"; so: 2; dauDe: "Tên và mật khẩu của bạn"
        GridLayout {
            Layout.fillWidth: true; columns: 2; columnSpacing: 20 * win.s; rowSpacing: 16 * win.s; uniformCellWidths: true
            ONhap { id: oTen; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: "Tên của bạn"; ghiChu: "Gõ không dấu, ví dụ Nguyen An"; loi: text ? tk.loiTen : "" }
            ONhap { id: oMay; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: "Tên máy"; text: "PentaOS"; ghiChu: "Hiện trên mạng và Bluetooth"; loi: tk.loiMay }
            ONhap { id: oMk; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: "Mật khẩu"; echoMode: hien.checked ? TextInput.Normal : TextInput.Password; ghiChu: "Ít nhất 8 ký tự, không dấu"; loi: text ? tk.loiMk : "" }
            ONhap { id: oMk2; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: "Gõ lại mật khẩu"; echoMode: oMk.echoMode; loi: text ? tk.loiMk2 : "" }
        }
        CheckBox {
            id: hien
            text: "Hiện mật khẩu"; padding: 0; spacing: 10 * win.s
            indicator: Rectangle {
                width: 20 * win.s; height: width; radius: 5 * win.s; y: (hien.height - height) / 2
                color: hien.checked ? "#ececec" : "#262626"; border.width: hien.visualFocus ? 2 : 1; border.color: "#8a8a8a"
                Text { anchors.centerIn: parent; text: "✓"; color: "#151515"; visible: hien.checked; font.pixelSize: 14 * win.s }
            }
            contentItem: Chu { text: hien.text; leftPadding: 30 * win.s; verticalAlignment: Text.AlignVCenter }
        }
        Chu { Layout.fillWidth: true; color: "#b4b4b4"; font.pixelSize: 13.5 * win.s; text: "Mật khẩu này dùng để đăng nhập và khi máy hỏi quyền quản trị (sudo). Quên mật khẩu thì không lấy lại được." }
        RowLayout {
            spacing: 14 * win.s
            Chu { text: "Múi giờ"; lineHeight: 1; Layout.alignment: Qt.AlignVCenter }
            ComboBox {
                id: chonGio
                Layout.preferredWidth: 280 * win.s; font.pixelSize: 15 * win.s
                onActivated: tk.muiGio = currentText
                contentItem: Text { leftPadding: 12 * win.s; text: chonGio.displayText || tk.muiGio; color: "#ececec"; font: chonGio.font; verticalAlignment: Text.AlignVCenter }
                indicator: Text { x: chonGio.width - width - 12 * win.s; anchors.verticalCenter: parent.verticalCenter; text: "▾"; color: "#9a9a9a"; font.pixelSize: 14 * win.s }
                background: Rectangle { implicitHeight: 42 * win.s; radius: 8 * win.s; color: "#262626"; border.width: chonGio.visualFocus ? 2 : 1; border.color: "#4a4a4a" }
                delegate: ItemDelegate {
                    id: gio
                    required property string modelData
                    required property int index
                    width: chonGio.width; highlighted: chonGio.highlightedIndex === index
                    contentItem: Text { text: gio.modelData; color: "#ececec"; font: chonGio.font }
                    background: Rectangle { color: gio.highlighted ? "#3a3a3a" : "transparent" }
                }
                popup.background: Rectangle { color: "#262626"; border.width: 1; border.color: "#4a4a4a"; radius: 8 * win.s }
                popup.height: Math.min(300 * win.s, popup.contentItem.implicitHeight)
            }
        }
        cacNut: [
            Nut { s: win.s; text: "Quay lại"; onClicked: win.trang = "o" },
            Item { Layout.fillWidth: true },
            Nut {
                s: win.s; kieu: "chinh"; text: "Tiếp tục"; onClicked: win.trang = "xacNhan"
                enabled: tk.loiTen === "" && tk.loiMk === "" && tk.loiMk2 === "" && tk.loiMay === ""
            }
        ]
    }

    // ---- Bước 3: cảnh báo và xác nhận ----
    Buoc {
        ma: "xacNhan"; so: 3
        dauDe: win.oChon && win.oChon.windows ? "Windows trên ổ này sẽ bị xóa vĩnh viễn" : "Mọi thứ trên ổ này sẽ bị xóa vĩnh viễn"
        Rectangle {
            Layout.fillWidth: true; implicitHeight: cot.implicitHeight + 36 * win.s; radius: 12 * win.s
            color: "#2a1b1a"; border.width: 1; border.color: "#7a3a35"
            ColumnLayout {
                id: cot
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 20 * win.s }
                spacing: 10 * win.s
                Chu { Layout.fillWidth: true; font.weight: Font.Medium; font.pixelSize: 17 * win.s; text: win.oChon ? win.oChon.ten + " · " + may.gb(win.oChon.dungLuong) + (win.oChon.ngoai ? " · ổ cắm ngoài" : " · ổ trong máy") : "" }
                Chu { Layout.fillWidth: true; text: "•  Tài liệu, ảnh, ứng dụng và hệ điều hành trên ổ này mất hết, không lấy lại được." }
                Chu { Layout.fillWidth: true; text: "•  Ứng dụng Windows như Office, Photoshop không chạy sẵn trên PentaOS." }
                Chu { Layout.fillWidth: true; text: "•  Hãy chép những gì cần giữ ra ổ khác trước khi tiếp tục." }
            }
        }
        Chu { Layout.fillWidth: true; visible: !win.mayNay.coSac; color: "#f0a8a2"; text: "Hãy cắm sạc trước khi cài, rồi bấm lại nút cài." }
        ONhap { id: oXoa; s: win.s; Layout.fillWidth: false; Layout.preferredWidth: 320 * win.s; nhan: "Gõ XOA để xác nhận" }
        cacNut: [
            Nut { s: win.s; kieu: "chinh"; text: "Quay lại"; onClicked: win.trang = "taiKhoan" },
            Item { Layout.fillWidth: true },
            Nut { s: win.s; kieu: "nguyHiem"; text: "Xóa ổ này và cài PentaOS"; enabled: oXoa.text.trim() === "XOA"; onClicked: win.batDauCai() }
        ]
    }

    // ---- Đang cài ----
    Buoc {
        ma: "cai"; dauDe: "Đang cài PentaOS"; moTa: "Đừng tắt máy và đừng rút ổ PentaOS hay dây sạc."
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 10 * win.s; radius: height / 2; color: "#2b2b2b"
            Rectangle {
                height: parent.height; radius: height / 2; color: "#ececec"; width: Math.max(height, parent.width * win.tienDo.phanTram / 100)
                Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
            }
        }
        RowLayout {
            Chu { Layout.fillWidth: true; text: win.tienDo.buoc }
            Chu { text: win.tienDo.phanTram + "%" }
        }
    }

    // ---- Xong ----
    Buoc {
        ma: "xong"; dauDe: "Đã cài xong PentaOS"
        Chu { Layout.fillWidth: true; text: "1.  Bấm Tắt máy và chờ màn hình tắt hẳn.\n2.  Rút ổ PentaOS ra.\n3.  Bật máy lại, đăng nhập bằng mật khẩu bạn vừa đặt." }
        cacNut: [ Item { Layout.fillWidth: true }, Nut { s: win.s; kieu: "chinh"; text: "Tắt máy"; onClicked: win.nguon("poweroff") } ]
    }

    // ---- Lỗi ----
    Buoc {
        ma: "loi"; dauDe: "Chưa cài được"; moTa: win.tienDo.loi || ""
        Chu { Layout.fillWidth: true; color: "#b4b4b4"; text: "Ổ PentaOS đang cắm không bị ảnh hưởng, bạn có thể thử lại. Chi tiết nằm trong tệp /run/penta-bo-cai/nhat-ky.txt, tắt máy là mất." }
        cacNut: [
            Nut { s: win.s; text: win.moTuDungThu ? "Đóng" : "Về màn hình đầu"; onClicked: win.quayLai() },
            Item { Layout.fillWidth: true },
            Nut { s: win.s; kieu: "chinh"; text: "Chọn lại ổ và thử lại"; onClicked: win.trang = "o" }
        ]
    }
}
