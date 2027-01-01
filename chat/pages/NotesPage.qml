// Ghi chú: dùng chung thư mục "Penteye Notes" với PentaKuru.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../Api.js" as Api

Item {
    id: page
    property var notes: []
    property string folder: "Chung"
    property string noteId: ""           // rỗng = ghi chú mới
    property string status: ""
    property string rev: ""              // bản trên đĩa đang sửa; nơi khác sửa sau bản này thì cầu nối giữ cả hai
    property string clean: ""            // chữ lúc mở hoặc vừa lưu

    function reload(selectFolder, selectId) {
        Api.get("/notes", function (st, d) {
            page.notes = (d && d.notes) ? d.notes : []
            if (st !== 200) page.status = "Chưa kết nối được cầu nối PentaAI."
            if (selectId !== undefined) select(selectFolder, selectId)
        })
    }
    function select(f, id) {
        const n = notes.find(x => x.folder === f && x.id === id)
        folder = n ? n.folder : "Chung"
        noteId = n ? n.id : ""
        rev = n ? (n.rev || "") : ""
        clean = n ? n.body : ""
        editor.text = clean
        status = ""
        editor.forceActiveFocus()
    }
    function save() {
        const sent = editor.text
        Api.post("/notes", { folder: folder, id: noteId, body: sent, rev: rev }, function (st, d) {
            if (st === 200 && d && d.ok) {
                page.noteId = d.id; page.folder = d.folder; page.rev = d.rev || ""; page.clean = sent
                page.status = d.kept ? "Đã lưu. Bản sửa từ nơi khác được giữ riêng" : "Đã lưu"
                page.reload()
            }
            else page.status = "Lưu không được"
        })
    }
    Component.onCompleted: reload(win.noteFolder, win.noteId)
    // Ghi chú viết ở PentaKuru hoặc điện thoại tự hiện; chữ đang gõ dở thì không đụng tới.
    Timer {
        interval: 4000; repeat: true
        running: page.visible && win.visible
        onTriggered: Api.get("/notes", function (st, d) {
            if (st !== 200 || !d || !d.notes) return
            if (JSON.stringify(d.notes.map(n => n.folder + n.id + n.rev)) === JSON.stringify(page.notes.map(n => n.folder + n.id + n.rev))) return
            page.notes = d.notes
            const n = d.notes.find(x => x.folder === page.folder && x.id === page.noteId)
            if (n && n.rev !== page.rev && editor.text === page.clean) { page.rev = n.rev; page.clean = n.body; editor.text = n.body }
        })
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 24

        ColumnLayout {
            Layout.preferredWidth: 300
            Layout.fillHeight: true
            spacing: 10
            Label { text: "Ghi chú"; color: win.cText; font.pixelSize: 30; font.family: win.serif }
            PButton { text: "＋ Ghi chú mới"; primary: true; onClicked: page.select("", "") }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: page.notes
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 52; radius: 10
                    color: (modelData.id === page.noteId) ? "#222222" : (nm.containsMouse ? win.cHover : "transparent")
                    Column {
                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 12
                        width: parent.width - 24
                        Label { text: modelData.title; color: win.cText; font.pixelSize: 14; elide: Text.ElideRight; width: parent.width }
                        Label { text: modelData.folder + " · " + new Date(modelData.mtime * 1000).toLocaleString(Qt.locale("vi_VN"), "dd/MM HH:mm"); color: "#6a6a6a"; font.pixelSize: 11 }
                    }
                    MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.select(modelData.folder, modelData.id) }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label { text: page.noteId ? page.folder : "Ghi chú mới (lưu vào Chung)"; color: win.cMuted; font.pixelSize: 13; Layout.fillWidth: true }
                Label { text: page.status; color: win.cMuted; font.pixelSize: 12 }
                PButton { text: "Hỏi PentaAI"; enabled: editor.text.trim().length > 0
                          onClicked: { win.newChat(""); win.setInput("Dựa vào ghi chú sau, giúp anh:\n\n" + editor.text.trim() + "\n\n") } }
                PButton {
                    property bool armed: false
                    visible: page.noteId.length > 0
                    text: armed ? "Bấm lần nữa để xóa" : "Xóa"
                    danger: true
                    onClicked: {
                        if (!armed) { armed = true; return }
                        armed = false
                        Api.post("/notes/delete", { folder: page.folder, id: page.noteId }, function () { page.select("", ""); page.reload() })
                    }
                }
                PButton { text: "Lưu  (Ctrl+S)"; primary: true; onClicked: page.save() }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: win.cField
                border.color: editor.activeFocus ? "#5a5a5a" : win.cBorder
                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 14
                    TextArea {
                        id: editor
                        placeholderText: "Viết ghi chú… (dòng đầu là tiêu đề)"
                        placeholderTextColor: "#7a7a7a"
                        color: win.cText
                        font.pixelSize: 15
                        wrapMode: TextArea.Wrap
                        background: null
                        selectByMouse: true
                    }
                }
            }
        }
    }
    Shortcut { sequences: ["Ctrl+S"]; onActivated: page.save() }
}
