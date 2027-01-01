// PentaOS Dock: một widget, hai kiểu thanh (cấu hình "mode"):
//  - top:    5 app dùng nhiều nhất, tự động (pentaos-top-apps).
//  - custom: thanh riêng 5 ô người dùng tự chọn. Ô trống luôn thấy: bấm để chọn app
//            (có ô tìm kiếm) hoặc kéo app (menu ứng dụng, Dolphin...) thả lên ô.
//            Chuột phải app: Đổi app / Bỏ khỏi ô.
//  - both:   một dock, luôn chỉ 5 ô, nhiều trang: trang đầu là 5 app dùng nhiều (mặc định);
//            lăn chuột xuống = các trang 5 ô tự chọn (pinPages trang), lăn lên = quay về.
//            App đã ghim không lặp lại ở trang dùng nhiều.
// App đang chạy: bấm để chuyển tới / thu nhỏ. App chưa chạy: bấm để mở.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    // chữ và nét vẽ theo màu chữ của thanh: thanh tối ra trắng, thanh sáng ra đen
    readonly property color chu: Kirigami.Theme.textColor
    // đang mở ô chọn app: giữ panel không tự ẩn
    Plasmoid.status: picker.visible ? PlasmaCore.Types.AcceptingInputStatus : PlasmaCore.Types.ActiveStatus

    readonly property int maxApps: 5
    readonly property bool custom: Plasmoid.configuration.mode === "custom"
    readonly property bool both: Plasmoid.configuration.mode === "both"
    readonly property bool editable: root.custom || root.both
    // ô tự chọn bắt đầu từ ô thứ mấy trong dock
    readonly property int pinOffset: root.both ? root.maxApps : 0
    // số trang ô tự chọn: 1 trang cũ + 3 trang trống để thêm app
    readonly property int pinPages: root.both ? 4 : 1
    readonly property int maxPins: root.pinPages * root.maxApps
    // kiểu both: trang đang hiện, 0 = app dùng nhiều, 1..pinPages = ô tự chọn
    property int page: 0
    // kéo app vào khi đang ở trang dùng nhiều: nhảy tới trang đầu tiên còn ô trống
    onDroppingChanged: if (dropping && both && page === 0) {
        const free = root.pins.indexOf("")
        page = 1 + (free < 0 ? 0 : Math.floor(free / root.maxApps))
    }
    // xếp hạng dùng nhiều (lấy dư để còn app bù khi app ghim trùng top)
    property var topApps: [
        "applications:com.microsoft.VSCode.desktop", "applications:firefox.desktop",
        "applications:org.kde.konsole.desktop", "applications:org.kde.dolphin.desktop",
        "applications:systemsettings.desktop"
    ]
    // app đã ghim nhưng không còn trên máy: coi như ô trống để bấm chọn app khác
    function gone(id) { return id.startsWith("applications:") && root.allApps.length > 0 && !root.allApps.some(a => a.id === id) }
    // pinnedApps: đúng maxPins phần tử theo ô, "" = ô trống
    readonly property var pins: {
        const p = (Plasmoid.configuration.pinnedApps || []).slice(0, root.maxPins).map(x => root.gone(x) ? "" : x)
        while (p.length < root.maxPins) p.push("")
        return p
    }
    // các ô của dock ("" = ô trống); kiểu both = 5 dùng nhiều + các trang tự chọn
    readonly property var slots: {
        if (root.custom) return root.pins
        const out = root.topApps.filter(x => !root.both || root.pins.indexOf(x) < 0).slice(0, root.maxApps)
        while (out.length < root.maxApps) out.push("")
        return root.both ? out.concat(root.pins) : out
    }
    // ô i có đang được hiện không
    function shown(i) { return !root.both || Math.floor(i / root.maxApps) === root.page }
    readonly property var launchers: root.slots.filter(x => x)
    property bool dropping: false


    // "file:///usr/share/applications/x.desktop" → "applications:x.desktop" (dạng TasksModel hiểu)
    function launcherId(url) {
        let s = String(url)
        if (s.startsWith("applications:")) return s
        if (!s.endsWith(".desktop")) return ""
        const m = /\/applications\/([^/]+\.desktop)$/.exec(s)
        return m ? "applications:" + m[1] : s
    }
    // ghim app vào ô i (app đó đang ghim ở ô khác thì chuyển sang ô này)
    function pinAt(i, url) {
        const id = launcherId(url)
        if (!id || i < 0 || i >= root.maxPins) return
        const p = root.pins.map(x => x === id ? "" : x)
        p[i] = id
        Plasmoid.configuration.pinnedApps = p
    }
    function unpinAt(i) {
        const p = root.pins.slice()
        p[i] = ""
        Plasmoid.configuration.pinnedApps = p
    }

    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        launcherList: root.launchers
    }

    // Cập nhật xếp hạng và danh sách app lúc khởi động và mỗi 10 phút
    P5Support.DataSource {
        id: exec
        engine: "executable"
        readonly property string cmd: "\"$HOME/.local/bin/pentaos-top-apps\" 25"
        onNewData: (source, data) => {
            disconnectSource(source)
            try {
                const list = JSON.parse(data.stdout)
                if (list.length && JSON.stringify(list) !== JSON.stringify(root.topApps))
                    root.topApps = list
            } catch (e) {}
        }
    }
    Timer {
        interval: 10 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!root.custom) exec.connectSource(exec.cmd)
            if (root.editable) appsExec.connectSource(appsExec.cmd)
        }
    }

    // ---------- ô chọn app cho một ô của dock ----------
    property var allApps: []
    property int pickSlot: -1
    P5Support.DataSource {
        id: appsExec
        engine: "executable"
        readonly property string cmd: "\"$HOME/.local/bin/pentaos-list-apps\""
        onNewData: (source, data) => {
            disconnectSource(source)
            try { root.allApps = JSON.parse(data.stdout) } catch (e) {}
        }
    }
    function openPicker(i, item) {
        appsExec.connectSource(appsExec.cmd)      // đọc lại mỗi lần mở: có app mới cài cũng thấy
        root.pickSlot = i
        search.text = ""
        list.currentIndex = 0
        picker.visualParent = item
        picker.visible = true
        picker.requestActivate()
        search.forceActiveFocus()
    }
    PlasmaCore.Dialog {
        id: picker
        type: PlasmaCore.Dialog.PopupMenu
        location: Plasmoid.location
        hideOnWindowDeactivate: true
        flags: Qt.WindowStaysOnTopHint
        mainItem: ColumnLayout {
            width: Kirigami.Units.gridUnit * 18
            height: Kirigami.Units.gridUnit * 22
            spacing: Kirigami.Units.smallSpacing
            Keys.onEscapePressed: picker.visible = false

            PC3.Label {
                text: "Chọn app cho ô " + (root.pickSlot + 1)
                opacity: 0.7
            }
            PC3.TextField {
                id: search
                Layout.fillWidth: true
                placeholderText: "Tìm app…"
                focus: true
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onEscapePressed: picker.visible = false
                onAccepted: if (list.count) list.pick(list.currentIndex)
                onTextChanged: list.currentIndex = 0
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                highlightMoveDuration: 0
                // dòng đầu: trả ô về tự động (chỉ khi ô đang ghim)
                model: {
                    const q = search.text.trim().toLowerCase()
                    const cur = root.pins[root.pickSlot] || ""
                    const apps = root.allApps.filter(a => a.id !== cur &&
                        (!q || a.name.toLowerCase().indexOf(q) >= 0 || a.desc.toLowerCase().indexOf(q) >= 0 || a.kw.indexOf(q) >= 0))
                    const auto = root.pins[root.pickSlot] && !q
                        ? [{ id: "", name: "Để trống ô này", desc: "Bỏ app khỏi ô " + (root.pickSlot + 1), icon: "edit-clear" }] : []
                    return auto.concat(apps)
                }
                function pick(i) {
                    const a = model[i]
                    if (!a) return
                    if (a.id) root.pinAt(root.pickSlot, a.id)
                    else root.unpinAt(root.pickSlot)
                    picker.visible = false
                }
                delegate: PC3.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    highlighted: ListView.isCurrentItem
                    onClicked: list.pick(index)
                    onHoveredChanged: if (hovered) list.currentIndex = index
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing * 2
                        Kirigami.Icon {
                            source: modelData.icon || "application-x-executable"
                            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            PC3.Label { text: modelData.name; elide: Text.ElideRight; Layout.fillWidth: true }
                            PC3.Label {
                                text: modelData.desc; visible: text.length > 0; opacity: 0.6
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                        }
                    }
                }
                PC3.Label {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: root.allApps.length ? "Không tìm thấy app" : "Đang tải…"
                    opacity: 0.6
                }
            }
        }
    }

    PlasmaExtras.Menu {
        id: appMenu
        property int slot: -1
        property string launcher: ""
        placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
        PlasmaExtras.MenuItem {
            text: "Đổi app ở ô " + (appMenu.slot + 1) + "…"
            icon: "edit-find"
            onClicked: root.openPicker(appMenu.slot, appMenu.visualParent)
        }
        PlasmaExtras.MenuItem {
            text: "Bỏ khỏi ô " + (appMenu.slot + 1)
            icon: "window-unpin"
            onClicked: root.unpinAt(appMenu.slot)
        }
    }

    fullRepresentation: Item {
        id: dock
        readonly property real iconSize: Math.max(24, Math.min(height, 64) * 0.72)
        readonly property real cell: iconSize + 10
        readonly property real step: cell + 6
        // kiểu both: các trang cùng nằm một chỗ, chỉ hiện một trang
        function cellX(i) { return (i % root.maxApps) * step }
        readonly property real dotsWidth: root.both ? 12 : 0
        Layout.minimumWidth: root.maxApps * step - 6 + dotsWidth
        Layout.preferredWidth: root.maxApps * step - 6 + dotsWidth
        Layout.fillHeight: true

        // lăn xuống = trang sau, lăn lên = trang trước (gom đủ một nấc, để bàn cảm ứng không lướt qua nhiều trang)
        WheelHandler {
            enabled: root.both
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real acc: 0
            onWheel: (ev) => {
                const d = ev.angleDelta.y || -ev.angleDelta.x
                if (d * acc < 0) acc = 0
                acc += d
                if (Math.abs(acc) < 120) return
                root.page = Math.max(0, Math.min(root.pinPages, root.page + (acc < 0 ? 1 : -1)))
                acc = 0
            }
        }

        // chấm báo trang (bấm để tới trang đó)
        Column {
            visible: root.both
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: root.both ? root.pinPages + 1 : 0
                delegate: Item {
                    required property int index
                    width: 10; height: 8
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.page === parent.index ? 5 : 3; height: width; radius: width / 2
                        color: root.chu
                        opacity: root.page === parent.index ? 1 : 0.45
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.page = parent.index }
                }
            }
        }

        // thả app lên ô nào thì ghim vào ô đó
        DropArea {
            id: dockDrop
            anchors.fill: parent
            enabled: root.editable
            // chỉ số ô tự chọn dưới con trỏ, tính cả trang đang hiện
            readonly property int slotAt: Math.max(0, root.page - 1) * root.maxApps
                + Math.max(0, Math.min(root.maxApps - 1, Math.floor(drag.x / dock.step)))
            onEntered: (drag) => root.dropping = true
            onExited: root.dropping = false
            onDropped: (drop) => {
                root.dropping = false
                if (drop.urls.length) root.pinAt(slotAt, drop.urls[0])
                drop.accept()
            }
        }

        // khung các ô tự chọn; ô trống bấm được để chọn app
        Repeater {
            model: root.editable ? root.maxPins : 0
            delegate: Item {
                id: cellItem
                required property int index      // chỉ số ô tự chọn 0..maxPins-1
                x: dock.cellX(root.pinOffset + index)
                visible: root.shown(root.pinOffset + index)
                width: dock.cell
                height: dock.height
                readonly property bool empty: !root.pins[index]
                Rectangle {
                    visible: cellItem.empty || (dockDrop.containsDrag && dockDrop.slotAt === cellItem.index)
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -2
                    width: dock.iconSize + 6
                    height: width
                    radius: 8
                    color: dockDrop.containsDrag && dockDrop.slotAt === cellItem.index ? Qt.alpha(root.chu, 0.2) : "transparent"
                    border.color: cellItem.empty ? Qt.alpha(root.chu, 0.8) : Qt.alpha(root.chu, 0.27)
                    border.width: 1.5
                }
                // ô trống: bấm để chọn app; ô có app: icon nằm đè lên (xem Repeater bên dưới)
                MouseArea {
                    anchors.fill: parent
                    enabled: cellItem.empty
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openPicker(cellItem.index, cellItem)
                }
                Text {
                    visible: cellItem.empty
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -2
                    text: cellItem.index + 1
                    font.pixelSize: 13
                    color: Qt.alpha(root.chu, 0.8)
                }
            }
        }

        // Thứ tự trong TasksModel không theo ô (app đang chạy bị đẩy xuống cuối),
        // nên mỗi icon tự đặt x theo ô của nó trong root.slots.
        Repeater {
            model: tasks
            delegate: Item {
                id: app
                required property var model
                required property int index
                readonly property bool running: model.IsWindow === true || model.IsGroupParent === true
                readonly property string launcher: root.launcherId(model.LauncherUrlWithoutIcon || "")
                readonly property int slot: root.slots.indexOf(launcher)
                visible: (model.IsLauncher === true || model.HasLauncher === true) && slot >= 0 && root.shown(slot)
                x: dock.cellX(Math.max(0, slot))
                width: dock.cell
                height: dock.height
                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Kirigami.Icon {
                    id: icon
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -2
                    width: dock.iconSize
                    height: width
                    source: app.model.decoration
                    scale: mouse.containsMouse ? 1.15 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
                // chấm báo app đang chạy (kiểu macOS)
                Rectangle {
                    visible: app.running
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: app.model.IsActive ? 10 : 4
                    height: 4
                    radius: 2
                    color: root.chu
                    opacity: app.model.IsActive ? 1 : 0.6
                    Behavior on width { NumberAnimation { duration: 120 } }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: (ev) => {
                        const idx = tasks.makeModelIndex(app.index)
                        if (ev.button === Qt.RightButton) {
                            if (!root.editable || app.slot < root.pinOffset) return
                            appMenu.slot = app.slot - root.pinOffset
                            appMenu.launcher = app.launcher
                            appMenu.visualParent = app
                            appMenu.openRelative()
                            return
                        }
                        if (ev.button === Qt.MiddleButton) { tasks.requestNewInstance(idx); return }
                        if (!app.running) { tasks.requestActivate(idx); return }
                        if (app.model.IsActive) { tasks.requestToggleMinimized(idx); return }
                        // nhóm nhiều cửa sổ: kích hoạt cửa sổ đầu tiên
                        tasks.requestActivate(app.model.IsGroupParent ? tasks.makeModelIndex(app.index, 0) : idx)
                    }
                }
            }
        }
    }
}
