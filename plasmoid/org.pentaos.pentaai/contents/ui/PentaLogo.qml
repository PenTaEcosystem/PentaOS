// Logo PentaAI: ngũ giác có tâm, chia 5 tam giác.
// Mỗi nhịp xoay 72°, một tam giác bung ra rồi thu về.
import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property bool running: true
    property bool busy: false          // AI đang trả lời -> quay nhanh hơn
    property color fill: "#111111"
    property color line: "#f2f2f2"
    property color accent: "#f2f2f2"   // màu tam giác đang bung
    property int active: 0
    property real pop: 0

    implicitWidth: 48
    implicitHeight: 48

    readonly property real s: Math.min(width, height)
    readonly property real r: s * 0.40
    readonly property real stroke: Math.max(1, s * 0.035)
    readonly property int stepMs: busy ? 650 : 1600

    function vx(k) { return Math.cos((-90 + 72 * k) * Math.PI / 180) * r }
    function vy(k) { return Math.sin((-90 + 72 * k) * Math.PI / 180) * r }

    Item {
        id: spinner
        anchors.centerIn: parent
        width: root.s
        height: root.s
        rotation: 0
        Behavior on rotation {
            NumberAnimation { duration: root.busy ? 420 : 700; easing.type: Easing.InOutCubic }
        }

        Repeater {
            model: 5
            Shape {
                id: tri
                required property int index
                readonly property bool isActive: index === root.active
                readonly property real dir: (-90 + 72 * index + 36) * Math.PI / 180
                readonly property real out: isActive ? root.pop * root.s * 0.09 : 0
                x: Math.cos(dir) * out
                y: Math.sin(dir) * out
                width: root.s
                height: root.s
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: root.line
                    strokeWidth: root.stroke
                    joinStyle: ShapePath.RoundJoin
                    fillColor: tri.isActive && root.pop > 0.05
                               ? Qt.tint(root.fill, Qt.rgba(root.accent.r, root.accent.g, root.accent.b, root.pop))
                               : root.fill
                    startX: root.s / 2
                    startY: root.s / 2
                    PathLine { x: root.s / 2 + root.vx(tri.index);     y: root.s / 2 + root.vy(tri.index) }
                    PathLine { x: root.s / 2 + root.vx(tri.index + 1); y: root.s / 2 + root.vy(tri.index + 1) }
                    PathLine { x: root.s / 2;                          y: root.s / 2 }
                }
            }
        }
    }

    // Tâm: hình tròn ở giữa ngũ giác
    Rectangle {
        anchors.centerIn: parent
        width: root.s * 0.2
        height: width
        radius: width / 2
        color: root.fill.a > 0 ? root.fill : "#202326"   // rỗng: chỉ có viền
        border.color: root.line
        border.width: root.stroke
    }

    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: root; property: "pop"; to: 1; duration: root.busy ? 160 : 260; easing.type: Easing.OutBack }
        PauseAnimation { duration: root.busy ? 60 : 180 }
        NumberAnimation { target: root; property: "pop"; to: 0; duration: root.busy ? 200 : 340; easing.type: Easing.InOutQuad }
    }

    Timer {
        interval: root.stepMs
        running: root.running && root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.active = (root.active + 1) % 5
            spinner.rotation += 72
            popAnim.restart()
        }
    }
}
