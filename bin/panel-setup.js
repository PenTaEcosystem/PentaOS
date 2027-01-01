// PentaOS: thanh mảnh trên cùng (logo PentaAI | khay + đồng hồ),
// dock dưới kiểu macOS chỉ chứa app. Chạy lại vẫn an toàn.
var DOCK_WIDGET = "org.pentaos.dock";
var dock = null, top = null;
var ps = panels();
for (var i = 0; i < ps.length; i++) {
    if (ps[i].location == "top") top = ps[i];
    else if (ps[i].location == "bottom") dock = ps[i];
}

// ---- Dock: chỉ app ----
var tasks = null;
var ws = dock.widgets();
for (var i = 0; i < ws.length; i++) {
    if (ws[i].type == DOCK_WIDGET && !tasks) tasks = ws[i];
    else ws[i].remove();
}
if (!tasks) {
    tasks = dock.addWidget(DOCK_WIDGET);
    tasks.currentConfigGroup = ["General"];
    tasks.writeConfig("mode", "both");          // trang đầu: app dùng nhiều; lăn chuột: các ô tự chọn
}
dock.height = 56;
dock.lengthMode = "fit";
dock.alignment = "center";
dock.floating = true;
dock.hiding = "autohide";          // đưa chuột xuống mép dưới thì hiện

// ---- Thanh trên: logo bên trái, khay + đồng hồ bên phải ----
if (!top) {
    top = new Panel("org.kde.panel");
    top.location = "top";
}
var logo = null, spacer = null, tray = null, clock = null;
ws = top.widgets();
for (var i = 0; i < ws.length; i++) {
    var t = ws[i].type;
    if (t == "org.pentaos.pentaai" && !logo) logo = ws[i];
    else if (t == "org.kde.plasma.panelspacer" && !spacer) spacer = ws[i];
    else if (t == "org.kde.plasma.systemtray" && !tray) tray = ws[i];
    else if (t == "org.kde.plasma.digitalclock" && !clock) clock = ws[i];
    else ws[i].remove();          // bỏ icon bàn phím (kimpanel) và thừa
}
if (!logo) logo = top.addWidget("org.pentaos.pentaai");
if (!spacer) spacer = top.addWidget("org.kde.plasma.panelspacer");
if (!tray) tray = top.addWidget("org.kde.plasma.systemtray");
if (!clock) clock = top.addWidget("org.kde.plasma.digitalclock");
top.currentConfigGroup = ["General"];
top.writeConfig("AppletOrder", [logo.id, spacer.id, tray.id, clock.id].join(";"));
top.currentConfigGroup = [];
top.height = 24;
top.floating = false;
print("ok");
