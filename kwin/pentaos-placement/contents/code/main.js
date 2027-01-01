// Wayland không cho app tự đặt vị trí cửa sổ, nên các khung phụ của PentaKuru
// bị KWin đặt lung tung. Script này gắn chúng vào khối 3D (class Penteye),
// theo đúng bố cục PentaKuru định sẵn (src/panels.rs), và đi theo khi kéo khối.
var GAP = 6;

// Cửa sổ khối (Penteye) cố định tỉ lệ 160x190; khối 12 mặt vẽ quanh tâm (80,70),
// tầm với tối đa ≈ 1.82 * 24 * size (size = "Kích thước khối 3D", 0.55..1.08).
// Hàng icon dock (nếu có) bám ngay dưới khối (xem modelBox). Cầu nối PentaAI ghi size/số icon vào
// kwinrc [Script-pentaos-placement] rồi reconfigure.
function modelBox(p) {
    var g = p.frameGeometry;
    var unit = Math.min(g.width / 160, g.height / 190);
    var size = Number(readConfig("ModelSize", 0.55)) || 0.55;
    var icons = Number(readConfig("DockIcons", 0)) || 0;
    var reach = 1.82 * 24 * size + 5;               // + 5 cho viền sáng (src/layout.rs)
    var oy = g.y + g.height / 2 - 95 * unit;        // gốc layout (căn giữa cửa sổ)
    // Hàng icon nằm ngay dưới khối: tâm = min(155, 70 + reach + 6 + 18), cao 36
    var bar = Math.min(155, 70 + reach + 6 + 18);
    return {
        top: Math.round(oy + (70 - reach) * unit),
        bottom: Math.round(icons > 0 ? oy + (bar + 18) * unit : oy + (70 + reach) * unit)
    };
}
var BELOW = ["PentaKuru · Tìm kiếm", "PentaKuru · AI", "PentaKuru · Tìm tài liệu"];   // dưới khối
var ABOVE = ["PentaKuru · Trả lời AI"];                                              // trên khối
// Trình phát nhạc nằm ở góc màn hình như bản gốc (src/panels.rs: cách phải 20, cách dưới 56),
// neo theo góc dưới-phải nên khi mở danh sách bài nó nở lên trên. Kéo đi chỗ khác thì nhớ chỗ mới.
// Màn hình nhỏ (video PiP) và khung Music/Clip xếp ngay trên đĩa/Mini Music, cùng mép phải.
var CORNER = ["PentaKuru · Mini Music"];
var corner = { right: 20, bottom: 56 };
var STACK_GAP = 8;
var freed = {};          // khung web người dùng đã tự kéo đi chỗ khác -> để yên
function isWeb(w) {
    var c = w.caption;
    return c == "PentaKuru · Music" || c == "PentaKuru · Clip" || c == "PentaKuru · Clip PiP"
        || c.indexOf("PentaKuru · Video · ") == 0;
}
function webRank(w) { return w.caption == "PentaKuru · Music" || w.caption == "PentaKuru · Clip" ? 1 : 0; }

function penteye() {
    var ws = workspace.windowList();
    for (var i = 0; i < ws.length; i++)
        if (ws[i].resourceClass == "Penteye") return ws[i];
    return null;
}
function role(w) {
    if (!w || w.resourceClass != "pentakuru") return "";
    if (BELOW.indexOf(w.caption) >= 0) return "below";
    if (ABOVE.indexOf(w.caption) >= 0) return "above";
    if (CORNER.indexOf(w.caption) >= 0) return "corner";
    if (isWeb(w)) return "web";
    return "";
}

// Xếp tất cả khung cùng lúc: dưới khối thì chồng lần lượt; khung "trên" mà
// không đủ chỗ phía trên (khối sát mép) thì xếp tiếp vào cuối chồng dưới.
function layout() {
    var p = penteye();
    if (!p) return;
    var pg = p.frameGeometry;
    var area = workspace.clientArea(KWin.FullScreenArea, p.output, workspace.currentDesktop);
    var ws = workspace.windowList(), below = [], above = [];
    for (var i = 0; i < ws.length; i++) {
        var r = role(ws[i]);
        if (!r || r == "corner" || r == "web" || ws[i].minimized) continue;
        (r == "below" ? below : above).push(ws[i]);
    }
    below.sort(function (a, b) { return BELOW.indexOf(a.caption) - BELOW.indexOf(b.caption); });

    var box = modelBox(p);
    var up = box.top - GAP, down = box.bottom + GAP;
    for (var j = 0; j < above.length; j++) {
        var h = above[j].frameGeometry.height;
        if (up - h >= area.y + 8) { put(above[j], up - h, pg, area); up -= h + GAP; }
        else below.push(above[j]);
    }
    for (var k = 0; k < below.length; k++) {
        put(below[k], down, pg, area);
        down += below[k].frameGeometry.height + GAP;
    }
}

function put(w, y, pg, area) {
    var g = w.frameGeometry;
    var x = pg.x + pg.width / 2 - g.width / 2;
    x = Math.round(Math.max(area.x + 12, Math.min(x, area.x + area.width - g.width - 12)));
    y = Math.round(Math.min(y, area.y + area.height - g.height - 8));
    if (Math.abs(g.x - x) > 1 || Math.abs(g.y - y) > 1)
        w.frameGeometry = { x: x, y: y, width: g.width, height: g.height };
}

