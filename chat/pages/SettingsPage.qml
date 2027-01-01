// Cài đặt (mở từ ô hồ sơ). Người dùng phổ thông chỉ cần bấm theo bước:
// Cài đặt → Đăng nhập → Dùng trợ lý này. Thêm CLI bằng lệnh nằm trong "Nâng cao".
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../Db.js" as Db
import "../Api.js" as Api

Item {
    id: page
    property string msg: ""
    property string pending: ""          // id nguồn đang cài/đăng nhập -> tự làm mới trạng thái
    property bool advanced: false
    property string tab: "general"
    // Personal: lời dặn + hồ sơ người dùng (cầu nối /personal)
    property var personal: null
    property bool pLoading: false
    property bool pDirty: false
    function personalGet(fill) {
        Api.get("/personal", function (st, d) {
            page.personal = st === 200 ? d : null
            if (d && (fill || !page.pDirty)) {
                page.pLoading = true
                sysArea.text = d.system; profArea.text = d.profile; autoLearn.checked = d.auto
                page.pLoading = false; page.pDirty = false
            }
        })
    }
    function personalPost(body) {
        Api.post("/personal", body, function (st) {
            if (st === 200) { page.pDirty = false; page.personalGet(true) }
        })
    }
    Timer { interval: 3000; repeat: true; running: page.visible && page.tab === "personal"; onTriggered: page.personalGet(false) }
    // Mở từ ngoài (Penta Store, pentaai-toggle settings/accounts): nhảy tới tab được yêu cầu
    function takeTab() {
        if (!win.settingsTab) return
        page.tab = win.settingsTab; win.settingsTab = ""
        if (page.tab === "accounts") page.accountsGet()
        if (page.tab === "personal") page.personalGet(true)
        if (page.tab === "network") page.tsGet()
    }
    Connections { target: win; function onSettingsTabChanged() { page.takeTab() } }
    // Tab Tài khoản: Git, GitHub, Hugging Face (Penta Store sẽ dùng)
    property var acct: null
    property string acctMsg: ""
    function accountsGet() { Api.get("/accounts", function (st, d) { page.acct = st === 200 ? d : page.acct }) }
    function acctRun(id) {
        page.acctMsg = "Đã mở cửa sổ Terminal, anh làm theo hướng dẫn trong đó. Xong quay lại đây, trạng thái tự cập nhật."
        Api.post("/accounts/run", { id: id }, function (st) { })
    }
    Timer { interval: 4000; repeat: true; running: page.visible && page.tab === "accounts"; onTriggered: page.accountsGet() }
    // Tab Kết nối: Tailscale (điện thoại <-> máy tính ở mọi mạng)
    property var ts: null
    property string tsMsg: ""
    property bool tsBusy: false
    function tsGet() { Api.get("/tailscale", function (st, d) { if (st === 200) page.ts = d }) }
    function tsRun(action) {
        page.tsBusy = true
        page.tsMsg = action === "up" ? "Đang bật…" : action === "down" ? "Đang tắt…" : ""
        Api.post("/tailscale/run", { action: action }, function (st, d) {
            page.tsBusy = false
            if (d && d.terminal) page.tsMsg = "Đã mở cửa sổ Terminal, anh làm theo hướng dẫn trong đó. Xong quay lại đây, trạng thái tự cập nhật."
            else if (d && d.ok === false) page.tsMsg = "Không được: " + (d.error || "lỗi lạ")
            else page.tsMsg = ""
            page.tsGet()
        })
    }
    function ago(iso) {
        const t = Date.parse(iso || "")
        if (!t || new Date(t).getFullYear() < 2000) return ""
        const m = Math.floor((Date.now() - t) / 60000)
        if (m < 60) return m + " phút trước"
        if (m < 1440) return Math.floor(m / 60) + " giờ trước"
        return Math.floor(m / 1440) + " ngày trước"
    }
    function osName(os) {
        return ({ android: "Android", iOS: "iPhone", windows: "Windows", macOS: "Mac", linux: "Linux" })[os] || os
    }
    TextEdit { id: clip; visible: false }
    function copy(t) { clip.text = t; clip.selectAll(); clip.copy(); page.tsMsg = "Đã chép " + t }
    Timer { interval: 4000; repeat: true; running: page.visible && page.tab === "network"; onTriggered: page.tsGet() }
    readonly property var builtins: win.providers.filter(p => p.builtin)
    readonly property var customs: win.providers.filter(p => !p.builtin)
    readonly property var clis: page.customs.filter(p => p.kind !== "api")
    readonly property var apis: page.customs.filter(p => p.kind === "api")

    // Logo theo trợ lý / nhà cung cấp (logos/*.svg); không có thì hiện chữ cái đầu.
    function iconFor(p) {
        if (!p) return ""
        const id = p.id || "", b = (p.base || "").toLowerCase()
        if (id === "pentakuru") return "pentakuru"
        if (id === "claude" || p.kind === "claude") return "claude"
        if (id === "agy" || b.indexOf("generativelanguage") >= 0 || b.indexOf("gemini") >= 0) return "googlegemini"
        const map = [["anthropic.com", "anthropic"], ["openai.com", "openai"], ["openrouter", "openrouter"],
                     ["11434", "ollama"], ["ollama", "ollama"], ["mistral", "mistralai"], ["x.ai", "x"], ["deepseek", "deepseek"]]
        for (const m of map) if (b.indexOf(m[0]) >= 0) return m[1]
        return ""
    }
    function plain(p) { return { id: p.id, name: p.name, kind: p.kind, cmd: p.cmd, login: p.login, base: p.base, models: p.models || [] } }
    function saveCustoms(list) {
        Api.post("/providers", { providers: list }, function (st) {
            page.msg = st === 200 ? "Đã lưu" : "Lưu không được (cầu nối chưa chạy?)"
            win.refreshProviders()
        })
    }
    function run(what, p) {       // what: "install" | "login"
        Api.post("/" + what, { id: p.id }, function (st) {
            if (st !== 200) { page.msg = "Không mở được cửa sổ " + (what === "install" ? "cài đặt" : "đăng nhập"); return }
            page.pending = p.id
            page.msg = (what === "install" ? "Đang cài " : "Đang mở đăng nhập ") + p.name
                       + " trong cửa sổ Konsole. Làm theo hướng dẫn ở đó, xong quay lại đây."
        })
    }
    function use(id, model) { if (store.provider !== id) store.effort = ""; store.provider = id; store.model = model || ""; page.msg = "" }

    // Kết nối điện thoại: hỏi pentaphone-link (chỉ nghe được từ chính máy này với header X-PentaOS).
    property var link: null
    property string fwMsg: ""
    function linkGet() {
        const x = new XMLHttpRequest()
        x.onreadystatechange = function () {
            if (x.readyState !== XMLHttpRequest.DONE) return
            try { page.link = x.status === 200 ? JSON.parse(x.responseText) : null } catch (e) { page.link = null }
        }
        x.open("GET", "http://127.0.0.1:3911/api/connect")
        x.setRequestHeader("X-PentaOS", "1")
        x.send()
    }
    function linkPost(path, body) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = function () { if (x.readyState === XMLHttpRequest.DONE) page.linkGet() }
        x.open("POST", "http://127.0.0.1:3911" + path)
        x.setRequestHeader("X-PentaOS", "1")
        x.setRequestHeader("Content-Type", "application/json")
        x.send(JSON.stringify(body))
    }
    Timer { interval: 2000; repeat: true; running: page.visible; triggeredOnStart: true; onTriggered: page.linkGet() }

    Component.onCompleted: { win.refreshProviders(); page.personalGet(true); page.takeTab() }
    // Đang cài / đăng nhập: cứ 3 giây kiểm tra lại trạng thái
    Timer { interval: 3000; repeat: true; running: page.pending !== "" && page.visible; onTriggered: win.refreshProviders() }

    ScrollView {
        anchors.fill: parent
        anchors.margins: 40
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: Math.min(parent.width, 820)
            spacing: 14

            Label { text: "Cài đặt"; color: win.cText; font.pixelSize: 30; font.family: win.serif }
            Row {
                spacing: 8
                Repeater {
                    model: [["general", "Chung"], ["personal", "Personal"], ["accounts", "Tài khoản"], ["network", "Kết nối"]]
                    Rectangle {
                        required property var modelData
                        readonly property bool on: page.tab === modelData[0]
                        width: tabLabel.implicitWidth + 32; height: 34; radius: 17
                        color: on ? win.cText : (tabArea.containsMouse ? "#2a2e33" : win.cField)
                        border.color: on ? win.cText : win.cBorder
                        Label { id: tabLabel; anchors.centerIn: parent; text: modelData[1]; font.pixelSize: 14; color: parent.on ? win.cBg : win.cText }
                        MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { page.tab = modelData[0]; if (page.tab === "personal") page.personalGet(true)
                                                 if (page.tab === "accounts") page.accountsGet()
                                                 if (page.tab === "network") page.tsGet() } }
                    }
                }
            }

            // ===================== Tab Kết nối (Tailscale) =====================
            ColumnLayout {
                id: netTab
                visible: page.tab === "network"
                Layout.fillWidth: true
                spacing: 12
                readonly property var t: page.ts
                readonly property bool running: !!(t && t.state === "Running")
                readonly property int onlineCount: t ? t.devices.filter(d => d.online).length : 0

                Label {
                    text: "Tailscale nối điện thoại PentaOS với máy tính ở mọi nơi (4G, Wi-Fi quán cà phê…) như đang ở chung mạng nhà. Đăng nhập cùng một tài khoản trên cả hai máy."
                    color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Label { visible: !netTab.t; text: "Đang kiểm tra…"; color: win.cMuted; font.pixelSize: 13 }

                // Thẻ trạng thái
                Rectangle {
                    visible: !!netTab.t
                    Layout.fillWidth: true
                    implicitHeight: tsRow.implicitHeight + 28
                    radius: 12
                    color: win.cField
                    border.color: netTab.running ? win.cText : win.cBorder
                    RowLayout {
                        id: tsRow
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 14
                        spacing: 14
                        Image { source: "../logos/tailscale.svg"; sourceSize: Qt.size(34, 34)
                                Layout.preferredWidth: 34; Layout.preferredHeight: 34; opacity: netTab.running ? 1 : 0.45 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Label { text: "Tailscale"; color: win.cText; font.pixelSize: 15; font.bold: true }
                            Label {
                                readonly property var t: netTab.t
                                text: !t ? "" : !t.installed ? "Chưa cài trên máy này"
                                      : !t.service ? "Đã cài nhưng dịch vụ chưa chạy"
                                      : t.state === "Running" ? "● Đang bật · " + (t.self ? t.self.name + " · " + t.self.ip : "")
                                      : t.state === "NeedsLogin" ? "○ Chưa đăng nhập"
                                      : t.state === "Stopped" ? "○ Đang tắt" : "○ " + t.state
                                color: netTab.running ? win.cText : win.cMuted; font.pixelSize: 13
                            }
                            Label {
                                visible: netTab.running && !!netTab.t.account
                                text: "Tài khoản: " + (netTab.t ? netTab.t.account : "") + " · " + netTab.onlineCount + " thiết bị đang trực tuyến"
                                color: win.cMuted; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true
                            }
                        }
                        PButton {
                            readonly property var t: netTab.t
                            visible: !!t && (!t.installed || !t.service || t.state === "NeedsLogin" || t.state === "NoState")
                            text: t && t.installed && t.service ? "Đăng nhập" : "Cài đặt"; primary: true
                            onClicked: page.tsRun(t.installed && t.service ? "login" : "install")
                        }
                        Switch {
                            visible: !!netTab.t && netTab.t.installed && netTab.t.service
                                     && (netTab.t.state === "Running" || netTab.t.state === "Stopped")
                            enabled: !page.tsBusy
                            checked: netTab.running
                            onToggled: page.tsRun(checked ? "up" : "down")
                        }
                    }
                }
                Label {
                    visible: page.tsMsg.length > 0
                    text: page.tsMsg; color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                }

                // Thiết bị trong mạng
                RowLayout {
                    visible: netTab.running
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    Label { text: "Thiết bị trong mạng"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
                    PButton { text: "Quản lý trên web ›"; onClicked: page.tsRun("admin") }
                }
                Repeater {
                    model: netTab.running ? netTab.t.devices : []
                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 56
                        radius: 10
                        color: devArea.containsMouse ? win.cHover : "transparent"
                        border.color: win.cBorder
                        MouseArea { id: devArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: page.copy(modelData.ip) }
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                            spacing: 12
                            Rectangle {
                                Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                                color: "transparent"; border.color: modelData.online ? win.cText : win.cBorder
                                readonly property bool phone: modelData.os === "android" || modelData.os === "iOS"
                                Rectangle {     // viền điện thoại (đứng) hoặc màn hình máy tính (ngang)
                                    anchors.centerIn: parent
                                    width: parent.phone ? 10 : 16; height: parent.phone ? 16 : 11; radius: 2
                                    color: "transparent"; border.width: 1.4
                                    border.color: modelData.online ? win.cText : win.cMuted
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label { text: modelData.name; color: modelData.online ? win.cText : win.cMuted; font.pixelSize: 14
                                        elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: page.osName(modelData.os) + " · " + modelData.ip; color: win.cMuted; font.pixelSize: 12 }
                            }
                            Label {
                                text: modelData.online ? "● Trực tuyến" : "○ " + (page.ago(modelData.seen) || "Ngoại tuyến")
                                color: modelData.online ? win.cText : win.cMuted; font.pixelSize: 12
                            }
                        }
                    }
                }
                Label {
                    visible: netTab.running
                    text: "Bấm vào một thiết bị để chép địa chỉ. Điện thoại PentaOS dùng địa chỉ " + (netTab.t && netTab.t.self ? netTab.t.self.ip : "") + " của máy này khi ở ngoài nhà."
                    color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
            }

            // ===================== Tab Tài khoản =====================
            ColumnLayout {
                visible: page.tab === "accounts"
                Layout.fillWidth: true
                spacing: 12
                readonly property var a: page.acct
                readonly property bool tools: a && a.github.installed && a.hf.installed
                readonly property int doneCount: !a ? 0 : (tools && a.git.lfs ? 1 : 0) + (a.git.name && a.git.email ? 1 : 0)
                                                     + (a.github.user ? 1 : 0) + (a.hf.user ? 1 : 0)

                Label {
                    text: "Đăng nhập một lần để PentaOS tải app, mã nguồn và mô hình AI (Penta Store sau này dùng các tài khoản này). Làm lần lượt 4 bước."
                    color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                Rectangle {
                    visible: page.acctMsg.length > 0
                    Layout.fillWidth: true
                    implicitHeight: acctMsgText.implicitHeight + 20
                    radius: 10; color: "#20262e"; border.color: "#33404e"
                    Label { id: acctMsgText; anchors.fill: parent; anchors.margins: 10; text: page.acctMsg; color: "#cfe0f0"; font.pixelSize: 13; wrapMode: Text.Wrap }
                }
                Label { visible: !parent.a; text: "Đang kiểm tra…"; color: win.cMuted; font.pixelSize: 13 }
                // Tiến độ: 4 vạch, xong bước nào sáng vạch đó
                RowLayout {
                    id: acctProgress
                    visible: !!parent.a
                    readonly property int doneCount: parent.doneCount
                    Layout.fillWidth: true
                    Layout.maximumWidth: 860
                    spacing: 6
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            Layout.fillWidth: true; height: 6; radius: 3
                            color: index < acctProgress.doneCount ? "#a855f7" : win.cBorder
                        }
                    }
                    Label {
                        text: acctProgress.doneCount === 4 ? "Đã xong 4/4 ✓" : "Đã xong " + acctProgress.doneCount + "/4"
                        color: acctProgress.doneCount === 4 ? "#c4a6f5" : win.cMuted; font.pixelSize: 12
                        Layout.leftMargin: 6
                    }
                }

                StepCard {
                    visible: !!parent.a
                    n: 1; icon: "tools"; title: "Cài công cụ"
                    desc: "Git, Git LFS (tệp lớn), GitHub CLI và Hugging Face CLI."
                    done: parent.tools && parent.a.git.lfs
                    doneText: "Đã cài đủ"
                    btnText: "Cài đặt"
                    onAct: page.acctRun("install")
                }
                StepCard {
                    id: gitStep
                    visible: !!parent.a
                    n: 2; icon: "git"; title: "Tên và email cho Git"
                    desc: "Ghi vào mỗi lần lưu mã (commit). Nên dùng email của tài khoản GitHub."
                    done: !!(parent.a && parent.a.git.name && parent.a.git.email)
                    doneText: parent.a ? parent.a.git.name + " · " + parent.a.git.email : ""
                    btnText: done ? "Sửa" : ""
                    onAct: { gitName.text = parent.a.git.name; gitEmail.text = parent.a.git.email; gitStep.editing = true }
                    property bool editing: false
                    showExtra: !done || editing
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PField { id: gitName; placeholderText: "Họ tên"; Layout.fillWidth: true }
                        PField { id: gitEmail; placeholderText: "email@vidu.com"; Layout.fillWidth: true }
                        PButton {
                            text: "Lưu"; primary: true
                            enabled: gitName.text.trim().length > 0 && /.+@.+\..+/.test(gitEmail.text.trim())
                            onClicked: Api.post("/accounts/git", { name: gitName.text.trim(), email: gitEmail.text.trim() },
                                                function (st, d) { if (st === 200) { page.acct = d; gitStep.editing = false } })
                        }
                    }
                }
                StepCard {
                    visible: !!parent.a
                    n: 3; icon: "github"; title: "GitHub"
                    desc: "Tải và đăng mã nguồn, app của Penta Store. Đăng nhập bằng trình duyệt, không cần gõ mật khẩu vào máy."
                    locked: !(parent.a && parent.a.github.installed)
                    done: !!(parent.a && parent.a.github.user)
                    doneText: parent.a ? "Đã đăng nhập: " + parent.a.github.user : ""
                    btnText: done ? "Đăng xuất" : "Đăng nhập"
                    onAct: page.acctRun(done ? "github-logout" : "github")
                }
                StepCard {
                    visible: !!parent.a
                    n: 4; icon: "huggingface"; title: "Hugging Face"
                    desc: "Tải mô hình AI chạy trên máy. Cần một Access Token (loại Read), trang tạo token sẽ tự mở."
                    locked: !(parent.a && parent.a.hf.installed)
                    done: !!(parent.a && parent.a.hf.user)
                    doneText: parent.a ? "Đã đăng nhập: " + parent.a.hf.user : ""
                    btnText: done ? "Đăng xuất" : "Đăng nhập"
                    onAct: page.acctRun(done ? "hf-logout" : "hf")
                }
                Rectangle {
                    visible: !!parent.a
                    readonly property bool ready: parent.doneCount === 4
                    Layout.fillWidth: true
                    Layout.maximumWidth: 860
                    Layout.topMargin: 6
                    implicitHeight: psRow.implicitHeight + 28
                    radius: 14
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#241a30" }
                        GradientStop { position: 1; color: "#1a1a20" }
                    }
                    border.color: ready ? "#7c4f9a" : "#3a3046"
                    RowLayout {
                        id: psRow
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 14
                        spacing: 12
                        Image { source: "../logos/pentastore.svg"; sourceSize: Qt.size(40, 40); Layout.preferredWidth: 40; Layout.preferredHeight: 40 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label { text: "Penta Store"; color: win.cText; font.pixelSize: 15; font.bold: true }
                            Label {
                                text: parent.parent.parent.ready
                                      ? "Đủ tài khoản: cài được cả app riêng của công ty và mô hình AI cần xin quyền."
                                      : "Kho app, agent và mô hình AI của PentaOS. App miễn phí cài được ngay, không cần đăng nhập."
                                color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                        PButton {
                            text: "Mở Penta Store"
                            primary: true
                            onClicked: Api.post("/launch", { id: "penta-store" }, function (st) { })
                        }
                    }
                }
            }

            // ===================== Tab Personal =====================
            ColumnLayout {
                visible: page.tab === "personal"
                Layout.fillWidth: true
                spacing: 12

                Label {
                    text: "Phần riêng của anh: lời dặn cho AI và những gì AI hiểu về anh. Dùng chung cho Claude Code, AGY và AI dùng API key, cả khi chat từ điện thoại."
                    color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                }

                Label { text: "Lời dặn cho AI (system prompt)"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 8 }
                Label {
                    text: "AI luôn làm theo lời dặn này ở mọi cuộc trò chuyện."
                    color: win.cMuted; font.pixelSize: 12
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 150
                    radius: 12; color: win.cField; border.color: sysArea.activeFocus ? "#5a5a5a" : win.cBorder
                    ScrollView {
                        anchors.fill: parent; anchors.margins: 4
                        TextArea {
                            id: sysArea
                            wrapMode: TextEdit.Wrap
                            color: win.cText; font.pixelSize: 14
                            placeholderText: "Ví dụ: Trả lời ngắn gọn bằng tiếng Việt, xưng em gọi anh. Ưu tiên cách làm trên Linux/KDE. Khi làm việc lớn thì làm từng bước nhỏ."
                            placeholderTextColor: "#6a6a6a"
                            background: null
                            onTextChanged: if (!page.pLoading) page.pDirty = true
                        }
                    }
                }
                Label { text: sysArea.length + " / 4000 ký tự"; color: sysArea.length > 4000 ? "#e08080" : win.cMuted; font.pixelSize: 12; Layout.alignment: Qt.AlignRight }

                Label { text: "AI hiểu về anh"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 8 }
                Label {
                    text: "Bản tóm tắt AI tự viết lại sau mỗi " + (page.personal ? page.personal.every : 4)
                          + " lượt trò chuyện, nên càng dùng càng hiểu anh. Luôn được rút gọn dưới giới hạn để không phình bộ nhớ. Không ghi mật khẩu, key hay thông tin nhạy cảm. Anh sửa hoặc xóa lúc nào cũng được."
                    color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                RowLayout {
                    spacing: 10
                    CheckBox {
                        id: autoLearn
                        text: "Tự học từ các cuộc trò chuyện"
                        palette.windowText: win.cText
                        onToggled: page.personalPost({ auto: checked })
                    }
                    Item { Layout.fillWidth: true }
                    Label { text: "Giới hạn"; color: win.cMuted; font.pixelSize: 12 }
                    Repeater {
                        model: [600, 1200, 2000, 3000]
                        Rectangle {
                            required property int modelData
                            readonly property bool on: page.personal && page.personal.limit === modelData
                            width: limLabel.implicitWidth + 18; height: 26; radius: 13
                            color: on ? "#2c3a2c" : win.cField; border.color: on ? "#4a7a4a" : win.cBorder
                            Label { id: limLabel; anchors.centerIn: parent; text: modelData; font.pixelSize: 12; color: win.cText }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: page.personalPost({ limit: modelData, profile: profArea.text }) }
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 220
                    radius: 12; color: win.cField; border.color: profArea.activeFocus ? "#5a5a5a" : win.cBorder
                    ScrollView {
                        anchors.fill: parent; anchors.margins: 4
                        TextArea {
                            id: profArea
                            wrapMode: TextEdit.Wrap
                            color: win.cText; font.pixelSize: 14
                            placeholderText: "Chưa có gì. Trò chuyện vài lượt, AI sẽ tự ghi những điều nên nhớ về anh vào đây."
                            placeholderTextColor: "#6a6a6a"
                            background: null
                            onTextChanged: if (!page.pLoading) page.pDirty = true
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: !page.personal ? "Cầu nối PentaAI chưa chạy"
                              : page.personal.learning ? "Đang học từ các cuộc trò chuyện gần đây…"
                              : page.personal.error ? "✗ " + page.personal.error
                              : (page.personal.updated ? "Cập nhật lần cuối " + new Date(page.personal.updated * 1000).toLocaleString(Qt.locale("vi_VN"), "HH:mm dd/MM/yyyy") : "Chưa học lần nào")
                                + " · đang chờ " + page.personal.pending + "/" + page.personal.every + " lượt"
                        color: page.personal && page.personal.error ? "#e08080" : win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap
                    }
                    Label {
                        text: profArea.length + " / " + (page.personal ? page.personal.limit : 1200) + " ký tự"
                        color: page.personal && profArea.length > page.personal.limit ? "#e08080" : win.cMuted; font.pixelSize: 12
                    }
                }
                RowLayout {
                    spacing: 8
                    PButton {
                        text: page.pDirty ? "Lưu thay đổi" : "Đã lưu"; primary: page.pDirty
                        onClicked: page.personalPost({ system: sysArea.text, profile: profArea.text })
                    }
                    PButton {
                        text: "Học ngay"
                        onClicked: Api.post("/personal/learn", { provider: store.provider }, function () { page.personalGet(false) })
                    }
                    PButton {
                        property bool armed: false
                        text: armed ? "Bấm lần nữa để xóa" : "Xóa hồ sơ"; danger: true
                        onClicked: {
                            if (!armed) { armed = true; return }
                            armed = false
                            Api.post("/personal/clear", {}, function () { page.personalGet(true) })
                        }
                    }
                }
            }

            // ===================== Tab Chung =====================
            ColumnLayout {
                visible: page.tab === "general"
                Layout.fillWidth: true
                spacing: 14

            // ===== Trợ lý AI =====
            Label { text: "Trợ lý AI"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 6 }
            Label {
                text: "Chọn trợ lý để PentaAI trả lời. Chỉ cần bấm nút theo thứ tự: Cài đặt → Đăng nhập → Dùng. Có API key riêng thì thêm ở thẻ Custom bên dưới."
                color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
            }
            Rectangle {
                visible: page.msg.length > 0
                Layout.fillWidth: true
                implicitHeight: msgText.implicitHeight + 20
                radius: 10; color: "#20262e"; border.color: "#33404e"
                Label { id: msgText; anchors.fill: parent; anchors.margins: 10; text: page.msg; color: "#cfe0f0"; font.pixelSize: 13; wrapMode: Text.Wrap }
            }

            // Chế độ mặc định của chat (phím Windows): chỉ chat · an toàn · toàn quyền — đổi riêng từng chat ở nút dưới ô nhập
            Rectangle {
                id: modeCard
                readonly property string cur: page.personal && page.personal.mode ? page.personal.mode : "full"
                Layout.fillWidth: true
                implicitHeight: modeCol.implicitHeight + 24
                radius: 12
                color: "#1b1f24"; border.color: "#2c333c"
                ColumnLayout {
                    id: modeCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 12
                    spacing: 8
                    Label { text: "Chế độ mặc định khi chat (phím Windows)"; color: win.cText; font.pixelSize: 14; font.bold: true }
                    Label { text: "Áp dụng cho chat mới với Claude Code. Đổi riêng từng chat bằng nút chế độ dưới ô nhập. Agent vẫn theo quyền riêng của từng agent."
                            color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [["chat", "Chỉ chat", "Không công cụ · tiết kiệm token nhất"],
                                    ["safe", "An toàn", "Đọc, tìm, mở app, đổi hình nền"],
                                    ["full", "Toàn quyền", "Sửa tệp, chạy lệnh không hỏi lại"]]
                            Rectangle {
                                required property var modelData
                                readonly property bool on: modeCard.cur === modelData[0]
                                Layout.fillWidth: true
                                implicitHeight: mc.implicitHeight + 18
                                radius: 10
                                color: on ? "#2a2f36" : mcm.containsMouse ? win.cHover : "transparent"
                                border.color: on ? "#5a6470" : "#2c333c"
                                ColumnLayout {
                                    id: mc
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    anchors.margins: 10
                                    spacing: 2
                                    Label { text: modelData[1]; color: win.cText; font.pixelSize: 13; font.bold: true }
                                    Label { text: modelData[2]; color: win.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                }
                                MouseArea {
                                    id: mcm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const m = modelData[0]
                                        Api.post("/personal", { mode: m }, function (st) { page.personalGet(false); win.loadDefaultMode() })
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // PentaKuru: luôn có sẵn
            AssistantCard {
                letter: "P"
                icon: "pentakuru"
                title: "PentaKuru"
                desc: "Trợ lý lõi của PentaOS. Khi chưa có API key, PentaKuru tự dùng trợ lý đã đăng nhập ở dưới."
                installed: true; loggedIn: true
                active: store.provider === "pentakuru"
                onUseClicked: page.use("pentakuru", "")
            }
            Repeater {
                model: page.builtins
                AssistantCard {
                    required property var modelData
                    letter: modelData.name.charAt(0)
                    icon: page.iconFor(modelData)
                    title: modelData.name
                    desc: modelData.desc || ""
                    installed: modelData.installed
                    loggedIn: modelData.loggedIn
                    hint: modelData.login_hint || ""
                    provider: modelData
                    active: store.provider === modelData.id
                    onInstallClicked: page.run("install", modelData)
                    onLoginClicked: page.run("login", modelData)
                    onUseClicked: page.use(modelData.id, "")
                    onModelPicked: m => page.use(modelData.id, m)
                    onEffortPicked: e => store.effort = e
                    Component.onCompleted: if (page.pending === modelData.id && installed && loggedIn !== false) page.pending = ""
                }
            }

            // ===== Trợ lý dùng API key (Custom) =====
            Repeater {
                model: page.apis
                AssistantCard {
                    required property var modelData
                    letter: modelData.name.charAt(0)
                    icon: page.iconFor(modelData)
                    title: modelData.name
                    desc: "API key · " + modelData.base.replace(/^https?:\/\//, "").split("/")[0]
                          + " · " + (modelData.models || []).length + " model"
                    installed: true
                    loggedIn: modelData.loggedIn
                    loginText: "Nhập key"
                    reloginText: "Sửa key & model"
                    removable: true
                    provider: modelData
                    active: store.provider === modelData.id
                    onLoginClicked: keyDlg.openFor(modelData)
                    onUseClicked: page.use(modelData.id, "")
                    onModelPicked: m => page.use(modelData.id, m)
                    onRemoveClicked: page.saveCustoms(page.customs.filter(p => p.id !== modelData.id).map(page.plain))
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: addRow.implicitHeight + 32
                radius: 14
                color: addArea.containsMouse ? "#22262b" : "transparent"
                border.color: win.cBorder
                RowLayout {
                    id: addRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 16
                    spacing: 14
                    Rectangle {
                        width: 40; height: 40; radius: 20; color: "transparent"; border.color: "#555555"
                        Label { anchors.centerIn: parent; text: "＋"; font.pixelSize: 18; color: win.cText }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Label { text: "Custom · API key"; color: win.cText; font.pixelSize: 16; font.bold: true }
                        Label {
                            text: "OpenAI, Gemini, Claude API, OpenRouter, Groq, DeepSeek, xAI, Mistral, Ollama hoặc proxy riêng. Key được cất trong ví KDE."
                            color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                    }
                    PButton { text: "Thêm"; primary: true; onClicked: keyDlg.openFor(null) }
                }
                MouseArea { id: addArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
            }

            // ===== Nâng cao =====
            Label {
                text: (page.advanced ? "▾" : "▸") + "  Nâng cao: thêm trợ lý AI khác bằng lệnh"
                color: advArea.containsMouse ? win.cText : win.cMuted
                font.pixelSize: 14
                Layout.topMargin: 18
                MouseArea { id: advArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.advanced = !page.advanced }
            }
            ColumnLayout {
                visible: page.advanced
                Layout.fillWidth: true
                spacing: 10
                Repeater {
                    model: page.clis
                    AssistantCard {
                        required property var modelData
                        letter: modelData.name.charAt(0)
                        title: modelData.name
                        desc: "Lệnh: " + modelData.cmd
                        installed: modelData.installed
                        loggedIn: null
                        canLogin: !!modelData.login
                        removable: true
                        active: store.provider === modelData.id
                        onLoginClicked: page.run("login", modelData)
                        onUseClicked: page.use(modelData.id, "")
                        onRemoveClicked: page.saveCustoms(page.customs.filter(p => p.id !== modelData.id).map(page.plain))
                    }
                }
                Label {
                    text: "Trong lệnh, {prompt} là câu hỏi, {model} là model. Không có {prompt} thì câu hỏi gửi qua stdin. Ví dụ: gemini -p {prompt}"
                    color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                GridLayout {
                    columns: 2; columnSpacing: 10; rowSpacing: 8
                    Layout.fillWidth: true
                    PField { id: fName; placeholderText: "Tên (vd: Gemini)"; Layout.fillWidth: true }
                    PField { id: fCmd; placeholderText: "Lệnh (vd: gemini -p {prompt})"; Layout.fillWidth: true }
                    PField { id: fLogin; placeholderText: "Lệnh đăng nhập (vd: gemini)"; Layout.fillWidth: true }
                    PField { id: fModels; placeholderText: "Model, cách nhau dấu phẩy (tùy chọn)"; Layout.fillWidth: true }
                }
                PButton {
                    text: "＋ Thêm"
                    onClicked: {
                        const name = fName.text.trim(), cmd = fCmd.text.trim()
                        if (!name || !cmd) { page.msg = "Cần nhập tên và lệnh"; return }
                        const list = page.customs.map(page.plain)
                        list.push({ id: name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""), name: name, kind: "cli",
                                    cmd: cmd, login: fLogin.text.trim(),
                                    models: fModels.text.split(",").map(s => s.trim()).filter(s => s.length) })
                        fName.text = ""; fCmd.text = ""; fLogin.text = ""; fModels.text = ""
                        page.saveCustoms(list)
                    }
                }
            }

            // ===== Kết nối điện thoại (pentaphone-link, cổng 3911) =====
            Label { text: "Kết nối điện thoại"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 22 }
            Label {
                visible: !page.link
                text: "Dịch vụ kết nối điện thoại chưa chạy (pentaphone-link)."
                color: "#b8a070"; font.pixelSize: 13
            }
            RowLayout {
                visible: !!page.link
                spacing: 18
                Layout.fillWidth: true
                Rectangle {
                    implicitWidth: 156; implicitHeight: 156; radius: 10; color: "white"
                    visible: page.link && page.link.urls.length > 0
                    Image {
                        anchors.centerIn: parent
                        width: 140; height: 140; smooth: false; cache: false
                        source: page.link && page.link.urls.length ? "http://127.0.0.1:3911/qr.png?u=" + encodeURIComponent(page.link.urls[0]) : ""
                    }
                }
                ColumnLayout {
                    spacing: 6
                    Layout.fillWidth: true
                    Label {
                        text: "Điện thoại mới, cùng Wi-Fi với máy này:"
                        color: win.cText; font.pixelSize: 14
                    }
                    Label {
                        textFormat: Text.StyledText
                        text: "1. Quét mã bằng camera → tải <b>PentaOS.apk</b> → Cài đặt<br>"
                              + "2. Mở PentaOS, nhập tên người dùng <b>" + (page.link ? page.link.user : "") + "</b><br>"
                              + "3. Hai bên hiện cùng mã 6 số thì bấm <b>Cho phép</b> ở đây hoặc trên thông báo"
                        color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                    }
                    TextEdit {
                        readOnly: true; selectByMouse: true
                        text: page.link && page.link.urls.length ? page.link.urls[0] : "Máy chưa có mạng LAN"
                        color: "#cfe0f0"; font.pixelSize: 13; font.family: "monospace"
                    }
                }
            }
            // Tường lửa: cho điện thoại kết nối qua Wi-Fi (dịch vụ firewalld "pentaos-link")
            Rectangle {
                id: fwCard
                readonly property string fw: page.link ? (page.link.firewall || "") : ""
                visible: fw !== "" && fw !== "none"
                Layout.fillWidth: true
                implicitHeight: fwCol.implicitHeight + 24
                radius: 12
                color: fw === "on" ? "#1d2a1f" : "#262019"
                border.color: fw === "on" ? "#3f6b45" : "#7a6232"
                ColumnLayout {
                    id: fwCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 12
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Label {
                            Layout.fillWidth: true
                            text: ({ on: "● Điện thoại kết nối được qua Wi-Fi (mạng nhà và Tailscale)",
                                     off: "○ Đang chặn điện thoại kết nối qua Wi-Fi",
                                     missing: "○ Tường lửa đang chặn điện thoại. Cần cài phần hệ thống một lần.",
                                     checking: "Đang kiểm tra tường lửa…", unknown: "Không kiểm tra được tường lửa" })[fwCard.fw] || ""
                            color: fwCard.fw === "on" ? "#9fd09f" : "#e0c890"
                            font.pixelSize: 14; wrapMode: Text.Wrap
                        }
                        PButton {
                            id: fwBtn
                            property bool busy: false
                            visible: fwCard.fw === "on" || fwCard.fw === "off"
                            primary: fwCard.fw === "off"
                            text: busy ? "Đang đổi…" : (fwCard.fw === "on" ? "Tắt" : "Bật")
                            onClicked: {
                                if (busy) return
                                busy = true; page.fwMsg = ""
                                const x = new XMLHttpRequest()
                                x.onreadystatechange = function () {
                                    if (x.readyState !== XMLHttpRequest.DONE) return
                                    fwBtn.busy = false
                                    try { const d = JSON.parse(x.responseText); page.fwMsg = d.error || "" } catch (e) { page.fwMsg = "Không đổi được" }
                                    page.linkGet()
                                }
                                x.open("POST", "http://127.0.0.1:3911/api/firewall")
                                x.setRequestHeader("X-PentaOS", "1")
                                x.setRequestHeader("Content-Type", "application/json")
                                x.timeout = 95000
                                x.send(JSON.stringify({ on: fwCard.fw !== "on" }))
                            }
                        }
                    }
                    Label {
                        visible: fwCard.fw === "missing"
                        text: "Mở Terminal, chạy lệnh dưới (hỏi mật khẩu một lần). Sau đó bật/tắt ngay tại đây, không cần lệnh nữa:"
                        color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                    }
                    TextEdit {
                        visible: fwCard.fw === "missing"
                        readOnly: true; selectByMouse: true
                        text: page.link ? page.link.fw_setup : ""
                        color: "#cfe0f0"; font.pixelSize: 13; font.family: "monospace"
                    }
                    Label { visible: page.fwMsg.length > 0; text: "✗ " + page.fwMsg; color: "#e08080"; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                }
            }
            Repeater {
                model: page.link ? page.link.pending : []
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 64; radius: 12; color: "#262019"; border.color: "#7a6232"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 12
                        ColumnLayout {
                            spacing: 2; Layout.fillWidth: true
                            Label { text: "📱 " + modelData.device + " muốn kết nối"; color: win.cText; font.pixelSize: 14; font.bold: true }
                            Label { text: modelData.ip + " · kiểm tra điện thoại hiện cùng mã"; color: win.cMuted; font.pixelSize: 12 }
                        }
                        Label { text: modelData.code.slice(0, 3) + " " + modelData.code.slice(3); color: win.cText; font.pixelSize: 22; font.family: "monospace" }
                        PButton { text: "Cho phép"; onClicked: page.linkPost("/api/pair/decide", { id: modelData.id, allow: true }) }
                        PButton { text: "Từ chối"; danger: true; onClicked: page.linkPost("/api/pair/decide", { id: modelData.id, allow: false }) }
                    }
                }
            }
            Repeater {
                model: page.link ? page.link.devices : []
                RowLayout {
                    required property var modelData
                    spacing: 10
                    Label {
                        text: "✓ " + modelData.name + "   " + (modelData.ip || "") + "   · kết nối từ "
                              + new Date(modelData.added * 1000).toLocaleDateString(Qt.locale("vi_VN"), "d/M/yyyy")
                        color: "#9fd09f"; font.pixelSize: 13
                    }
                    PButton { text: "Gỡ"; danger: true; onClicked: page.linkPost("/api/devices/remove", { id: modelData.id }) }
                }
            }

            // ===== Lịch sử =====
            Label { text: "Lịch sử trò chuyện"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 22 }
            RowLayout {
                spacing: 8
                PButton {
                    property bool armed: false
                    text: armed ? "Bấm lần nữa để xóa hết" : "Xóa toàn bộ lịch sử chat"; danger: true
                    onClicked: {
                        if (!armed) { armed = true; return }
                        armed = false
                        Db.clearChats(); win.newChat(""); win.historyChanged(); win.page = "settings"
                        page.msg = "Đã xóa lịch sử trò chuyện"
                    }
                }
                Label { text: "Dự án vẫn được giữ lại."; color: win.cMuted; font.pixelSize: 12 }
            }

            // ===== Phím tắt =====
            Label { text: "Phím tắt"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 22 }
            Label {
                text: "Windows: mở PentaAI   ·   Alt+A: hỏi AI   ·   Alt+S: tìm kiếm   ·   Alt+N: ghi chú   ·   Alt+Z: sửa chính tả   ·   Alt+T: dịch   ·   Alt+Q: cài đặt PentaKuru"
                color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
            }
            }   // hết tab Chung
            Item { height: 30 }
        }
    }

    // Hộp nhập key + chọn nhiều model cho trợ lý dùng API (Custom).
    Popup {
        id: keyDlg
        property var editing: null          // trợ lý đang sửa, null = thêm mới
        property var fetched: []            // model tải về từ nhà cung cấp
        property var picked: []             // model đã chọn
        property string note: ""
        property bool busy: false
        readonly property var presets: [
            { n: "OpenAI", b: "https://api.openai.com/v1" },
            { n: "Google Gemini", b: "https://generativelanguage.googleapis.com/v1beta/openai" },
            { n: "Anthropic (Claude API)", b: "https://api.anthropic.com/v1" },
            { n: "OpenRouter", b: "https://openrouter.ai/api/v1" },
            { n: "Groq", b: "https://api.groq.com/openai/v1" },
            { n: "DeepSeek", b: "https://api.deepseek.com/v1" },
            { n: "xAI (Grok)", b: "https://api.x.ai/v1" },
            { n: "Mistral", b: "https://api.mistral.ai/v1" },
            { n: "Ollama (máy này)", b: "http://127.0.0.1:11434/v1" },
            { n: "Tùy chỉnh (proxy tương thích OpenAI)", b: "" }
        ]
        function openFor(p) {
            editing = p; note = ""; busy = false; fetched = []
            kShow.checked = false; kKey.text = ""; kManual.text = ""; kFilter.text = ""
            if (p) {
                kName.text = p.name; kBase.text = p.base; picked = (p.models || []).slice()
                const i = presets.findIndex(x => x.b === p.base)
                kPreset.currentIndex = i >= 0 ? i : presets.length - 1
            } else {
                kPreset.currentIndex = 0; kName.text = presets[0].n; kBase.text = presets[0].b; picked = []
            }
            open()
        }
        function allModels() {
            return picked.concat(kManual.text.split(",").map(s => s.trim()).filter(s => s && picked.indexOf(s) < 0))
        }
        function toggle(m) { picked = picked.indexOf(m) >= 0 ? picked.filter(x => x !== m) : picked.concat([m]) }
        function body(extra) {
            const b = { base: kBase.text.trim(), key: kKey.text.trim(), id: editing ? editing.id : "" }
            for (const k in extra) b[k] = extra[k]
            return b
        }
        function fetchModels() {
            busy = true; note = "Đang tải danh sách model…"
            Api.post("/providers/models", body({}), function (st, d) {
                busy = false
                if (d && d.models) { fetched = d.models; note = "Tải được " + d.models.length + " model. Bấm để chọn (chọn được nhiều)." }
                else note = "✗ " + ((d && d.error) || "Không tải được (cầu nối chưa chạy?)")
            }, 30000)
        }
        function test() {
            const ms = allModels()
            busy = true; note = "Đang kiểm tra " + (ms[0] || "") + "…"
            Api.post("/providers/test", body({ model: ms[0] || "" }), function (st, d) {
                busy = false
                note = d && d.ok ? "✓ Kết nối OK (" + d.secs + " giây, " + ms[0] + "): " + d.reply
                                 : "✗ " + ((d && d.error) || "Không kiểm tra được")
            }, 70000)
        }
        function save() {
            const name = kName.text.trim(), base = kBase.text.trim(), models = allModels()
            if (!name || !/^https?:\/\//.test(base)) { note = "Cần tên và Base URL (bắt đầu bằng https://)"; return }
            if (!editing && !kKey.text.trim() && !/127\.0\.0\.1|localhost/.test(base)) { note = "Dán API key trước khi lưu"; return }
            if (!models.length) { note = "Chọn hoặc nhập ít nhất một model"; return }
            let id = editing ? editing.id : name.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/đ/g, "d")
                                         .replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "api"
            if (!editing) { const base0 = id; let n = 2; while (win.providers.some(p => p.id === id)) id = base0 + "-" + n++ }
            const list = page.customs.filter(p => p.id !== id).map(page.plain)
            list.push({ id: id, name: name, kind: "api", base: base, models: models })
            const key = kKey.text.trim()
            busy = true
            Api.post("/providers", { providers: list }, function (st) {
                if (st !== 200) { busy = false; note = "Lưu không được (cầu nối chưa chạy?)"; return }
                const done = function () { busy = false; win.refreshProviders(); page.msg = "Đã lưu " + name; keyDlg.close() }
                if (key) Api.post("/providers/key", { id: id, key: key }, function (st2, d2) {
                    if (d2 && d2.stored === "file") page.msg = "Đã lưu " + name + " (máy chưa có ví KDE, key nằm trong file riêng)"
                    done()
                })
                else done()
            })
        }

        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(620, page.width - 40)
        height: Math.min(dlgCol.implicitHeight + 48, page.height - 40)
        modal: true
        focus: true
        padding: 24
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle { radius: 16; color: win.cBg; border.color: "#3a3f46" }
        Overlay.modal: Rectangle { color: "#a0000000" }

        ScrollView {
            anchors.fill: parent
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                id: dlgCol
                width: parent.width
                spacing: 10
                Label { text: keyDlg.editing ? "Sửa " + keyDlg.editing.name : "Thêm AI bằng API key"; color: win.cText; font.pixelSize: 20; font.bold: true }
                Label { text: "Nhà cung cấp"; color: win.cMuted; font.pixelSize: 12 }
                ComboBox {
                    id: kPreset
                    Layout.fillWidth: true
                    model: keyDlg.presets.map(x => x.n)
                    onActivated: i => {
                        const pr = keyDlg.presets[i]
                        if (pr.b) kBase.text = pr.b
                        if (!keyDlg.editing) kName.text = pr.b ? pr.n : ""
                        keyDlg.fetched = []
                    }
                }
                GridLayout {
                    columns: 2; columnSpacing: 10; rowSpacing: 6
                    Layout.fillWidth: true
                    Label { text: "Tên hiển thị"; color: win.cMuted; font.pixelSize: 12 }
                    Label { text: "Base URL"; color: win.cMuted; font.pixelSize: 12 }
                    PField { id: kName; Layout.fillWidth: true; placeholderText: "vd: OpenAI cá nhân" }
                    PField { id: kBase; Layout.fillWidth: true; placeholderText: "https://…/v1" }
                }
                Label { text: "API key"; color: win.cMuted; font.pixelSize: 12 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PField {
                        id: kKey
                        Layout.fillWidth: true
                        echoMode: kShow.checked ? TextInput.Normal : TextInput.Password
                        placeholderText: keyDlg.editing && keyDlg.editing.loggedIn ? "Đã lưu key · để trống nếu không đổi" : "Dán key (sk-…, AIza…)"
                    }
                    CheckBox { id: kShow; text: "Hiện"; palette.windowText: win.cMuted }
                }
                RowLayout {
                    spacing: 8
                    Label { text: "Model"; color: win.cMuted; font.pixelSize: 12; Layout.fillWidth: true }
                    PButton { text: "Tải danh sách model"; onClicked: if (!keyDlg.busy) keyDlg.fetchModels() }
                }
                // Model đã chọn
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: keyDlg.picked.length > 0
                    Repeater {
                        model: keyDlg.picked
                        Chip { required property string modelData; text: "✓ " + modelData; on: true; onClicked: keyDlg.toggle(modelData) }
                    }
                }
                PField {
                    id: kFilter
                    visible: keyDlg.fetched.length > 12
                    Layout.fillWidth: true
                    placeholderText: "Lọc model (vd: gpt, gemini, claude…)"
                }
                ScrollView {
                    visible: keyDlg.fetched.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(160, fetchedFlow.implicitHeight + 4)
                    clip: true
                    contentWidth: availableWidth
                    Flow {
                        id: fetchedFlow
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: keyDlg.fetched.filter(m => keyDlg.picked.indexOf(m) < 0
                                                              && m.toLowerCase().indexOf(kFilter.text.trim().toLowerCase()) >= 0).slice(0, 150)
                            Chip { required property string modelData; text: modelData; on: false; onClicked: keyDlg.toggle(modelData) }
                        }
                    }
                }
                PField {
                    id: kManual
                    Layout.fillWidth: true
                    placeholderText: "Hoặc gõ tên model, cách nhau dấu phẩy (vd: gpt-5-mini, gemini-3-flash)"
                }
                Label {
                    visible: keyDlg.note.length > 0
                    text: keyDlg.note
                    color: keyDlg.note.startsWith("✓") ? "#9fd09f" : keyDlg.note.startsWith("✗") ? "#e08080" : win.cMuted
                    font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                RowLayout {
                    Layout.topMargin: 6
                    spacing: 8
                    BusyIndicator { running: keyDlg.busy; visible: keyDlg.busy; implicitWidth: 28; implicitHeight: 28 }
                    Item { Layout.fillWidth: true }
                    PButton { text: "Kiểm tra"; onClicked: if (!keyDlg.busy) keyDlg.test() }
                    PButton { text: "Hủy"; onClicked: keyDlg.close() }
                    PButton { text: "Lưu"; primary: true; onClicked: if (!keyDlg.busy) keyDlg.save() }
                }
            }
        }
    }
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on: false
        signal clicked()
        implicitWidth: chipLabel.implicitWidth + 20
        implicitHeight: 28
        radius: 14
        color: on ? "#2c3a2c" : (chipArea.containsMouse ? "#2a2e33" : win.cField)
        border.color: on ? "#4a7a4a" : win.cBorder
        Label { id: chipLabel; anchors.centerIn: parent; text: chip.text; color: chip.on ? "#cfe8cf" : win.cText; font.pixelSize: 12 }
        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
    }

    // Thẻ một trợ lý: chỉ hiện đúng một nút chính theo trạng thái.
    // Một bước trong tab Tài khoản: số thứ tự, logo, mô tả, trạng thái, nút.
    component StepCard: Rectangle {
        id: sc
        property int n: 1
        property string icon: ""
        property string title: ""
        property string desc: ""
        property bool done: false
        property bool locked: false
        property string doneText: ""
        property string btnText: ""
        property bool showExtra: false                 // hiện phần thêm (ô nhập…) bên dưới
        default property alias extra: scExtra.data
        signal act()
        Layout.fillWidth: true
        Layout.maximumWidth: 860
        implicitHeight: scCol.implicitHeight + 28
        radius: 14
        color: win.cField
        border.color: done ? "#3f6b45" : win.cBorder
        opacity: locked ? 0.55 : 1
        ColumnLayout {
            id: scCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 14
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    width: 26; height: 26; radius: 13
                    color: sc.done ? "#3f6b45" : "transparent"; border.color: sc.done ? "#3f6b45" : win.cMuted
                    Label { anchors.centerIn: parent; text: sc.done ? "✓" : sc.n; color: win.cText; font.pixelSize: 13; font.bold: true }
                }
                Image { source: "../logos/" + sc.icon + ".svg"; sourceSize: Qt.size(28, 28); Layout.preferredWidth: 28; Layout.preferredHeight: 28 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label { text: sc.title; color: win.cText; font.pixelSize: 15; font.bold: true }
                    Label {
                        text: sc.locked ? "Làm bước 1 (Cài công cụ) trước." : (sc.done ? sc.doneText : sc.desc)
                        color: sc.done ? "#9fd09f" : win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                    }
                }
                PButton {
                    visible: sc.btnText.length > 0 && !sc.locked && !(sc.done && sc.n === 1)
                    text: sc.btnText
                    primary: !sc.done
                    onClicked: sc.act()
                }
            }
            ColumnLayout { id: scExtra; Layout.fillWidth: true; visible: sc.showExtra }
        }
    }

    component AssistantCard: Rectangle {
        id: card
        property string letter
        property string icon: ""
        property string title
        property string desc
        property string hint: ""
        property bool installed: false
        property var loggedIn: null          // true / false / null (không kiểm tra được)
        property bool active: false
        property bool canLogin: true
        property bool removable: false
        property var provider: null
        property string loginText: "Đăng nhập"
        property string reloginText: "Đăng nhập lại"
        signal installClicked()
        signal loginClicked()
        signal useClicked()
        signal removeClicked()
        signal modelPicked(string model)
        signal effortPicked(string effort)

        readonly property string step: !installed ? "install" : (loggedIn === false ? "login" : (active ? "active" : "use"))

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 32
        radius: 14
        color: active ? "#24282d" : win.cField
        border.color: active ? "#6b7b8c" : win.cBorder
        border.width: active ? 1.5 : 1

        RowLayout {
            id: body
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 16
            spacing: 14

            Rectangle {
                Layout.alignment: Qt.AlignTop
                width: 40; height: 40; radius: 20
                color: card.icon ? "#16181b" : (card.active ? win.cText : "#333333")
                border.color: card.icon && card.active ? "#6b7b8c" : "transparent"
                Label { visible: !card.icon; anchors.centerIn: parent; text: card.letter; font.pixelSize: 17; font.bold: true; color: card.active ? win.cBg : win.cText }
                Image {
                    visible: !!card.icon
                    anchors.centerIn: parent
                    width: card.icon === "pentakuru" ? 28 : 22; height: width
                    sourceSize: Qt.size(64, 64)
                    smooth: true
                    source: card.icon ? Qt.resolvedUrl("../logos/" + card.icon + ".svg") : ""
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Label { text: card.title; color: win.cText; font.pixelSize: 16; font.bold: true }
                Label { text: card.desc; color: win.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; visible: text.length > 0 }
                // Ba bước
                RowLayout {
                    spacing: 14
                    Layout.topMargin: 2
                    Step { n: "1"; label: "Cài đặt"; done: card.installed }
                    Step { visible: card.canLogin; n: "2"; label: card.loggedIn === null && card.installed ? card.loginText + " (nếu chưa)" : card.loginText; done: card.loggedIn === true }
                    Step { n: card.canLogin ? "3" : "2"; label: "Đang dùng"; done: card.active }
                }
                Label { visible: card.hint.length > 0 && card.installed && card.loggedIn !== true; text: "💡 " + card.hint; color: "#b8a070"; font.pixelSize: 12 }
                // Chọn model + mức suy nghĩ khi đang dùng
                Rectangle { visible: picker.visible; Layout.fillWidth: true; Layout.topMargin: 8; height: 1; color: win.cBorder }
                ModelPicker {
                    id: picker
                    visible: card.active && card.provider !== null && card.step === "active"
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    provider: card.provider
                    model: store.model
                    effort: store.effort
                    onModelPicked: m => card.modelPicked(m)
                    onEffortPicked: e => card.effortPicked(e)
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                PButton {
                    Layout.alignment: Qt.AlignRight
                    visible: card.step !== "active"
                    primary: true
                    text: ({ install: "Cài đặt", login: card.loginText, use: "Dùng trợ lý này" })[card.step] || ""
                    onClicked: card.step === "install" ? card.installClicked() : card.step === "login" ? card.loginClicked() : card.useClicked()
                }
                Label { visible: card.step === "active"; text: "✓ Đang dùng"; color: "#9fd09f"; font.pixelSize: 14; Layout.alignment: Qt.AlignRight }
                Label {
                    visible: card.installed && card.canLogin && card.step !== "login" && card.title !== "PentaKuru"
                    text: card.loggedIn === true ? card.reloginText : card.loginText
                    color: liArea.containsMouse ? win.cText : win.cMuted; font.pixelSize: 12; font.underline: true
                    Layout.alignment: Qt.AlignRight
                    MouseArea { id: liArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.loginClicked() }
                }
                Label {
                    visible: card.removable
                    text: "Xóa"; color: "#e08080"; font.pixelSize: 12; font.underline: true
                    Layout.alignment: Qt.AlignRight
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.removeClicked() }
                }
            }
        }
    }
    component Step: Row {
        property string n
        property string label
        property bool done
        spacing: 5
        Rectangle {
            width: 16; height: 16; radius: 8
            color: done ? "#4a7a4a" : "transparent"; border.color: done ? "#4a7a4a" : "#555555"
            Label { anchors.centerIn: parent; text: done ? "✓" : n; font.pixelSize: 10; color: done ? "#e8f5e8" : win.cMuted }
        }
        Label { text: label; font.pixelSize: 12; color: done ? "#9fd09f" : win.cMuted; anchors.verticalCenter: parent.verticalCenter }
    }
}
