import QtQuick

Rectangle {
    id: root
    color: "#050507"
    property int stage

    Item {
        id: content
        anchors.centerIn: parent
        width: 160; height: 220
        opacity: 0
        Component.onCompleted: fadeIn.start()
        NumberAnimation on opacity { id: fadeIn; running: false; to: 1; duration: 600; easing.type: Easing.OutQuad }

        Image {
            id: logo
            anchors.horizontalCenter: parent.horizontalCenter
            width: 140; height: 140
            sourceSize: Qt.size(280, 280)
            source: "images/logo.svg"
            SequentialAnimation on scale {
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 1.06; duration: 1100; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.06; to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
            }
        }

        Text {
            id: name
            anchors.top: logo.bottom; anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            text: "PentaOS"
            color: "#f2f2f2"
            font.pixelSize: 22; font.letterSpacing: 4; font.weight: Font.Light
        }

        Rectangle {
            anchors.top: name.bottom; anchors.topMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            width: 120; height: 2; radius: 1
            color: "#22222a"
            Rectangle {
                height: parent.height; radius: 1
                color: "#a855f7"
                width: parent.width * Math.min(1, Math.max(0.08, root.stage / 6))
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutQuad } }
            }
        }
    }
}
