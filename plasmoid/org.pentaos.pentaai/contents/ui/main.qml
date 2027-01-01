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
    Plasmoid.icon: "pentaai"
    toolTipMainText: "PentaAI"
    toolTipSubText: "Bấm: menu (PentaAI, khóa, ngủ, tắt máy) · Phím Windows: chat"
    preferredRepresentation: fullRepresentation
    // chữ và nét vẽ theo màu chữ của thanh: thanh tối ra trắng, thanh sáng ra đen
    readonly property color chu: Kirigami.Theme.textColor
    activationTogglesExpanded: false

    function toggleChat() {
        exec.connectSource("setsid -f \"$HOME/.local/bin/pentaai-toggle\" >/dev/null 2>&1")
    }
    function run(cmd) {
        exec.connectSource("setsid -f sh -c '" + cmd + "' >/dev/null 2>&1")
    }

    // Menu khi bấm logo ngũ giác: cửa sổ riêng (QMenu) nên thanh trên 24px không cắt mất.
    // Khởi động lại / Tắt máy qua KDE (lưu phiên, đóng app gọn); KDE lỗi thì gọi systemctl.
    PlasmaExtras.Menu {
        id: powerMenu
        placement: PlasmaExtras.Menu.BottomPosedLeftAlignedPopup
        PlasmaExtras.MenuItem { text: "PentaAI"; icon: "pentaai"; onClicked: root.toggleChat() }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem { text: "Khóa màn hình"; icon: "system-lock-screen"; onClicked: root.run("loginctl lock-session") }
        PlasmaExtras.MenuItem { text: "Ngủ"; icon: "system-suspend"; onClicked: root.run("systemctl suspend") }
        PlasmaExtras.MenuItem { text: "Khởi động lại"; icon: "system-reboot"
            onClicked: root.run("qdbus6 org.kde.Shutdown /Shutdown logoutAndReboot || systemctl reboot") }
        PlasmaExtras.MenuItem { text: "Tắt máy"; icon: "system-shutdown"
            onClicked: root.run("qdbus6 org.kde.Shutdown /Shutdown logoutAndShutdown || systemctl poweroff") }
    }

    // Phím Meta (activateLauncherMenu) và phím tắt của widget đều vào đây
    Connections {
        target: Plasmoid
        function onActivated() { root.toggleChat() }
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source) => disconnectSource(source)
    }

    // App đang dùng (hiện cạnh logo, kiểu macOS). PentaKuru và PentaAI không tính.
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual      // icon giữ nguyên chỗ, app mới mở nối vào cuối
        launchInPlace: true
    }
    property string activeApp: ""
    function refreshActive() {
        const i = tasks.activeTask
        if (!i || !i.valid) return            // đang mở menu / bấm ra màn hình: giữ tên app trước đó
        const id = String(tasks.data(i, TaskManager.AbstractTasksModel.AppId) || "")
        if (!isOwn(id)) root.activeApp = String(tasks.data(i, TaskManager.AbstractTasksModel.AppName) || id)
    }
    // chính PentaKuru / khung PentaAI: không phải app đang chạy
    function isOwn(id) { return /^(penteye|pentakuru|pentaai|qml6?|org\.qt-project\.qml.*)(\.desktop)?$/i.test(id) }
    Connections {
        target: tasks
        function onActiveTaskChanged() { root.refreshActive(); rebuildSoon.restart() }
        function onRowsInserted() { rebuildSoon.restart() }
        function onRowsRemoved() { rebuildSoon.restart() }
        function onRowsMoved() { rebuildSoon.restart() }
        function onModelReset() { rebuildSoon.restart() }
        function onDataChanged() { rebuildSoon.restart() }
    }
    Component.onCompleted: { refreshActive(); rebuild() }

    // ---------- các app đang chạy, hiện cạnh tên app ----------
    readonly property int maxRunning: 5          // tối đa 5 icon; còn lại gom vào nút "+N"
    property var running: []                     // [{appId, name, icon, active, wins: [{row, child, title, active}]}]
    readonly property var shownApps: running.slice(0, maxRunning)
    readonly property var moreApps: running.slice(maxRunning)
    // dòng trong danh sách sổ xuống: mọi cửa sổ của app (hoặc của các app dư)
    property string popupFor: ""                 // appId, hoặc "+" cho nút "+N"
    readonly property var popupRows: {
        const out = []
        for (const a of popupFor === "+" ? moreApps : running.filter(x => x.appId === popupFor))
            for (const w of a.wins) out.push({ icon: a.icon, row: w.row, child: w.child, title: w.title || a.name, active: w.active })
        return out
    }
    onPopupRowsChanged: if (winList.visible && popupRows.length === 0) winList.visible = false
    Timer { id: rebuildSoon; interval: 60; onTriggered: root.rebuild() }

    function rebuild() {
        const R = TaskManager.AbstractTasksModel, out = []
        for (let r = 0; r < tasks.count; r++) {
            const i = tasks.makeModelIndex(r)
            const group = tasks.data(i, R.IsGroupParent) === true
            if (!group && tasks.data(i, R.IsWindow) !== true) continue
            if (tasks.data(i, R.SkipTaskbar) === true) continue
            const id = String(tasks.data(i, R.AppId) || ""), name = String(tasks.data(i, R.AppName) || id)
            if (isOwn(id)) continue
            const wins = []
            for (let c = 0; c < (group ? tasks.rowCount(i) : 1); c++) {
                const w = group ? tasks.makeModelIndex(r, c) : i
                wins.push({ row: r, child: group ? c : -1, title: String(tasks.data(w, Qt.DisplayRole) || ""),
                            active: tasks.data(w, R.IsActive) === true })
            }
            out.push({ appId: id || name, name: name, icon: tasks.data(i, Qt.DecorationRole), active: wins.some(w => w.active), wins: wins })
        }
        root.running = out
        if (!out.some(a => a.name === root.activeApp)) root.activeApp = ""      // app vừa tắt: bỏ tên
    }
    function indexOf(w) { return w.child >= 0 ? tasks.makeModelIndex(w.row, w.child) : tasks.makeModelIndex(w.row) }
    function activate(w) { w.active ? tasks.requestToggleMinimized(indexOf(w)) : tasks.requestActivate(indexOf(w)) }
    function closeWin(w) { tasks.requestClose(indexOf(w)) }      // như bấm X trên cửa sổ: app vẫn kịp hỏi lưu
    function openList(which, item) {
        if (winList.visible && popupFor === which) { winList.visible = false; return }
        popupFor = which
        winList.visualParent = item
        winList.visible = true
        winList.requestActivate()
    }

    PlasmaCore.Dialog {
        id: winList
        type: PlasmaCore.Dialog.PopupMenu
        location: PlasmaCore.Types.TopEdge
        hideOnWindowDeactivate: true
        flags: Qt.WindowStaysOnTopHint
        mainItem: Column {
            id: winCol
            readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
            width: Kirigami.Units.gridUnit * 18
            height: root.popupRows.length * rowHeight
            Keys.onEscapePressed: winList.visible = false
            Repeater {
                model: root.popupRows
                delegate: PC3.ItemDelegate {
                    id: winRow
                    required property var modelData
                    width: winCol.width; height: winCol.rowHeight
                    highlighted: hovered || modelData.active
                    onClicked: { winList.visible = false; if (!modelData.active) tasks.requestActivate(root.indexOf(modelData)) }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing * 2
                        Kirigami.Icon {
                            source: winRow.modelData.icon
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        }
                        PC3.Label { text: winRow.modelData.title; elide: Text.ElideMiddle; textFormat: Text.PlainText; Layout.fillWidth: true }
                        PC3.ToolButton {
                            icon.name: "window-close"
                            display: PC3.AbstractButton.IconOnly
                            text: "Đóng"
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                            onClicked: root.closeWin(winRow.modelData)
                        }
                    }
                }
            }
        }
    }

    fullRepresentation: RowLayout {
        spacing: 8
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.minimumHeight: 18
        Layout.fillHeight: true

        Item {
            Layout.preferredWidth: 26
            Layout.fillHeight: true
            PentaLogo {
                anchors.centerIn: parent
                width: Math.max(16, Math.min(parent.width, parent.height) * 0.85)
                height: width
                fill: "#00000000"
                line: root.chu
                accent: root.chu
            }
            MouseArea {
                id: logoArea
                anchors.fill: parent
                onClicked: { powerMenu.visualParent = logoArea; powerMenu.openRelative() }
            }
        }
        Text {
            visible: root.activeApp.length > 0
            text: root.activeApp
            color: root.chu
            font.pixelSize: 13
            font.weight: Font.DemiBold
            Layout.rightMargin: 6
        }

        // Icon app đang chạy. 1 cửa sổ: bấm để hiện (đang hiện thì thu nhỏ), rê chuột hiện dấu ✕ để tắt.
        // Nhiều cửa sổ: có số, bấm để sổ danh sách.
        Repeater {
            model: root.shownApps
            delegate: PlasmaCore.ToolTipArea {
                id: chip
                mainText: modelData.name
                subText: many ? modelData.wins.length + " cửa sổ" : modelData.wins[0].title
                active: !winList.visible
                required property var modelData
                readonly property bool many: modelData.wins.length > 1
                Layout.preferredWidth: 22 + (many ? count.implicitWidth + 3 : 0)
                Layout.fillHeight: true
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 1; anchors.bottomMargin: 1
                    radius: 5
                    color: root.chu
                    opacity: chip.modelData.active ? 0.22 : chipArea.containsMouse ? 0.14 : 0
                }
                Kirigami.Icon {
                    id: chipIcon
                    x: 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    source: chip.modelData.icon
                }
                Text {
                    id: count
                    visible: chip.many
                    anchors.left: chipIcon.right; anchors.leftMargin: 3
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.wins.length
                    color: root.chu
                    font.pixelSize: 11; font.weight: Font.DemiBold
                }
                MouseArea {
                    id: chipArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (ev) => chip.many || ev.button === Qt.RightButton
                        ? root.openList(chip.modelData.appId, chip) : root.activate(chip.modelData.wins[0])
                }
                Rectangle {
                    visible: !chip.many && (chipArea.containsMouse || xArea.containsMouse)
                    anchors.right: parent.right; anchors.top: parent.top
                    width: 12; height: 12; radius: 6
                    color: xArea.containsMouse ? "#e5484d" : "#3a3a3a"
                    Text { anchors.centerIn: parent; text: "✕"; color: "#ffffff"; font.pixelSize: 8; font.bold: true }
                    MouseArea { id: xArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.closeWin(chip.modelData.wins[0]) }
                }
            }
        }
        Text {
            id: more
            visible: root.moreApps.length > 0
            text: "+" + root.moreApps.length
            color: root.chu
            opacity: moreArea.containsMouse ? 1 : 0.7
            font.pixelSize: 11; font.weight: Font.DemiBold
            MouseArea { id: moreArea; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: root.openList("+", more) }
        }
    }
}