function screenOf(w) {
    var p = penteye();
    return workspace.clientArea(KWin.FullScreenArea, p ? p.output : w.output, workspace.currentDesktop);
}
function putAt(w, x, y, area) {
    var g = w.frameGeometry;
    x = Math.round(Math.max(area.x + 8, x));
    y = Math.round(Math.max(area.y + 8, y));
    if (Math.abs(g.x - x) > 1 || Math.abs(g.y - y) > 1)
        w.frameGeometry = { x: x, y: y, width: g.width, height: g.height };
}
// Xếp chồng ở góc: Mini Music (đĩa) dưới cùng, rồi màn hình nhỏ, rồi khung Music/Clip.
function layoutCorner() {
    var ws = workspace.windowList(), mini = null, web = [];
    for (var i = 0; i < ws.length; i++) {
        var w = ws[i], r = role(w);
        if (w.minimized || w.move || w.resize) continue;
        if (r == "corner") mini = w;
        else if (r == "web" && !freed[w.internalId]) web.push(w);
    }
    web.sort(function (a, b) { return webRank(a) - webRank(b); });
    var ref = mini || web[0];
    if (!ref) return;
    var area = screenOf(ref);
    var right = area.x + area.width - corner.right, bottom = area.y + area.height - corner.bottom;
    var stack = (mini ? [mini] : []).concat(web);
    for (var k = 0; k < stack.length; k++) {
        var g = stack[k].frameGeometry;
        putAt(stack[k], right - g.width, bottom - g.height, area);
        bottom -= g.height + STACK_GAP;
    }
}
function placeCorner(w) { layoutCorner(); }
function rememberCorner(w) {
    var area = screenOf(w), g = w.frameGeometry;
    corner.right = Math.max(0, area.x + area.width - (g.x + g.width));
    corner.bottom = Math.max(0, area.y + area.height - (g.y + g.height));
}

// Nhớ vị trí khối 3D qua các lần mở máy. Luật KWin "Remember" chỉ ghi khi cửa sổ đóng
// đàng hoàng (tắt máy thì không) nên tự lưu: thả chuột -> ghi tỉ lệ vị trí trong vùng trống
// (0 = sát trái/trên, 1 = sát phải/dưới) vào kwinrc qua plasmashell (script KWin không ghi config được).
// mặc định phải là chuỗi: mặc định số nguyên làm KConfig ép "1.0000" về int -> hỏng
function cfgNum(k) { var v = String(readConfig(k, "")); return v === "" ? -1 : Number(v); }
var modelPos = { fx: cfgNum("ModelFX"), fy: cfgNum("ModelFY") };
var modelSize = { w: 0, h: 0 };
function clamp01(v) { return Math.max(0, Math.min(1, v)); }
function saveModelPos(p) {
    var a = screenOf(p), g = p.frameGeometry;
    var fw = a.width - g.width, fh = a.height - g.height;
    modelPos.fx = fw > 0 ? clamp01((g.x - a.x) / fw) : 0;
    modelPos.fy = fh > 0 ? clamp01((g.y - a.y) / fh) : 0;
    var js = "var c = ConfigFile('kwinrc','Script-pentaos-placement');"
        + "c.writeEntry('ModelFX','" + modelPos.fx.toFixed(4) + "');"
        + "c.writeEntry('ModelFY','" + modelPos.fy.toFixed(4) + "');";
    callDBus("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript", js);
}
function restoreModelPos(p) {
    if (!(modelPos.fx >= 0 && modelPos.fy >= 0)) return;
    var a = screenOf(p), g = p.frameGeometry;
    var x = Math.round(a.x + modelPos.fx * Math.max(0, a.width - g.width));
    var y = Math.round(a.y + modelPos.fy * Math.max(0, a.height - g.height));
    if (x != g.x || y != g.y) p.frameGeometry = { x: x, y: y, width: g.width, height: g.height };
}

function place(w) {
    var r = role(w);
    if (r == "corner" || r == "web") layoutCorner();
    else if (r) layout();
}
function placeAll() { layout(); }

function watch(w) {
    if (w.resourceClass == "Penteye") {
        modelSize = { w: w.frameGeometry.width, h: w.frameGeometry.height };
        restoreModelPos(w);
        w.frameGeometryChanged.connect(function () {
            var g = w.frameGeometry;
            if (!w.move && (g.width != modelSize.w || g.height != modelSize.h)) {
                modelSize = { w: g.width, h: g.height };
                restoreModelPos(w);                     // đổi cỡ khối -> vẫn giữ góc đã chọn
            }
            placeAll();                                 // kéo khối -> khung đi theo
        });
        w.interactiveMoveResizeFinished.connect(function () { saveModelPos(w); });
        placeAll();
    } else if (w.resourceClass == "pentakuru") {
        place(w);
        w.captionChanged.connect(function () { place(w); });
        w.frameGeometryChanged.connect(function () { place(w); });   // khung đổi cỡ (thêm kết quả...)
        w.minimizedChanged.connect(placeAll);
        w.interactiveMoveResizeFinished.connect(function () {
            var r = role(w);
            if (r == "corner") { rememberCorner(w); layoutCorner(); }
            else if (r == "web") freed[w.internalId] = true;    // tự kéo -> không xếp lại nữa
        });
    }
}

workspace.windowAdded.connect(watch);
options.configChanged.connect(function () { placeAll(); });   // đổi kích thước khối
workspace.windowRemoved.connect(function (w) {
    if (w && freed[w.internalId]) delete freed[w.internalId];
    placeAll();
    layoutCorner();
});
var all = workspace.windowList();
for (var i = 0; i < all.length; i++) watch(all[i]);
