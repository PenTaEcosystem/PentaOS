// Tìm kiếm: đoạn chat, ghi chú và file trên máy.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../Db.js" as Db
import "../Api.js" as Api

Item {
    id: page
    property var chats: []
    property var notes: []
    property var files: []
    property var allNotes: []
    property bool busyFiles: false

    function run() {
        const q = field.text.trim()
        if (!q.length) { chats = []; notes = []; files = []; return }
        chats = Db.searchChats(q)
        const ql = q.toLowerCase()
        notes = allNotes.filter(n => n.body.toLowerCase().indexOf(ql) >= 0).slice(0, 20)
        busyFiles = true
        Api.get("/files?q=" + encodeURIComponent(q), function (st, d) {
            page.busyFiles = false
            page.files = (d && d.files) ? d.files : []
        })
    }
    Timer { id: debounce; interval: 350; onTriggered: page.run() }
    Component.onCompleted: {
        field.forceActiveFocus()
        Api.get("/notes", function (st, d) { page.allNotes = (d && d.notes) ? d.notes : [] })
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 16

        Label { text: "Tìm kiếm"; color: win.cText; font.pixelSize: 30; font.family: win.serif }
        PField {
            id: field
            Layout.fillWidth: true
            Layout.maximumWidth: 760
            placeholderText: "Tìm trong đoạn chat, ghi chú và file trên máy…"
            onTextChanged: debounce.restart()
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth

            ColumnLayout {
                width: parent.width
                spacing: 6

                Section { title: "Đoạn chat"; count: page.chats.length }
                Repeater {
                    model: page.chats
                    Row1 {
                        required property var modelData
                        title: modelData.title
                        sub: modelData.project ? "trong dự án" : ""
                        onClicked: win.openChat(modelData.id)
                    }
                }

                Section { title: "Ghi chú"; count: page.notes.length }
                Repeater {
                    model: page.notes
                    Row1 {
                        required property var modelData
                        title: "✎  " + modelData.title
                        sub: modelData.folder
                        onClicked: win.openNote(modelData.folder, modelData.id)
                    }
                }

                Section { title: page.busyFiles ? "Tệp trên máy (đang tìm…)" : "Tệp trên máy"; count: page.files.length }
                Repeater {
                    model: page.files
                    Row1 {
                        required property var modelData
                        title: modelData.name
                        sub: modelData.dir
                        action: "Đính kèm"
                        onClicked: Api.post("/open", { path: modelData.path })
                        onActionClicked: { win.attach([modelData.path]); win.page = "chat" }
                    }
                }
            }
        }
    }

    component Section: Label {
        property string title
        property int count
        visible: field.text.trim().length > 0
        text: title + "  ·  " + count
        color: win.cMuted
        font.pixelSize: 12
        Layout.topMargin: 14
    }
    component Row1: Rectangle {
        id: r
        property string title
        property string sub
        property string action: ""
        signal clicked()
        signal actionClicked()
        Layout.fillWidth: true
        Layout.maximumWidth: 760
        height: 46; radius: 10
        color: rm.containsMouse ? win.cHover : "transparent"
        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: r.clicked() }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 8; spacing: 10
            Label { text: r.title; color: win.cText; font.pixelSize: 14; elide: Text.ElideRight; Layout.fillWidth: true }
            Label { text: r.sub; color: "#6a6a6a"; font.pixelSize: 12; elide: Text.ElideMiddle; Layout.maximumWidth: 320 }
            PButton { visible: r.action.length > 0; text: r.action; onClicked: r.actionClicked() }
        }
    }
}
