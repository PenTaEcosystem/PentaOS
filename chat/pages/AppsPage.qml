// Ứng dụng: lưới app thường của máy. PentaApp (win.page = "pentaapps"): chỉ app Penta + lối vào Penta Store
// + mục Hệ thống: bật/tắt máy chủ chạy nền cài từ Frappe Store / Penta Store (bin/penta_systems.py).
// Gõ để lọc, bấm để mở (khung PentaAI tự đóng).
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ".."
import "../Api.js" as Api

Item {
    id: page
    property var apps: []
    readonly property bool penta: win.page === "pentaapps"
    readonly property var mine: apps.filter(a => !!a.penta === page.penta && !(page.penta && a.id === "penta-store"))
    readonly property var shown: {
        const q = field.text.trim().toLowerCase()
        return q ? mine.filter(a => (a.name + " " + a.comment + " " + a.id).toLowerCase().indexOf(q) >= 0) : mine
    }
    Connections { target: win; function onPageChanged() { field.text = "" } }
    property var systems: []
    property string note: ""
    readonly property bool busy: systems.some(s => s.state === "starting" || s.state === "stopping")
    readonly property var stores: ["Frappe Store", "Penta Store"]
    // d.wait: máy chủ của app đang tắt, cầu nối bật lên rồi tự mở app trong trình duyệt
    function launch(a) {
        note = ""
        Api.post("/launch", { id: a.id }, function (st, d) {
            if (d && d.ok === false) page.note = d.error || "Không mở được " + a.name
            else if (d && d.wait) { page.note = "Đang bật máy chủ, xong sẽ tự mở " + a.name; page.loadSystems() }
            else win.hideWin()
        })
    }
    function loadSystems() {
        Api.get("/systems", function (st, d) { if (d && d.systems) page.systems = d.systems })
    }
    function power(s, op) {
        note = ""
        Api.post("/systems", { id: s.id, op: op }, function (st, d) {
            if (!d || !d.ok) page.note = (d && d.error) || "Không gọi được cầu nối"
            page.loadSystems()
        })
    }
    function stateText(s) {
        const t = { on: "Đang chạy", off: "Đang tắt", starting: "Đang bật…", stopping: "Đang tắt…", partial: "Chạy dở" }[s.state]
        return s.ram > 0 ? t + "  ·  " + (s.ram / 1073741824).toFixed(1).replace(".", ",") + " GB RAM" : t
    }
    onBusyChanged: if (!busy) note = ""
    Timer { interval: page.busy ? 2000 : 6000; repeat: true; triggeredOnStart: true; running: page.penta && win.visible; onTriggered: page.loadSystems() }

    Component.onCompleted: {
        field.forceActiveFocus()
        Api.get("/apps", function (st, d) { page.apps = (d && d.apps) ? d.apps : [] })
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 16
        Label { text: page.penta ? "PentaApp" : "Ứng dụng"; color: win.cText; font.pixelSize: 30; font.family: win.serif }
        Label {
            text: page.penta ? "App của hệ sinh thái PentaOS. Cài thêm trong Penta Store, Frappe Store, Craft Store."
                             : "App thường của máy tính. App của PentaOS nằm ở mục PentaApp."
            color: win.cMuted; font.pixelSize: 13
        }
        // Lối vào Penta Store (chỉ ở PentaApp)
        Rectangle {
            visible: page.penta
            Layout.fillWidth: true
            Layout.maximumWidth: 760
            implicitHeight: 72
            radius: 14
            color: storeArea.containsMouse ? win.cHover : win.cField
            border.color: win.cBorder
            Image {
                id: storeLogo
                anchors.left: parent.left; anchors.leftMargin: 16; anchors.verticalCenter: parent.verticalCenter
                source: "../logos/pentastore.svg"; sourceSize: Qt.size(36, 36); width: 36; height: 36
            }
            Column {
                anchors.left: storeLogo.right; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label { text: "Penta Store"; color: win.cText; font.pixelSize: 15; font.bold: true }
                Label { text: "Kho app, agent và mô hình AI của PentaOS"; color: win.cMuted; font.pixelSize: 12 }
            }
            Label { anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                    text: "Mở ›"; color: win.cText; font.pixelSize: 13 }
            MouseArea { id: storeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: page.launch({ id: "penta-store" }) }
        }
        // Hệ thống chạy nền, chia theo kho đã cài nó
        ColumnLayout {
            visible: page.penta
            Layout.fillWidth: true
            Layout.maximumWidth: 760
            spacing: 6
            Label { text: "Hệ thống"; color: win.cText; font.pixelSize: 15; font.bold: true }
            Repeater {
                model: page.stores
                delegate: ColumnLayout {
                    id: group
                    required property string modelData
                    readonly property var list: page.systems.filter(s => s.store === modelData)
                    Layout.fillWidth: true
                    spacing: 6
                    RowLayout {
                        Layout.topMargin: 4
                        Label { text: group.modelData; color: win.cMuted; font.pixelSize: 12 }
                        Label { visible: group.list.length === 0; text: "·  chưa cài hệ thống nào"; color: win.cMuted; opacity: 0.7; font.pixelSize: 12 }
                    }
                    Repeater {
                        model: group.list
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool working: modelData.state === "starting" || modelData.state === "stopping"
                            Layout.fillWidth: true
                            implicitHeight: 60
                            radius: 14
                            color: win.cField
                            border.color: win.cBorder
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16; anchors.rightMargin: 16
                                spacing: 14
                                Kirigami.Icon { source: row.modelData.icon; Layout.preferredWidth: 32; Layout.preferredHeight: 32 }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Label { text: row.modelData.name; color: win.cText; font.pixelSize: 14; Layout.fillWidth: true; elide: Text.ElideRight }
                                    Label { text: row.modelData.error || row.modelData.apps.join(", "); color: row.modelData.error ? "#e08080" : win.cMuted
                                            font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                                Label { text: page.stateText(row.modelData); color: row.modelData.state === "on" ? win.cText : win.cMuted; font.pixelSize: 12 }
                                PButton { objectName: "offRest"; visible: row.modelData.state === "partial"; text: "Tắt hẳn"; implicitHeight: 28
                                          onClicked: page.power(row.modelData, "stop") }
                                Rectangle {     // công tắc
                                    objectName: "power"
                                    readonly property bool on: row.modelData.state === "on" || row.modelData.state === "starting"
                                    Layout.preferredWidth: 42; Layout.preferredHeight: 24
                                    radius: 12
                                    opacity: row.working ? 0.5 : 1
                                    color: on ? win.cText : win.cHover
                                    border.color: on ? win.cText : "#5a5a5a"
                                    Rectangle {
                                        width: 16; height: 16; radius: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: parent.on ? 22 : 4
                                        color: parent.on ? win.cBg : win.cMuted
                                        Behavior on x { NumberAnimation { duration: 120 } }
                                    }
                                    MouseArea { anchors.fill: parent; enabled: !row.working; cursorShape: Qt.PointingHandCursor
                                                onClicked: page.power(row.modelData, parent.on ? "stop" : "start") }
                                }
                            }
                        }
                    }
                }
            }
            Label { visible: page.note.length > 0; text: page.note; color: win.cMuted; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
        }
        PField {
            id: field
            Layout.fillWidth: true
            Layout.maximumWidth: 760
            placeholderText: page.penta ? "Gõ tên app Penta…" : "Gõ tên ứng dụng… (Enter để mở ứng dụng đầu tiên)"
            onAccepted: if (page.shown.length) page.launch(page.shown[0])
        }
        GridView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: 132; cellHeight: 120
            model: page.shown
            delegate: Item {
                required property var modelData
                width: 132; height: 120
                Rectangle {
                    anchors.fill: parent; anchors.margins: 4; radius: 12
                    color: am.containsMouse ? win.cHover : "transparent"
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        spacing: 8
                        Kirigami.Icon { source: modelData.icon; Layout.preferredWidth: 48; Layout.preferredHeight: 48; Layout.alignment: Qt.AlignHCenter }
                        Label { text: modelData.name; color: win.cText; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.launch(modelData)
                                ToolTip.visible: containsMouse && modelData.comment.length > 0; ToolTip.text: modelData.comment; ToolTip.delay: 600 }
                }
            }
        }
    }
}
