import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Chọn model + mức suy nghĩ cho một trợ lý (dùng ở Cài đặt và Agent Flow).
// provider: đối tượng nguồn từ cầu nối (models, model_info, efforts).
ColumnLayout {
    id: mp
    property var provider: null
    property string model: ""
    property string effort: ""
    signal modelPicked(string model)
    signal effortPicked(string effort)

    readonly property var infos: {
        if (!provider) return []
        if (provider.model_info && provider.model_info.length) return provider.model_info
        return (provider.models || []).map(m => ({ id: m, name: m, desc: "", tag: "", note: "" }))
    }
    readonly property bool customModel: model !== "" && !infos.some(i => i.id === model)
    readonly property var efforts: (provider && provider.efforts) || []
    readonly property var effortInfo: ({
        "": ["Tự động", "Để trợ lý tự quyết"],
        low: ["Nhanh", "Trả lời ngay, ít suy nghĩ"],
        medium: ["Vừa", "Cân bằng"],
        high: ["Kỹ", "Suy nghĩ kỹ trước khi trả lời"],
        xhigh: ["Rất kỹ", "Cho việc khó"],
        max: ["Tối đa", "Chậm nhất, kỹ nhất"]
    })

    spacing: 8

    Label { text: "Model"; color: win.cMuted; font.pixelSize: 12 }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: [{ id: "", name: "Mặc định", tag: "",
                      note: "", desc: "Trợ lý tự chọn model theo gói của anh." + (mp.provider && mp.provider.default_name ? " Hiện là " + mp.provider.default_name + "." : "") }].concat(mp.infos)
            ModelCard {
                required property var modelData
                info: modelData
                on: mp.model === modelData.id
                onClicked: mp.modelPicked(modelData.id)
            }
        }
        ModelCard {
            info: ({ id: "", name: "Model khác…", desc: mp.customModel ? "Đang dùng: " + mp.model : "Gõ tên model (vd: claude-opus-5-6)", tag: "", note: "" })
            on: mp.customModel || otherField.visible
            onClicked: { otherField.visible = true; otherField.text = mp.customModel ? mp.model : ""; otherField.forceActiveFocus() }
        }
    }
    RowLayout {
        visible: otherField.visible
        spacing: 8
        PField { id: otherField; visible: false; Layout.preferredWidth: 300; placeholderText: "Tên model"
                 onAccepted: okBtn.clicked() }
        PButton { id: okBtn; text: "Dùng model này"; primary: true; visible: otherField.visible
                  onClicked: { const m = otherField.text.trim(); otherField.visible = false; if (m) mp.modelPicked(m) } }
        PButton { text: "Hủy"; visible: otherField.visible; onClicked: otherField.visible = false }
    }

    Label { visible: mp.efforts.length > 0; text: "Mức suy nghĩ"; color: win.cMuted; font.pixelSize: 12; Layout.topMargin: 4 }
    Row {
        visible: mp.efforts.length > 0
        spacing: 0
        Repeater {
            model: [""].concat(mp.efforts)
            Rectangle {
                required property string modelData
                required property int index
                readonly property bool on: mp.effort === modelData
                width: el.implicitWidth + 26; height: 30
                radius: 0
                color: on ? win.cText : (ea.containsMouse ? win.cHover : "transparent")
                border.color: on ? win.cText : win.cBorder
                Label { id: el; anchors.centerIn: parent; text: (mp.effortInfo[modelData] || [modelData])[0]
                        font.pixelSize: 12; color: parent.on ? win.cBg : win.cText }
                MouseArea { id: ea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: mp.effortPicked(modelData)
                            ToolTip.visible: containsMouse; ToolTip.delay: 400; ToolTip.text: (mp.effortInfo[modelData] || ["", ""])[1] }
            }
        }
    }
    Label {
        visible: mp.efforts.length > 0
        text: (mp.effortInfo[mp.effort] || ["", ""])[1] + (mp.effort === "max" || mp.effort === "xhigh" ? " · tốn lượt dùng hơn" : "")
        color: "#6a6a6a"; font.pixelSize: 11
    }

    component ModelCard: Rectangle {
        id: c
        property var info
        property bool on: false
        signal clicked()
        width: 186; height: 92; radius: 10
        color: on ? "#2e2e2e" : (ca.containsMouse ? win.cHover : "transparent")
        border.color: on ? win.cText : win.cBorder
        border.width: on ? 1.5 : 1
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 10; spacing: 3
            RowLayout {
                spacing: 6
                Layout.fillWidth: true
                Label { text: (c.on ? "● " : "○ ") + c.info.name; color: win.cText; font.pixelSize: 13; font.bold: true
                        elide: Text.ElideRight; Layout.fillWidth: true }
                Rectangle {
                    visible: c.info.tag.length > 0
                    implicitWidth: tl.implicitWidth + 10; implicitHeight: 17; radius: 8; color: "transparent"; border.color: win.cBorder
                    Label { id: tl; anchors.centerIn: parent; text: c.info.tag; font.pixelSize: 10; color: win.cMuted }
                }
            }
            Label { text: c.info.note ? "! " + c.info.note : c.info.desc; color: c.info.note ? win.cText : win.cMuted
                    font.pixelSize: 11; wrapMode: Text.Wrap; maximumLineCount: 3
                    elide: Text.ElideRight; Layout.fillWidth: true; Layout.fillHeight: true }
        }
        MouseArea { id: ca; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
    }
}
