// Dự án: thư mục chứa các đoạn chat. Mỗi dự án có thư mục thật ~/PentaAI/<tên>,
// Claude Code chạy trong thư mục đó khi chat trong dự án.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../Db.js" as Db
import "../Api.js" as Api

Item {
    id: page
    property string current: ""          // id dự án đang mở, rỗng = danh sách
    property var proj: null
    property var list: []
    property var chats: []
    property string error: ""

    function reload() {
        list = Db.projects()
        proj = current ? Db.getProject(current) : null
        chats = current ? Db.chats(current) : []
    }
    onCurrentChanged: reload()
    Component.onCompleted: reload()
    Connections { target: win; function onHistoryChanged() { page.reload() } }

    function create() {
        const name = nameField.text.trim()
        if (!name.length) return
        Api.post("/project", { name: name }, function (st, d) {
            if (st !== 200 || !d || !d.path) { page.error = "Không tạo được thư mục dự án (cầu nối chưa chạy?)"; return }
            page.error = ""
            nameField.text = ""
            page.current = Db.addProject(name, d.path)
            page.reload()
        })
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 18

        // ----- danh sách dự án -----
        RowLayout {
            visible: !page.current
            Layout.fillWidth: true
            Label { text: "Dự án"; color: win.cText; font.pixelSize: 30; font.family: win.serif; Layout.fillWidth: true }
        }
        RowLayout {
            visible: !page.current
            Layout.fillWidth: true
            spacing: 10
            PField { id: nameField; Layout.preferredWidth: 360; placeholderText: "Tên dự án mới"; onAccepted: page.create() }
            PButton { text: "＋ Tạo dự án"; primary: true; onClicked: page.create() }
            Label { text: page.error; color: "#e08080"; font.pixelSize: 13 }
        }
        Label {
            visible: !page.current && page.list.length === 0
            text: "Chưa có dự án. Dự án giúp gom các đoạn chat cùng chủ đề và cho Claude Code làm việc trong một thư mục riêng."
            color: win.cMuted; font.pixelSize: 14; wrapMode: Text.Wrap; Layout.fillWidth: true
        }
        GridView {
            visible: !page.current
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: 300; cellHeight: 120
            model: page.list
            delegate: Item {
                required property var modelData
                width: 300; height: 120
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 12
                    color: pm.containsMouse ? win.cHover : win.cField
                    border.color: win.cBorder
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 4
                        Label { text: "▤  " + modelData.name; color: win.cText; font.pixelSize: 16; elide: Text.ElideRight; Layout.fillWidth: true }
                        Label { text: modelData.n + " đoạn chat"; color: win.cMuted; font.pixelSize: 13 }
                        Item { Layout.fillHeight: true }
                        Label { text: modelData.path; color: "#6a6a6a"; font.pixelSize: 11; elide: Text.ElideMiddle; Layout.fillWidth: true }
                    }
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.current = modelData.id }
                }
            }
        }

        // ----- một dự án -----
        RowLayout {
            visible: !!page.current
            Layout.fillWidth: true
            spacing: 10
            PButton { text: "←"; onClicked: page.current = "" }
            Label { text: page.proj ? page.proj.name : ""; color: win.cText; font.pixelSize: 30; font.family: win.serif; Layout.fillWidth: true; elide: Text.ElideRight }
            PButton { text: "Mở thư mục"; onClicked: Api.post("/open", { path: page.proj.path }) }
            PButton {
                property bool armed: false
                text: armed ? "Bấm lần nữa để xóa" : "Xóa dự án"
                danger: true
                onClicked: {
                    if (!armed) { armed = true; return }
                    Db.deleteProject(page.current); page.current = ""; win.historyChanged()
                }
            }
        }
        Label {
            visible: !!page.current
            text: page.proj ? "Thư mục: " + page.proj.path + "   ·   Xóa dự án sẽ giữ lại các đoạn chat và thư mục." : ""
            color: win.cMuted; font.pixelSize: 12
        }
        PButton {
            visible: !!page.current
            text: "＋ Đoạn chat mới trong dự án"; primary: true
            onClicked: win.newChat(page.current)
        }
        ListView {
            visible: !!page.current
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: page.chats
            delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                height: 48; radius: 10
                color: cm.containsMouse ? win.cHover : "transparent"
                border.color: win.cBorder
                Label { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 16; anchors.right: parent.right; anchors.rightMargin: 16
                        text: modelData.title; color: win.cText; font.pixelSize: 14; elide: Text.ElideRight }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openChat(modelData.id) }
            }
        }
    }
}
