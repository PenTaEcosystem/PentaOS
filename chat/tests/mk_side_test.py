import sys
src = open(sys.argv[1]).read()
a = src.index("delegate: Rectangle {\n                            id: sr")
i = src.index("{", a); d = 0
for j in range(i, len(src)):
    if src[j] == "{": d += 1
    elif src[j] == "}":
        d -= 1
        if d == 0: break
deleg = src[a:j+1]
qml = '''import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtTest
import "Db.js" as Db
Item {
    id: win; width: 320; height: 240
    property color cText: "#eeeeee"; property color cMuted: "#999999"; property color cHover: "#333333"; property color cBorder: "#444444"
    property string page: "chat"; property string chatId: ""; property var wsMore: ({}); property string homePath: "/home/pentaos"
    property string chatProject: ""; property string toggled: ""; property string opened: ""
    function toggleWs(id) { toggled = id }
    function openChat(id) { opened = id }
    function newChat(p) {}
    function refreshRecents() {}
    function historyChanged() {}
    ListModel {
        id: sideModel
        ListElement { kind: "ws"; sid: "p1"; title: "pentaos-shell"; sub: "3"; project: "p1"; open: true; path: "/home/pentaos/pentaos-shell" }
        ListElement { kind: "chat"; sid: "c1"; title: "Dựa vào ghi chú sau"; sub: "3 ngày"; project: ""; open: false; path: "" }
    }
    ListView { id: side; width: 260; height: 200; model: sideModel
        DELEG
    }
    function menusOf(row) { const out = []; for (const o of row.data) if (o && o.opened !== undefined && o.popup !== undefined) out.push(o); return out }
    function dotsOf(row) { let f = null; (function walk(it) { for (const c of it.children) { if (c.text === "⋯") f = c; walk(c) } })(row); return f }
    TestCase {
        name: "SideDots"; when: windowShown
        function test_1_dots_visible_while_moving_onto_them() {
            const row = side.itemAtIndex(0)
            for (let x = 60; x <= row.width - 6; x += 4) {
                mouseMove(row, x, 16); wait(5)
                verify(dotsOf(row).visible, "dots hidden at x=" + x)
            }
        }
        function test_2_click_dots_opens_menu() {
            const row = side.itemAtIndex(0)
            const dots = dotsOf(row), p = dots.mapToItem(row, dots.width / 2, dots.height / 2)
            mouseMove(row, p.x, p.y); wait(20)
            mouseClick(row, p.x, p.y); wait(150)
            verify(menusOf(row).some(m => m.opened), "ws menu opened")
            compare(win.toggled, "", "dots click does not toggle")
            menusOf(row).forEach(m => m.close()); wait(100)
        }
        function test_3_click_row_toggles() { const row = side.itemAtIndex(0); mouseClick(row, 60, 16); wait(30); compare(win.toggled, "p1") }
    }
}
'''.replace("DELEG", deleg)
open(sys.argv[2], "w").write(qml)
