// PentaOS: lần mở máy đầu tiên. Ngôn ngữ, rồi tên, mật khẩu, tên máy, múi giờ.
// Phần quản trị là penta-lan-dau-may. Các nút, ô nhập, logo dùng chung với bộ cài (chép từ bo-cai/ui lúc cài).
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
    readonly property real s: Math.max(0.8, Math.min(width / 1366, height / 768))
    property string trang: "ngonNgu"          // ngonNgu | taiKhoan | xong
    property string nn: "vi"
    property string baoLoi: ""
    property bool dangGui: false
    property string muiGio: "Asia/Ho_Chi_Minh"

    readonly property var chu: ({
        vi: { dau: "Tên và mật khẩu của bạn", mo: "Mật khẩu này dùng để đăng nhập và khi máy hỏi quyền quản trị (sudo). Quên mật khẩu thì không lấy lại được.",
              ten: "Tên của bạn", tenGhi: "Gõ không dấu, ví dụ Nguyen An", tenLoi: "Chỉ dùng chữ không dấu, số và dấu cách.",
              may: "Tên máy", mayGhi: "Hiện trên mạng và Bluetooth", mayLoi: "Chỉ dùng chữ không dấu, số và dấu gạch nối.",
              mk: "Mật khẩu", mkGhi: "Ít nhất 8 ký tự, không dấu", mkNgan: "Cần ít nhất 8 ký tự.", mkLoi: "Chỉ dùng chữ không dấu, số và ký hiệu.",
              mk2: "Gõ lại mật khẩu", mk2Loi: "Hai lần gõ chưa giống nhau.", hien: "Hiện mật khẩu", gio: "Múi giờ",
              lui: "Quay lại", tiep: "Bắt đầu dùng PentaOS", cho: "Đang thiết lập...", xong: "Xong rồi", xongMo: "Màn hình đăng nhập sẽ hiện ra. Đăng nhập bằng mật khẩu bạn vừa đặt." },
        en: { dau: "Your name and password", mo: "You will use this password to sign in and whenever the system asks for administrator rights (sudo). It cannot be recovered if you forget it.",
              ten: "Your name", tenGhi: "Letters without accents, for example Nguyen An", tenLoi: "Use only unaccented letters, numbers and spaces.",
              may: "Computer name", mayGhi: "Shown on the network and Bluetooth", mayLoi: "Use only letters, numbers and hyphens.",
              mk: "Password", mkGhi: "At least 8 characters", mkNgan: "Use at least 8 characters.", mkLoi: "Use only unaccented letters, numbers and symbols.",
              mk2: "Repeat password", mk2Loi: "The passwords do not match.", hien: "Show password", gio: "Time zone",
              lui: "Back", tiep: "Start using PentaOS", cho: "Setting up...", xong: "All set", xongMo: "The sign-in screen will appear. Sign in with the password you just created." }
    })
    readonly property var c: chu[nn]

    May { id: may }
    function chonNgonNgu(m) { nn = m; trang = "taiKhoan"; oTen.input.forceActiveFocus() }
    function gui() {
        baoLoi = ""; dangGui = true
        may.goi("/xong", { ngonNgu: nn, ten: oTen.text, tenMay: oMay.text, matKhau: oMk.text, muiGio: muiGio }, (d, l) => {
            dangGui = false
            if (d) { oMk.text = ""; oMk2.text = ""; trang = "xong" } else baoLoi = l
        })
    }
    Component.onCompleted: napGio.start()
    Timer {      // phần quản trị có thể sẵn sàng chậm hơn giao diện; gọi được lần đầu cũng là báo "giao diện đã hiện"
        id: napGio; interval: 700; repeat: true; triggeredOnStart: true
        onTriggered: may.goi("/mui-gio", null, d => { if (d) { napGio.stop(); chonGio.model = d; chonGio.currentIndex = d.indexOf(win.muiGio) } })
    }
    onClosing: e => e.accepted = false

    component Chu: Text { color: "#ececec"; font.pixelSize: 15 * win.s; wrapMode: Text.WordWrap; lineHeight: 1.25 }
    component DauDe: Text { color: "#f2f2f2"; font.family: "Noto Serif"; font.pixelSize: 30 * win.s; wrapMode: Text.WordWrap }

    Rectangle { anchors.fill: parent; color: win.color }

    // ---- 1. Ngôn ngữ ----
    ColumnLayout {
        visible: win.trang === "ngonNgu"
        anchors.centerIn: parent
        width: Math.min(win.width - 80 * win.s, 560 * win.s); spacing: 0
        PentaLogo { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: 72 * win.s; Layout.preferredHeight: 72 * win.s; running: false }
        DauDe { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 14 * win.s; text: "Chào mừng đến với PentaOS" }
        Chu { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 4 * win.s; color: "#9a9a9a"; text: "Chọn ngôn ngữ  ·  Choose your language" }
        Repeater {
            model: [["vi", "Tiếng Việt"], ["en", "English"]]
            AbstractButton {
                id: dongNn
                required property var modelData
                required property int index
                Layout.fillWidth: true; Layout.topMargin: (index === 0 ? 28 : 12) * win.s; padding: 20 * win.s; focus: index === 0
                Accessible.name: modelData[1]
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                onClicked: win.chonNgonNgu(modelData[0])
                background: Rectangle {
                    radius: 14 * win.s; color: dongNn.hovered || dongNn.visualFocus ? "#262626" : "#202020"
                    border.width: dongNn.visualFocus ? 2 : 1; border.color: dongNn.hovered || dongNn.visualFocus ? "#8a8a8a" : "#3a3a3a"
                }
                contentItem: RowLayout {
                    Chu { Layout.fillWidth: true; text: dongNn.modelData[1]; font.pixelSize: 18 * win.s }
                    Chu { text: "›"; color: "#9a9a9a"; font.pixelSize: 22 * win.s }
                }
            }
        }
    }

    // ---- 2. Tên và mật khẩu ----
    ColumnLayout {
        id: tk
        readonly property string loiTen: /^[A-Za-z0-9][A-Za-z0-9 ._-]{0,39}$/.test(oTen.text) ? "" : win.c.tenLoi
        readonly property string loiMay: /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(oMay.text) ? "" : win.c.mayLoi
        readonly property string loiMk: oMk.text.length < 8 ? win.c.mkNgan : /^[ -~]{8,128}$/.test(oMk.text) ? "" : win.c.mkLoi
        readonly property string loiMk2: oMk2.text === oMk.text ? "" : win.c.mk2Loi
        readonly property bool duoc: loiTen === "" && loiMay === "" && loiMk === "" && loiMk2 === "" && !win.dangGui
        visible: win.trang === "taiKhoan"
        anchors.centerIn: parent
        width: Math.min(win.width - 80 * win.s, 720 * win.s); spacing: 0
        DauDe { Layout.fillWidth: true; text: win.c.dau }
        GridLayout {
            Layout.fillWidth: true; Layout.topMargin: 22 * win.s; columns: 2; columnSpacing: 20 * win.s; rowSpacing: 16 * win.s; uniformCellWidths: true
            ONhap { id: oTen; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: win.c.ten; ghiChu: win.c.tenGhi; loi: text ? tk.loiTen : "" }
            ONhap { id: oMay; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: win.c.may; text: "PentaOS"; ghiChu: win.c.mayGhi; loi: tk.loiMay }
            ONhap { id: oMk; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: win.c.mk; echoMode: hien.checked ? TextInput.Normal : TextInput.Password; ghiChu: win.c.mkGhi; loi: text ? tk.loiMk : "" }
            ONhap { id: oMk2; s: win.s; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; nhan: win.c.mk2; echoMode: oMk.echoMode; loi: text ? tk.loiMk2 : ""; input.onAccepted: if (tk.duoc) win.gui() }
        }
        CheckBox {
            id: hien
            Layout.topMargin: 14 * win.s; text: win.c.hien; padding: 0
            indicator: Rectangle {
                width: 20 * win.s; height: width; radius: 5 * win.s; y: (hien.height - height) / 2
                color: hien.checked ? "#ececec" : "#262626"; border.width: hien.visualFocus ? 2 : 1; border.color: "#8a8a8a"
                Text { anchors.centerIn: parent; text: "✓"; color: "#151515"; visible: hien.checked; font.pixelSize: 14 * win.s }
            }
            contentItem: Chu { text: hien.text; leftPadding: 30 * win.s; verticalAlignment: Text.AlignVCenter }
        }
        Chu { Layout.fillWidth: true; Layout.topMargin: 14 * win.s; color: "#b4b4b4"; font.pixelSize: 13.5 * win.s; text: win.c.mo }
        RowLayout {
            Layout.topMargin: 14 * win.s; spacing: 14 * win.s
            Chu { text: win.c.gio; lineHeight: 1; Layout.alignment: Qt.AlignVCenter }
            ComboBox {
                id: chonGio
                Layout.preferredWidth: 280 * win.s; font.pixelSize: 15 * win.s
                onActivated: win.muiGio = currentText
                contentItem: Text { leftPadding: 12 * win.s; text: chonGio.displayText || win.muiGio; color: "#ececec"; font: chonGio.font; verticalAlignment: Text.AlignVCenter }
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
        Chu { Layout.fillWidth: true; Layout.topMargin: 14 * win.s; text: win.baoLoi; visible: text !== ""; color: "#ee8d86" }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 26 * win.s
            Nut { s: win.s; text: win.c.lui; enabled: !win.dangGui; onClicked: win.trang = "ngonNgu" }
            Item { Layout.fillWidth: true }
            Nut { s: win.s; kieu: "chinh"; text: win.dangGui ? win.c.cho : win.c.tiep; enabled: tk.duoc; onClicked: win.gui() }
        }
    }

    // ---- 3. Xong ----
    ColumnLayout {
        visible: win.trang === "xong"
        anchors.centerIn: parent; spacing: 10 * win.s
        PentaLogo { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: 72 * win.s; Layout.preferredHeight: 72 * win.s; running: false }
        DauDe { Layout.alignment: Qt.AlignHCenter; text: win.c.xong }
        Chu { Layout.alignment: Qt.AlignHCenter; color: "#b4b4b4"; text: win.c.xongMo }
    }
}
