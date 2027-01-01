// PentaAI — khung chat toàn hệ thống (mở bằng phím Windows/Meta).
// Chạy: qml6 --transparent main.qml -- <tên người dùng>
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtCore
import QtQuick.Dialogs
import org.kde.kquickcontrolsaddons as KAddons
import "../logo"
import "pages"
import "Db.js" as Db
import "Api.js" as Api

Window {
    id: win
    title: "PentaAI"
    // Phím Windows: cửa sổ ở giữa, chỉ to bằng khung chat. KHÔNG phủ toàn màn hình:
    // cửa sổ trong suốt phủ kín mà kẹt là cả màn hình không bấm chuột được.
    width: Math.min(Math.round(Screen.width * 0.88), 1500)
    height: Math.min(Math.round(Screen.height * 0.88), 940)
    visible: true
    flags: Qt.FramelessWindowHint
    color: "transparent"

    // ---- Cấu hình ----
    readonly property string apiUrl: "http://127.0.0.1:3899/api/ai/ask"   // PentaKuru
    readonly property string userName: {
        const a = Qt.application.arguments
        const i = a.indexOf("--")
        return (i >= 0 && i + 1 < a.length && a[i + 1].length) ? a[i + 1] : "bạn"
    }

    // ---- Bảng màu đơn sắc ----
    readonly property color cBg: "#1c1c1c"
    readonly property color cSide: "#151515"
    readonly property color cField: "#262626"
    readonly property color cHover: "#2b2b2b"
    readonly property color cBorder: "#3a3a3a"
    readonly property color cText: "#ececec"
    readonly property color cMuted: "#9a9a9a"
    readonly property string serif: "Noto Serif"

    // ---- Trạng thái ----
    property string page: "chat"          // chat | search | projects | notes | agents | apps | settings
    property bool waiting: false
    property string chatId: ""            // đoạn chat đang mở (rỗng = chưa lưu)
    property string chatTitle: ""
    property string chatProject: ""       // id dự án
    property string chatCwd: ""           // thư mục làm việc (thư mục dự án)
    property string chatSession: ""       // phiên Claude Code
    property string noteFolder: ""        // ghi chú cần mở ở trang Ghi chú
    property string noteId: ""
    property var providers: []            // từ cầu nối: Claude Code, AGY, CLI tự thêm
    signal historyChanged()
    property int rev: 0                   // tăng mỗi khi lịch sử/dự án đổi

    // Các lựa chọn ở nút "nguồn · model"
    readonly property var sourceOptions: {
        const out = [{ provider: "pentakuru", model: "", label: "PentaKuru" }]
        for (const p of providers) {
            if (!p.installed) continue
            const ms = (p.model_info && p.model_info.length) ? p.model_info : (p.models || []).map(m => ({ id: m, name: m }))
            if (ms.length) {
                out.push({ provider: p.id, model: "", label: p.name + " · Mặc định" })
                for (const m of ms) out.push({ provider: p.id, model: m.id, label: p.name + " · " + m.name + (m.tag ? "  (" + m.tag + ")" : "") })
            } else out.push({ provider: p.id, model: "", label: p.name })
            if (store.provider === p.id && store.model && !ms.some(m => m.id === store.model))
                out.push({ provider: p.id, model: store.model, label: p.name + " · " + store.model })
        }
        return out
    }
    // Cùng dữ liệu nhưng xếp theo hãng → dòng model → mức, cho menu nhiều tầng.
    // "Gemini 4 Neon (High)" → dòng "Gemini 4 Neon", mức "High".
    readonly property var sourceTree: {
        const out = [{ provider: "pentakuru", name: "PentaKuru", groups: [] }]
        for (const p of providers) {
            if (!p.installed) continue
            const ms = (p.model_info && p.model_info.length) ? p.model_info : (p.models || []).map(m => ({ id: m, name: m }))
            const groups = []
            const add = (id, name) => {
                const mm = /^(.*\S)\s*\(([^()]+)\)$/.exec(name)
                const gname = mm ? mm[1] : name
                let g = groups.find(x => x.name === gname)
                if (!g) { g = { name: gname, items: [] }; groups.push(g) }
                g.items.push({ model: id, label: mm ? mm[2] : name, full: name })
            }
            for (const m of ms) add(m.id, m.name + (m.tag ? "  (" + m.tag + ")" : ""))
            if (store.provider === p.id && store.model && !ms.some(m => m.id === store.model)) add(store.model, store.model)
            const rank = { low: 1, medium: 2, high: 3, xhigh: 4, max: 5 }
            for (const g of groups)
                if (g.items.every(x => rank[x.label.toLowerCase()]))
                    g.items.sort((a, b) => rank[a.label.toLowerCase()] - rank[b.label.toLowerCase()])
            out.push({ provider: p.id, name: p.name, groups: groups })
        }
        return out
    }
    readonly property string sourceLabel: {
        const o = sourceOptions.find(x => x.provider === store.provider && x.model === store.model)
        const eff = ({ low: "Nhanh", medium: "Vừa", high: "Kỹ", xhigh: "Rất kỹ", max: "Tối đa" })[store.effort]
        if (o) return o.label.replace(" · ", "  ·  ").replace(/  \(.*\)$/, "") + (eff && store.provider !== "pentakuru" ? "  ·  " + eff : "")
        return store.provider === "pentakuru" ? "PentaKuru  ·  Auto" : store.provider
    }
    readonly property string projectName: {
        rev   // cập nhật khi dự án đổi
        const p = chatProject ? Db.getProject(chatProject) : null
        return p ? p.name : ""
    }

    Settings {
        id: store
        category: "PentaAI"
        property string provider: "pentakuru"   // "pentakuru" hoặc id nguồn CLI
        property string model: ""                // model của nguồn CLI, rỗng = mặc định
        property string effort: ""               // mức suy nghĩ (Claude Code), rỗng = tự động
        property string pending: "{}"            // lượt đang trả lời {runId: chatId}: mở lại PentaAI thì nhận tiếp
    }

    ListModel { id: chat }          // {who: "user"|"ai", body, files}
    ListModel { id: sideModel }     // thanh bên: {kind: ws|chat|new|more|sec, sid, title, sub, project, open, path}
    property var wsOpen: ({})          // thư mục nào đang mở/thu gọn
    // chế độ: chat (chỉ chat, ít token) | safe (công cụ an toàn) | full (toàn quyền); mặc định ở Cài đặt → Chung
    property string defaultMode: "full"
    property string chatMode: "full"
    readonly property var modeInfo: ({ chat: ["", "Chỉ chat", "Không dùng công cụ, tiết kiệm token nhất"],
                                       safe: ["", "An toàn", "Chỉ đọc, tìm, mở app, đổi hình nền"],
                                       full: ["", "Toàn quyền", "Sửa tệp, chạy lệnh trên máy không hỏi lại"] })
    property var wsMore: ({})          // thư mục nào đang xem hết chat
    readonly property string homePath: StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace("file://", "")
    ListModel { id: attachModel }   // {path, name}

    Component.onCompleted: {
        refreshRecents()
        refreshProviders()
        loadDefaultMode()
        // tham số thứ 2 (tùy chọn): trang mở đầu, vd: pentaai-toggle settings
        const a = Qt.application.arguments, i = a.indexOf("--")
        if (i >= 0 && i + 2 < a.length) page = a[i + 2]
        input.forceActiveFocus()
        listenUi()
        resumeRuns()
    }
    onHistoryChanged: { rev++; refreshRecents() }

    // ---- Ẩn/hiện (khung chạy thường trực, phím Windows gửi lệnh qua cầu nối) ----
    property int uiSeq: -1
    function hideWin() { win.hide() }
    // Bấm phím Windows có thể làm khung mất focus thoáng qua: vẫn tính là đang dùng
    property double lostFocusAt: 0
    onActiveChanged: if (!active) lostFocusAt = Date.now()
    function inFront() { return win.visible && (win.active || Date.now() - lostFocusAt < 700) }
    property string settingsTab: ""      // "settings/accounts" → mở Cài đặt ở tab Tài khoản
    function showWin(pg) {
        if (pg && pg.indexOf("/") > 0) { settingsTab = pg.split("/")[1]; pg = pg.split("/")[0] }
        if (pg === "agents") { Api.post("/launch", { id: "penta-flow" }, function () {}); return }   // Agent Flow → app PentaFlow
        if (pg) page = pg
        historyChanged()            // có thể đã có đoạn chat mới từ điện thoại
        if (win.visible && !win.active) win.hide()   // đang bị app khác che: mở lại thì KWin mới đưa lên trên
        win.show()
        win.raise()
        win.requestActivate()
        if (page === "chat") input.forceActiveFocus()
    }
    function listenUi() {
        Api.call("GET", "/ui/wait?since=" + uiSeq, undefined, function (st, d) {
            if (st === 200 && d) {
                const first = uiSeq < 0
                uiSeq = d.seq
                if (!first) {
                    if (d.action === "hide" || (d.action === "toggle" && inFront() && (!d.page || d.page === page))) hideWin()
                    else if (d.action !== "none") {
                        showWin(d.page)
                        if (d.prompt) {     // vd Penta Store gửi lỗi cài đặt: mở chat mới, điền sẵn, anh tự bấm gửi
                            newChat("")
                            input.text = d.prompt
                            input.cursorPosition = input.text.length
                            input.forceActiveFocus()
                        }
                    }
                }
                listenUi()
            } else uiRetry.start()        // cầu nối chưa chạy / vừa khởi động lại
        }, 70000)
    }
    Timer { id: uiRetry; interval: 2000; onTriggered: win.listenUi() }

    // Thanh bên kiểu Antigravity: thư mục làm việc → các chat trong thư mục; chat không thuộc thư mục ở "Chat khác"
    function ago(t) {
        const m = (Date.now() - t) / 60000
        return m < 1 ? "vừa xong" : m < 60 ? Math.floor(m) + " phút" : m < 1440 ? Math.floor(m / 60) + " giờ" : Math.floor(m / 1440) + " ngày"
    }
    function refreshRecents() {
        sideModel.clear()
        const all = Db.chats(), ps = Db.projects()
        const row = (kind, sid, title, sub, project, open, path) => sideModel.append({ kind: kind, sid: sid, title: title, sub: sub,
                                                                                       project: project, open: open, path: path || "" })
        for (const p of ps) {
            const cs = all.filter(c => c.project === p.id)
            const open = wsOpen[p.id] !== undefined ? wsOpen[p.id] : true
            row("ws", p.id, p.name, cs.length ? String(cs.length) : "", p.id, open, p.path)
            if (!open) continue
            const show = wsMore[p.id] ? cs : cs.slice(0, 5)
            for (const c of show) row("chat", c.id, c.title, ago(c.updated), p.id, false, "")
            if (cs.length > show.length) row("more", p.id, "Xem tất cả " + cs.length + " chat", "", p.id, false, "")
            row("new", "", "＋  Chat mới ở đây", "", p.id, false, p.path)
        }
        const loose = all.filter(c => !c.project || !ps.some(p => p.id === c.project))
        if (loose.length) row("sec", "", ps.length ? "Chat khác" : "Gần đây", "", "", false, "")
        for (const c of loose) row("chat", c.id, c.title, ago(c.updated), "", false, "")
    }
    function toggleWs(id) { const o = Object.assign({}, wsOpen); o[id] = !(wsOpen[id] !== undefined ? wsOpen[id] : true); wsOpen = o; refreshRecents() }
    function addWorkspace(path) {
        if (!path) return
        const ex = Db.projects().find(p => p.path === path)
        const id = ex ? ex.id : Db.addProject(baseName(path) || path, path)
        const o = Object.assign({}, wsOpen); o[id] = true; wsOpen = o
        newChat(id)
        historyChanged()
    }
    function loadDefaultMode() {
        Api.get("/personal", function (st, d) {
            if (d && d.mode) { const keep = chatMode !== defaultMode; defaultMode = d.mode; if (!keep || !chatId) chatMode = d.mode }
        })
    }
    // ----- gõ "/" (lệnh nhanh) hoặc "@" (nhắc tệp trong thư mục làm việc) -----
    readonly property var slashCmds: [
        ["/moi", "Chat mới", "new"], ["/thu-muc", "Chọn thư mục làm việc", "folder"],
        ["/che-do", "Đổi chế độ: chỉ chat · an toàn · toàn quyền", "mode"], ["/model", "Chọn nguồn AI và model", "model"],
        ["/mo", "Mở ứng dụng…", "t:Mở giúp anh ứng dụng "], ["/tim", "Tìm tệp…", "t:Tìm giúp anh tệp "],
        ["/tom-tat", "Tóm tắt một tệp…", "t:Tóm tắt giúp anh tệp @"], ["/giao-dien", "Đổi sáng/tối, hình nền…", "t:Đổi giao diện sang "],
        ["/tat-may", "Tắt máy sau 1 phút", "t:Tắt máy sau 1 phút giúp anh"]]
    property var suggest: []           // [{label, sub, act}]
    property int sugIdx: 0
    property int sugFrom: -1           // vị trí ký tự "/" hoặc "@" trong ô nhập
    property int sugSeq: 0
    function updateSuggest() {
        const before = input.text.slice(0, input.cursorPosition)
        const m = before.match(/(^|\s)([@\/])([^\s@\/]*)$/)
        if (!m || (m[2] === "/" && before.trim() !== m[2] + m[3])) { suggest = []; return }   // "/" chỉ ở đầu ô
        sugFrom = before.length - m[3].length - 1
        const q = m[3].toLowerCase()
        if (m[2] === "/") {
            suggest = slashCmds.filter(c => c[0].indexOf("/" + q) === 0 || c[1].toLowerCase().indexOf(q) >= 0)
                               .map(c => ({ label: c[0], sub: c[1], act: c[2] }))
            sugIdx = 0
            return
        }
        const seq = ++sugSeq
        Api.get("/files?cwd=" + encodeURIComponent(chatCwd || homePath) + "&q=" + encodeURIComponent(m[3]), function (st, d) {
            if (seq !== sugSeq) return
            suggest = ((d && d.files) || []).slice(0, 12).map(f => ({ label: f.rel + (f.dir ? "/" : ""),
                                                                     sub: "", act: "f:" + f.path.replace(homePath, "~") + (f.dir ? "/" : "") }))
            sugIdx = 0
        })
    }
    function pickSuggest(i) {
        const it = suggest[i]
        if (!it) return
        const head = input.text.slice(0, sugFrom), tail = input.text.slice(input.cursorPosition)
        suggest = []
        if (it.act.indexOf("f:") === 0) {
            const t = "@" + it.act.slice(2) + (it.act.endsWith("/") ? "" : " ")
            input.text = head + t + tail; input.cursorPosition = (head + t).length
            if (it.act.endsWith("/")) Qt.callLater(updateSuggest)
            return
        }
        input.text = head + tail
        if (it.act.indexOf("t:") === 0) { input.text = it.act.slice(2); input.cursorPosition = input.text.length; Qt.callLater(updateSuggest) }
        else if (it.act === "new") newChat(chatProject)
        else if (it.act === "folder") folderDialog.open()
        else if (it.act === "mode") modeMenu.popup(modeBtn, 0, -modeMenu.implicitHeight - 6)
        else if (it.act === "model") sourceMenu.popup(sourceBtn, 0, sourceBtn.height + 8)
    }
    function refreshProviders() {
        Api.get("/providers", function (st, d) {
            if (!d || !d.providers) return
            win.providers = d.providers
            // nguồn đã chọn không còn (vd "chatgpt" đã gỡ) → về Claude Code, nguồn duy nhất điều khiển được máy
            if (store.provider !== "pentakuru" && !d.providers.some(p => p.id === store.provider && p.installed)) {
                const c = d.providers.find(p => p.kind === "claude" && p.installed)
                if (c) { store.provider = c.id; store.model = ""; store.effort = "" }
            }
        })
    }
    function baseName(p) { return p.split("/").pop() }
    // ---- Xem tệp .md ở khung bên phải ----
    property string mdPath: ""
    property string mdText: ""
    function fullPath(p) {
        p = p.replace(/^~(?=\/|$)/, homePath)
        return p.charAt(0) === "/" ? p : (chatCwd || homePath) + "/" + p
    }
    function mdIn(s) { const m = /(?:^|[\s"'`(])((?:~|\.{0,2})?\/?[\w.\-\/\u00C0-\u1EF9]+\.md)\b/i.exec(s); return m ? m[1] : "" }
    function linkMd(t) {   // `a/b.md` hoặc ~/a/b.md -> liên kết bấm được
        if (!t) return ""
        return t.split("```").map((seg, i) => i % 2 ? seg : seg.replace(/`((?:~|\.{0,2})?\/?[\w.\-\/\u00C0-\u1EF9]+\.md)`/gi, "[$1](penta-md:$1)")
                .replace(/(^|[\s(])((?:~|\/)[\w.\-\/\u00C0-\u1EF9]+\.md)(?=[\s).,:;]|$)/gim, "$1[$2](penta-md:$2)")).join("```")
    }
    function openLink(l) {
        if (l.indexOf("penta-md:") === 0) openMd(decodeURIComponent(l.slice(9)))
        else Qt.openUrlExternally(l)
    }
    function openMd(p) {
        const full = fullPath(p)
        mdPath = full; mdText = "Đang mở…"
        Api.post("/read", { paths: [full] }, function (st, d) {
            const f = d && d.files && d.files[0]
            if (mdPath === full) mdText = f && f.ok ? f.text : "Không mở được tệp này."
        })
    }

    function newChat(projectId) {
        chat.clear()
        attachModel.clear()
        chatId = ""; chatTitle = ""; chatSession = ""
        chatMode = defaultMode
        chatProject = projectId || ""
        const pr = chatProject ? Db.getProject(chatProject) : null
        chatCwd = pr ? pr.path : ""
        waiting = false
        page = "chat"
        input.text = ""
        runId = ""; runChat = ""; runIdx = -1; runParts = []     // lượt đang chạy ở đoạn khác vẫn chạy tiếp (xem runs)
        input.forceActiveFocus()
    }
    function openChat(id) {
        const c = Db.getChat(id)
        if (!c) return
        newChat(c.project)
        chatId = c.id; chatTitle = c.title; chatSession = c.session || ""; chatCwd = c.cwd || chatCwd
        if (c.provider && (c.provider === "pentakuru" || providers.some(p => p.id === c.provider && p.installed))) {
            store.provider = c.provider; store.model = c.model || ""
        }
        try { JSON.parse(c.messages).forEach(m => chat.append({ who: m.who, body: m.body, files: m.files || "", steps: m.steps || "" })) } catch (e) {}
        for (const k in runs) if (runs[k].chat === id) showRun(k)     // đoạn này đang được trả lời: hiện tiếp
    }
    function openNote(folder, id) { noteFolder = folder; noteId = id; page = ""; page = "notes" }
    function setInput(t) { page = "chat"; input.text = t; input.cursorPosition = input.length; input.forceActiveFocus() }
    function attach(paths) {
        for (const p of paths) {
            let ok = true
            for (let i = 0; i < attachModel.count; i++) if (attachModel.get(i).path === p) ok = false
            if (ok && p) attachModel.append({ path: p, name: baseName(p) })
        }
        input.forceActiveFocus()
    }
    // ----- dán ảnh / tệp từ clipboard (Ctrl+V) -----
    readonly property string pasteDir: homePath + "/.local/share/pentaai/anh-dan"    // pentaai-toggle tạo sẵn
    function isImage(p) { return /\.(png|jpe?g|webp|gif|bmp)$/i.test(p) }
    function fileUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    // true = đã nhận ảnh/tệp; false = để ô nhập tự dán chữ như thường
    function pasteClipboard() {
        const f = sysClip.formats.map(x => String(x))
        if (f.indexOf("text/uri-list") >= 0) {              // sao chép tệp trong Dolphin
            const out = []
            for (const u of sysClip.contentFormat("text/uri-list") || [])
                if (/^file:\/\//.test(u.toString())) out.push(decodeURIComponent(u.toString().replace(/^file:\/\//, "")))
            if (out.length) { attach(out); return true }
        }
        if (f.indexOf("text/plain") >= 0 || !f.some(x => x.indexOf("image/") === 0)) return false
        pasteImg.image = sysClip.contentFormat("image/png")
        if (pasteImg.nativeWidth < 1 || pasteImg.nativeHeight < 1) return false
        const path = pasteDir + "/anh-" + Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss-zzz") + ".png"
        pasteImg.visible = true
        const ok = pasteImg.grabToImage(function (g) {
            pasteImg.visible = false
            if (g.saveToFile(path)) attach([path])
            else pasteError("Không lưu được ảnh vào " + pasteDir)
            pasteImg.resetImage()
        })
        if (!ok) { pasteImg.visible = false; pasteError("Không đọc được ảnh trong clipboard") }
        return true
    }
    function pasteError(t) { input.ToolTip.show(t, 5000) }
    KAddons.Clipboard { id: sysClip }

    function persist() {
        const msgs = []
        for (let i = 0; i < chat.count; i++) { const m = chat.get(i); msgs.push({ who: m.who, body: m.body, files: m.files, steps: m.steps || "" }) }
        Db.saveChat({ id: chatId, title: chatTitle, project: chatProject, provider: store.provider, model: store.model,
                      session: chatSession, cwd: chatCwd, messages: msgs })
        historyChanged()
    }
    // Mở kết quả Agent Flow thành một đoạn chat (để hỏi tiếp)
    function importChat(title, msgs) {
        newChat("")
        chatId = Db.uid()
        chatTitle = title.length > 48 ? title.slice(0, 48) + "…" : title
        for (const m of msgs) chat.append({ who: m.who, body: m.body, files: "", steps: "" })
        persist()
    }
    function reply(text, cid) {
        if (cid && cid !== chatId) return addToChat(cid, text, "", "")
        waiting = false
        chat.append({ who: "ai", body: text, files: "", steps: "" })
        persist()
    }
    // Ghi câu trả lời vào đoạn chat không mở trên màn hình
    function addToChat(cid, body, steps, session) {
        const c = Db.getChat(cid)
        if (!c) return
        const msgs = JSON.parse(c.messages || "[]")
        msgs.push({ who: "ai", body: body, files: "", steps: steps })
        Db.saveChat(Object.assign({}, c, { session: session || c.session, messages: msgs }))
        historyChanged()
    }

    function send(text) {
        text = text.trim()
        if ((!text.length && attachModel.count === 0) || waiting) return
        const files = []
        for (let i = 0; i < attachModel.count; i++) files.push(attachModel.get(i).path)
        attachModel.clear()
        if (!text.length) text = "Xem giúp anh tệp đính kèm."
        if (!chatId) {
            chatId = Db.uid()
            chatTitle = text.length > 48 ? text.slice(0, 48) + "…" : text
        }
        // Ngữ cảnh vài lượt gần nhất, cho nguồn không tự nhớ phiên (PentaKuru, CLI khác)
        let ctx = ""
        for (let i = Math.max(0, chat.count - 6); i < chat.count; i++) {
            const m = chat.get(i)
            ctx += (m.who === "user" ? "Người dùng: " : "PentaAI: ") + m.body + "\n"
        }
        chat.append({ who: "user", body: text, files: files.join("\n"), steps: "" })
        input.text = ""
        waiting = true
        persist()

        const prov = providers.find(x => x.id === store.provider)
        if (prov && prov.kind === "claude") {
            // Claude Code tự đọc file bằng công cụ Read, chỉ cần đường dẫn
            const p = files.length ? "Tệp đính kèm:\n" + files.map(f => "- " + f).join("\n") + "\n\n" + text : text
            return askBridge({ prompt: p, files: files, session: chatSession, provider: prov.id, model: store.model, effort: store.effort, cwd: chatCwd, mode: chatMode })
        }
        withFiles(text, files, function (full) {
            const prompt = ctx.length ? ctx + "Người dùng: " + full : full
            if (prov) askBridge({ prompt: prompt, provider: prov.id, model: store.model, cwd: chatCwd })
            else askPentaKuru(prompt)
        })
    }
    // Ghép nội dung file văn bản vào câu hỏi (đọc qua cầu nối)
    function withFiles(text, files, cb) {
        if (!files.length) return cb(text)
        Api.post("/read", { paths: files }, function (st, d) {
            let s = ""
            for (const f of (d && d.files) || [])
                s += f.ok ? "\n\n--- Tệp " + baseName(f.path) + " ---\n" + f.text + "\n--- hết tệp ---"
                          : isImage(f.path) ? "\n\n(Ảnh " + baseName(f.path) + ": nguồn AI này chưa xem được ảnh.)"
                          : "\n\n(Tệp " + baseName(f.path) + " không phải văn bản, không đọc được.)"
            cb(text + s)
        })
    }
    function askPentaKuru(prompt) {
        const cid = chatId
        const xhr = new XMLHttpRequest()
        xhr.open("POST", apiUrl)
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.timeout = 180000
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            let r
            if (xhr.status === 0) r = "Chưa kết nối được PentaKuru (127.0.0.1:3899). PentaKuru tự mở khi đăng nhập; nếu đã tắt, mở lại từ menu ứng dụng."
            else try { const d = JSON.parse(xhr.responseText); r = d.reply || d.error || xhr.responseText } catch (e) { r = xhr.responseText }
            win.reply(r, cid)
        }
        xhr.send(JSON.stringify({ prompt: prompt }))
    }
    // ----- trả lời kiểu Claude Code: chữ hiện dần + từng bước AI làm (cầu nối /chat/start, /chat/poll) -----
    // Mỗi đoạn chat có lượt chạy riêng, nên nhiều đoạn trả lời cùng lúc được. run* là lượt của đoạn đang mở.
    property var runs: ({})              // {runId: {chat, parts, fails}}
    property string runId: ""
    property string runChat: ""
    property int runIdx: -1
    property var runParts: []
    Component { id: delayTimer; Timer { running: true } }
    function later(ms, fn) { const t = delayTimer.createObject(win, { interval: ms }); t.triggered.connect(function () { t.destroy(); fn() }) }
    function savePending() { const o = {}; for (const k in runs) o[k] = runs[k].chat; store.pending = JSON.stringify(o) }
    function resumeRuns() {              // PentaAI vừa mở lại: nhận tiếp các lượt còn chạy ở cầu nối
        let o = {}
        try { o = JSON.parse(store.pending) } catch (e) {}
        for (const k in o) { runs[k] = { chat: o[k], parts: [], fails: 0 }; pollRun(k, 0) }
    }
    function showRun(id) {
        runId = id; runChat = runs[id].chat; runParts = runs[id].parts
        runIdx = chat.count
        chat.append({ who: "ai", body: "", files: "", steps: JSON.stringify(runParts) })
        waiting = true
    }
    function askBridge(req) {
        const cid = chatId
        Api.post("/chat/start", req, function (st, d) {
            if (st !== 200 || !d || !d.id) {
                win.reply(st === 0 ? "Chưa kết nối được cầu nối PentaAI (127.0.0.1:3901). Đóng PentaAI rồi bấm Windows lại để khởi động nó."
                                   : (d && d.error) || "Cầu nối PentaAI báo lỗi.", cid)
                return
            }
            runs[d.id] = { chat: cid, parts: [], fails: 0 }
            savePending()
            if (chatId === cid) showRun(d.id)
            pollRun(d.id, 0)
        })
    }
    function pollRun(id, since) {
        Api.call("GET", "/chat/poll?id=" + id + "&since=" + since, undefined, function (st, d) {
            const R = runs[id]
            if (!R) return
            if (st === 404) return finishRun(id, { note: "_Cầu nối đã khởi động lại nên câu trả lời dừng ở đây. Anh nhắn \"tiếp tục\" để em làm tiếp._" })
            if (st !== 200 || !d) {      // rớt kết nối: AI vẫn chạy ở cầu nối, thử nối lại trong khoảng 2 phút
                if (++R.fails > 30) return finishRun(id, { note: "_Mất kết nối với cầu nối PentaAI._" })
                return later(Math.min(R.fails * 1000, 5000), function () { pollRun(id, since) })
            }
            R.fails = 0
            for (const e of d.events) applyRunEvent(R.parts, e)
            if (d.events.length && id === runId && runIdx >= 0) {
                chat.setProperty(runIdx, "steps", JSON.stringify(R.parts))
                if (messages.follow) Qt.callLater(messages.positionViewAtEnd)
            }
            // gom các mẩu chữ đến sát nhau thành một lần vẽ (câu càng dài càng gom nhiều)
            if (d.done) finishRun(id, d); else later(Math.min(60 + d.n / 20, 200), function () { pollRun(id, d.n) })
        }, 40000)
    }
    function applyRunEvent(P, e) {
        const last = P[P.length - 1]
        if (e.t === "text") { if (last && last.k === "text") last.v += e.d; else P.push({ k: "text", v: e.d }) }
        else if (e.t === "tool") P.push({ k: "tool", id: e.id, name: e.name, arg: e.arg, st: "run", out: "" })
        else if (e.t === "done") { const t = P.find(x => x.k === "tool" && x.id === e.id); if (t) { t.st = e.err ? "err" : "ok"; t.out = e.out } }
    }
    function finishRun(id, d) {
        const P = runs[id].parts, cid = runs[id].chat
        let body = P.filter(x => x.k === "text").map(x => x.v).join("\n\n").trim()
        const r = (d.reply || "").trim()
        if (!body) { body = r; if (r) P.push({ k: "text", v: r }) }
        else if (r.indexOf("_Em chưa được phép") >= 0) { const note = r.slice(r.indexOf("_Em chưa được phép")); body += "\n\n" + note; P.push({ k: "text", v: note }) }
        const tail = d.note || (d.stopped ? "_(đã dừng)_" : "")
        if (tail) { body = (body + "\n\n" + tail).trim(); P.push({ k: "text", v: tail }) }
        for (const t of P) if (t.k === "tool" && t.st === "run") t.st = d.stopped || d.note ? "err" : "ok"
        const steps = P.some(x => x.k === "tool") ? JSON.stringify(P) : ""
        delete runs[id]
        if (id === runId && runIdx >= 0) {
            if (d.session) chatSession = d.session
            chat.setProperty(runIdx, "body", body)
            chat.setProperty(runIdx, "steps", steps)
            waiting = false
            persist()
            runId = ""; runChat = ""; runIdx = -1; runParts = []
        } else addToChat(cid, body, steps, d.session)      // anh đang ở đoạn khác: ghi thẳng vào đoạn cũ
        savePending()
    }
    function stopRun() { if (runId) Api.post("/chat/stop", { id: runId }, function () {}) }

    FolderDialog {
        id: folderDialog
        title: "Chọn thư mục để AI làm việc"
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        onAccepted: win.addWorkspace(decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, "")))
    }
    FileDialog {
        id: fileDialog
        title: "Đính kèm tệp"
        fileMode: FileDialog.OpenFiles
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        onAccepted: {
            const out = []
            for (const u of selectedFiles) out.push(decodeURIComponent(u.toString().replace(/^file:\/\//, "")))
            win.attach(out)
        }
    }

    // Đổi tên đoạn chat
    Popup {
        id: renamePopup
        property string cid: ""
        anchors.centerIn: parent
        width: 420; padding: 20; modal: true
        background: Rectangle { radius: 14; color: win.cBg; border.color: win.cBorder }
        function start(id, title) { cid = id; renameField.text = title; open(); renameField.selectAll(); renameField.forceActiveFocus() }
        function done() {
            if (renameField.text.trim().length) { Db.renameChat(cid, renameField.text.trim()); if (cid === win.chatId) win.chatTitle = renameField.text.trim(); win.historyChanged() }
            close()
        }
        ColumnLayout {
            anchors.fill: parent; spacing: 12
            Label { text: "Đổi tên đoạn chat"; color: win.cText; font.pixelSize: 16 }
            PField { id: renameField; Layout.fillWidth: true; onAccepted: renamePopup.done() }
            RowLayout { Layout.alignment: Qt.AlignRight; PButton { text: "Hủy"; onClicked: renamePopup.close() } PButton { text: "Lưu"; primary: true; onClicked: renamePopup.done() } }
        }
    }

    // ---- Esc hoặc phím Windows để đóng ----
    Shortcut { sequences: ["Esc"]; onActivated: win.page !== "chat" ? win.page = "chat" : win.mdPath ? win.mdPath = "" : win.hideWin() }
    Shortcut { sequences: ["Ctrl+N"]; onActivated: win.newChat("") }

    // Chỗ vẽ ảnh vừa dán để lưu ra tệp; nằm dưới khung nên không nhìn thấy
    KAddons.QImageItem {
        id: pasteImg
        z: -1; visible: false; smooth: false
        width: nativeWidth / Screen.devicePixelRatio; height: nativeHeight / Screen.devicePixelRatio
    }
    // ---- Khung chính ----
    Rectangle {
        id: card
        anchors.fill: parent
        radius: 16
        color: win.cBg
        border.color: win.cBorder
        clip: true
        DropArea {
            anchors.fill: parent
            onDropped: drop => {
                const out = []
                for (const u of drop.urls) out.push(decodeURIComponent(u.toString().replace(/^file:\/\//, "")))
                win.attach(out); win.page = "chat"
            }
        }

        opacity: 0
        scale: 0.97
        Component.onCompleted: { opacity = 1; scale = 1 }
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ===== Thanh bên =====
            Rectangle {
                Layout.preferredWidth: 280
                Layout.fillHeight: true
                color: win.cSide
                radius: 16
                Rectangle { anchors.right: parent.right; width: 16; height: parent.height; color: win.cSide }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: win.cBorder }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 14
                        Layout.leftMargin: 6
                        spacing: 10
                        PentaLogo { Layout.preferredWidth: 26; Layout.preferredHeight: 26; running: false }
                        Label { text: "PentaAI"; color: win.cText; font.pixelSize: 20; font.family: win.serif }
                    }

                    SideButton { glyph: "+"; label: "Đoạn chat mới"; highlighted: win.page === "chat" && !win.chatId; onClicked: win.newChat("") }
                    SideButton { glyph: "⌕"; label: "Tìm kiếm"; highlighted: win.page === "search"; onClicked: win.page = "search" }
                    SideButton { glyph: "▤"; label: "Dự án"; highlighted: win.page === "projects"; onClicked: win.page = "projects" }
                    SideButton { glyph: "✎"; label: "Ghi chú"; highlighted: win.page === "notes"; onClicked: win.openNote("", "") }
                    SideButton { glyph: "⬠"; label: "PentaApp"; highlighted: win.page === "pentaapps"; onClicked: win.page = "pentaapps" }
                    SideButton { glyph: "◈"; label: "Ứng dụng"; highlighted: win.page === "apps"; onClicked: win.page = "apps" }

                    RowLayout {
                        Layout.fillWidth: true; Layout.topMargin: 18; Layout.leftMargin: 10; Layout.rightMargin: 10; Layout.bottomMargin: 2
                        Label { text: "Thư mục làm việc"; color: win.cMuted; font.pixelSize: 12; Layout.fillWidth: true }
                        Label {
                            text: "＋"; color: wsAdd.containsMouse ? win.cText : win.cMuted; font.pixelSize: 16
                            MouseArea { id: wsAdd; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: folderDialog.open()
                                        ToolTip.visible: containsMouse; ToolTip.delay: 400
                                        ToolTip.text: "Thêm thư mục: AI sẽ làm việc trong thư mục đó, các chat được gom theo thư mục" }
                        }
                    }
                    ListView {
                        id: side
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: sideModel
                        delegate: Rectangle {
                            id: sr
                            required property string kind
                            required property string sid
                            required property string title
                            required property string sub
                            required property string project
                            required property bool open
                            required property string path
                            readonly property bool isChat: kind === "chat"
                            readonly property bool hasMenu: kind === "ws" || kind === "chat"
                            readonly property bool cur: isChat && win.page === "chat" && win.chatId === sid
                            width: ListView.view.width
                            height: kind === "sec" ? 34 : 32
                            radius: 8
                            color: kind === "sec" ? "transparent" : srm.containsMouse ? win.cHover : cur ? "#222222" : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: sr.kind === "ws" || sr.kind === "sec" || (sr.isChat && !sr.project) ? 10 : 30
                                anchors.rightMargin: 8
                                spacing: 8
                                Label { visible: sr.kind === "ws"; text: sr.open ? "▾" : "▸"; color: win.cMuted; font.pixelSize: 12; Layout.preferredWidth: 10 }
                                Label {
                                    Layout.fillWidth: true; Layout.alignment: sr.kind === "sec" ? Qt.AlignBottom : Qt.AlignVCenter
                                    Layout.bottomMargin: sr.kind === "sec" ? 4 : 0
                                    text: sr.title.replace(/\s+/g, " ").trim(); elide: Text.ElideRight
                                    maximumLineCount: 1; wrapMode: Text.NoWrap
                                    color: sr.kind === "sec" || sr.kind === "new" || sr.kind === "more" ? win.cMuted : win.cText
                                    font.pixelSize: sr.kind === "sec" ? 12 : sr.kind === "new" || sr.kind === "more" ? 13 : 14
                                    font.bold: sr.kind === "ws"
                                }
                                Label { visible: !(sr.hasMenu && (srm.containsMouse || srMenu.visible || wsMenu.visible)) && !!sr.sub && sr.kind !== "sec"
                                        text: sr.sub; color: win.cMuted; font.pixelSize: 11 }
                                Label {
                                    visible: sr.hasMenu && (srm.containsMouse || srMenu.visible || wsMenu.visible)
                                    text: "⋯"; color: srm.onDots ? win.cText : win.cMuted; font.pixelSize: 16
                                }
                            }
                            MouseArea {
                                id: srm
                                readonly property bool onDots: sr.hasMenu && containsMouse && mouseX > width - 34
                                anchors.fill: parent
                                hoverEnabled: true; enabled: sr.kind !== "sec"
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (sr.hasMenu && mouse.x > width - 34) {          // bấm vào ⋯
                                        if (sr.kind === "ws") wsMenu.popup(sr, width - 30, height)
                                        else { srMenu.projects = Db.projects(); srMenu.popup(sr, width - 30, height) }
                                    }
                                    else if (sr.kind === "ws") win.toggleWs(sr.sid)
                                    else if (sr.kind === "chat") win.openChat(sr.sid)
                                    else if (sr.kind === "new") win.newChat(sr.project)
                                    else if (sr.kind === "more") { const o = Object.assign({}, win.wsMore); o[sr.sid] = true; win.wsMore = o; win.refreshRecents() }
                                }
                                ToolTip.visible: sr.kind === "ws" && containsMouse && !onDots; ToolTip.delay: 600; ToolTip.text: sr.path.replace(win.homePath, "~")
                            }
                            Menu {
                                id: wsMenu
                                MenuItem { text: "Chat mới trong thư mục này"; onTriggered: win.newChat(sr.sid) }
                                MenuItem { text: "Mở thư mục"; onTriggered: Qt.openUrlExternally("file://" + sr.path) }
                                MenuSeparator {}
                                MenuItem { text: "Bỏ khỏi danh sách (giữ các chat)"
                                           onTriggered: { Db.deleteProject(sr.sid); if (win.chatProject === sr.sid) win.chatProject = ""; win.historyChanged() } }
                            }
                            Menu {
                                id: srMenu
                                property var projects: []
                                MenuItem { text: "Đổi tên"; onTriggered: renamePopup.start(sr.sid, sr.title) }
                                Menu {
                                    title: "Chuyển vào thư mục"
                                    MenuItem { text: "(Không thuộc thư mục)"; enabled: sr.project !== ""
                                               onTriggered: { Db.moveChat(sr.sid, ""); if (sr.sid === win.chatId) win.chatProject = ""; win.historyChanged() } }
                                    Repeater {
                                        model: srMenu.projects
                                        MenuItem { required property var modelData; text: modelData.name; enabled: modelData.id !== sr.project
                                                   onTriggered: { Db.moveChat(sr.sid, modelData.id); if (sr.sid === win.chatId) win.chatProject = modelData.id; win.historyChanged() } }
                                    }
                                }
                                MenuSeparator {}
                                MenuItem { text: "Xóa"; onTriggered: { Db.deleteChat(sr.sid); if (sr.sid === win.chatId) win.newChat(""); win.historyChanged() } }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.cBorder }
                    // Ô hồ sơ: bấm để mở Cài đặt
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.preferredHeight: 44
                        radius: 9
                        color: profMouse.containsMouse || win.page === "settings" ? win.cHover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 10
                            spacing: 10
                            Rectangle {
                                width: 28; height: 28; radius: 14
                                color: win.cText
                                Label {
                                    anchors.centerIn: parent
                                    text: win.userName.charAt(0).toUpperCase()
                                    color: win.cBg
                                    font.bold: true
                                }
                            }
                            Label { text: win.userName + "  ·  PentaOS"; color: win.cText; font.pixelSize: 14; Layout.fillWidth: true; elide: Text.ElideRight }
                            Label { text: "⚙"; color: profMouse.containsMouse || win.page === "settings" ? win.cText : win.cMuted; font.pixelSize: 16 }
                        }
                        MouseArea { id: profMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.page = "settings" }
                    }
                }
            }

            // ===== Các trang khác =====
            Loader {
                visible: win.page !== "chat"
                active: visible
                Layout.fillWidth: true
                Layout.fillHeight: true
                source: ({ search: "pages/SearchPage.qml", projects: "pages/ProjectsPage.qml", notes: "pages/NotesPage.qml",
                           apps: "pages/AppsPage.qml", pentaapps: "pages/AppsPage.qml", settings: "pages/SettingsPage.qml",
                           agents: "pages/AgentsPage.qml" })[win.page] || ""
            }

            // ===== Vùng chat =====
            Item {
                visible: win.page === "chat"
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Màn hình chào (chưa có tin nhắn)
                ColumnLayout {
                    id: hero
                    visible: chat.count === 0
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -40
                    width: Math.min(parent.width - 80, 680)
                    spacing: 22

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 16
                        // chỉ quay khi đang dùng khung: nằm sau app khác mà vẫn quay thì tốn CPU suốt ngày
                        PentaLogo { Layout.preferredWidth: 46; Layout.preferredHeight: 46; busy: win.waiting
                                    running: win.active || win.waiting }
                        Label {
                            text: "Hôm nay làm gì, " + win.userName + "?"
                            color: win.cText
                            font.pixelSize: 38
                            font.family: win.serif
                        }
                    }
                    Label {
                        visible: win.projectName.length > 0
                        Layout.alignment: Qt.AlignHCenter
                        text: "Làm việc trong: " + win.projectName + "   ·   " + win.chatCwd.replace(win.homePath, "~")
                        color: win.cMuted; font.pixelSize: 13
                    }
                    Item { id: heroSlot; Layout.fillWidth: true; Layout.preferredHeight: composer.height }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        spacing: 12
                        Repeater {
                            model: [
                                { t: "Mở ứng dụng", p: "Mở giúp anh ứng dụng " },
                                { t: "Tìm tài liệu", p: "Tìm giúp anh tài liệu về " },
                                { t: "Chỉnh giao diện", p: "Đổi giao diện PentaOS sang " }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 64
                                radius: 12
                                color: chipMouse.containsMouse ? win.cHover : "transparent"
                                border.color: win.cBorder
                                Label {
                                    anchors.centerIn: parent
                                    text: modelData.t
                                    color: win.cText
                                    font.pixelSize: 14
                                }
                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { input.text = modelData.p; input.cursorPosition = input.length; input.forceActiveFocus() }
                                }
                            }
                        }
                    }
                }

                // Danh sách tin nhắn
                Label {
                    id: wsBar
                    visible: chat.count > 0 && win.projectName.length > 0
                    anchors.top: parent.top; anchors.topMargin: 14
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.projectName + "   ·   " + win.chatCwd.replace(win.homePath, "~")
                    color: win.cMuted; font.pixelSize: 12
                }
                ListView {
                    id: messages
                    visible: chat.count > 0
                    anchors.top: parent.top
                    anchors.bottom: composerDock.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: wsBar.visible ? 44 : 28
                    anchors.bottomMargin: 12
                    width: Math.min(parent.width - 80, 760)
                    clip: true
                    spacing: 18
                    model: chat
                    // chỉ tự cuộn khi anh đang ở cuối; kéo lên đọc thì giữ nguyên chỗ
                    property bool follow: true
                    onMovementStarted: follow = false
                    onMovementEnded: follow = contentY + height >= originY + contentHeight - 40
                    onCountChanged: { follow = true; Qt.callLater(positionViewAtEnd) }
                    footer: Item {
                        width: messages.width
                        height: win.waiting ? 44 : 0
                        Row {
                            visible: win.waiting
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            PentaLogo { width: 24; height: 24; busy: true; running: win.waiting }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                Label { text: "Penta"; color: win.cMuted; font.pixelSize: 14 }
                                Repeater {
                                    model: 3
                                    Label {
                                        id: dot
                                        required property int index
                                        text: "."; color: win.cMuted; font.pixelSize: 14; font.bold: true
                                        opacity: 0.2
                                        SequentialAnimation on opacity {
                                            running: win.waiting; loops: Animation.Infinite
                                            PauseAnimation { duration: dot.index * 200 }
                                            NumberAnimation { to: 1; duration: 300 }
                                            NumberAnimation { to: 0.2; duration: 300 }
                                            PauseAnimation { duration: (2 - dot.index) * 200 + 200 }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    delegate: Item {
                        id: row
                        required property string who
                        required property string body
                        required property string files
                        required property string steps
                        required property int index
                        // tin nhắn AI đang chạy: không hiện logo riêng (logo xoay ở dòng chờ bên dưới)
                        readonly property bool live: win.runId !== "" && win.chatId === win.runChat && index === win.runIdx
                        // các phần của câu trả lời: chữ xen kẽ bước công cụ (giống Claude Code)
                        readonly property var parts: { try { return steps ? JSON.parse(steps) : [] } catch (e) { return [] } }
                        readonly property bool rich: who !== "user" && parts.length > 0
                        width: messages.width
                        visible: !(live && parts.length === 0 && !body)
                        height: visible ? bubble.height : -messages.spacing

                        Rectangle {
                            id: bubble
                            readonly property bool mine: row.who === "user"
                            anchors.right: mine ? parent.right : undefined
                            anchors.left: mine ? undefined : parent.left
                            readonly property var attached: row.files ? row.files.split("\n") : []
                            readonly property var pics: attached.filter(f => win.isImage(f))
                            width: mine ? Math.min(Math.max(msg.implicitWidth, pics.length ? picRow.width : 0) + 32, parent.width * 0.8) : parent.width
                            height: (row.rich ? partsCol.implicitHeight : msg.implicitHeight) + (mine ? 22 : 4) + (pics.length ? picRow.height + 8 : 0)
                            radius: 14
                            color: mine ? win.cField : "transparent"

                            Row {
                                visible: !bubble.mine && !row.live
                                spacing: 12
                                PentaLogo { width: 22; height: 22; running: false }
                            }
                            Column {
                                id: partsCol
                                visible: row.rich
                                anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 36
                                spacing: 8
                                Repeater {
                                    model: row.rich ? row.parts.length : 0     // chỉ dựng lại khi thêm phần mới
                                    Item {
                                        id: part
                                        required property int index
                                        readonly property var modelData: row.parts[index] || ({ k: "text", v: "" })
                                        readonly property bool isTool: modelData.k === "tool"
                                        property bool open: false
                                        width: partsCol.width
                                        height: isTool ? toolBox.height : ptxt.implicitHeight
                                        TextEdit {
                                            id: ptxt
                                            visible: !part.isTool
                                            width: parent.width
                                            text: part.isTool ? "" : win.linkMd(part.modelData.v)
                                            textFormat: TextEdit.MarkdownText
                                            onLinkActivated: link => win.openLink(link)
                                            HoverHandler { cursorShape: ptxt.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                                            color: win.cText; font.pixelSize: 15
                                            wrapMode: TextEdit.Wrap; readOnly: true; selectByMouse: true; selectionColor: "#555555"
                                        }
                                        Rectangle {
                                            id: toolBox
                                            visible: part.isTool
                                            width: parent.width
                                            height: toolHead.height + (part.open ? toolOut.implicitHeight + 14 : 0)
                                            radius: 10; color: "transparent"
                                            border.color: part.open ? win.cBorder : "transparent"
                                            Row {
                                                id: toolHead
                                                x: 8; height: 30; spacing: 8
                                                Item {      // ngũ giác xoay khi đang chạy · ✓ xong · ✕ lỗi
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 16; height: 16
                                                    PentaLogo { anchors.fill: parent; visible: part.modelData.st === "run"; running: false; opacity: 0.6 }
                                                    Label {
                                                        anchors.centerIn: parent
                                                        visible: part.modelData.st !== "run"
                                                        text: part.modelData.st === "err" ? "✕" : "✓"
                                                        color: part.modelData.st === "err" ? "#e5534b" : "#4ade80"
                                                        font.pixelSize: 13
                                                    }
                                                }
                                                Label { anchors.verticalCenter: parent.verticalCenter; text: part.modelData.name || ""
                                                        color: win.cText; font.pixelSize: 13; font.bold: true }
                                                Label { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, partsCol.width - 200)
                                                        elide: Text.ElideRight; wrapMode: Text.NoWrap; maximumLineCount: 1; textFormat: Text.PlainText
                                                        text: (part.modelData.arg || "").replace(/\s+/g, " ").trim(); color: win.cMuted
                                                        font.pixelSize: 12; font.family: "monospace" }
                                                Label { anchors.verticalCenter: parent.verticalCenter; text: part.open ? "⌃" : "⌄"
                                                        visible: !!part.modelData.out; color: win.cMuted; font.pixelSize: 12 }
                                                Label {
                                                    id: mdBtn
                                                    readonly property string md: win.mdIn(part.modelData.arg || "")
                                                    visible: md !== "" && part.modelData.st !== "run"
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Xem"; font.pixelSize: 12
                                                    color: mdMouse.containsMouse ? win.cText : win.cMuted
                                                    font.underline: mdMouse.containsMouse
                                                    z: 2
                                                    MouseArea { id: mdMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor; onClicked: win.openMd(mdBtn.md) }
                                                }
                                            }
                                            MouseArea { anchors.left: parent.left; anchors.right: parent.right; height: toolHead.height; z: -1
                                                        enabled: !!part.modelData.out; cursorShape: Qt.PointingHandCursor; onClicked: part.open = !part.open }
                                            Text {
                                                id: toolOut
                                                visible: part.open
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: toolHead.bottom
                                                anchors.margins: 10; anchors.topMargin: 2
                                                text: part.modelData.out || ""; wrapMode: Text.WrapAnywhere
                                                maximumLineCount: 14; elide: Text.ElideRight
                                                color: win.cMuted; font.pixelSize: 12; font.family: "monospace"
                                            }
                                        }
                                    }
                                }
                            }
                            Flow {       // ảnh đính kèm, bấm để mở to
                                id: picRow
                                x: 16; y: 11; spacing: 8
                                width: Math.min(bubble.pics.length * 128 - 8, row.width * 0.8 - 32)
                                visible: bubble.pics.length > 0
                                Repeater {
                                    model: bubble.pics
                                    Image {
                                        required property string modelData
                                        width: 120; height: 120
                                        source: win.fileUrl(modelData); sourceSize.height: 240
                                        fillMode: Image.PreserveAspectCrop; asynchronous: true
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: Api.post("/open", { path: parent.modelData }) }
                                    }
                                }
                            }
                            TextEdit {
                                id: msg
                                visible: !row.rich
                                anchors.fill: parent
                                anchors.leftMargin: bubble.mine ? 16 : 36
                                anchors.rightMargin: bubble.mine ? 16 : 0
                                anchors.topMargin: (bubble.mine ? 11 : 1) + (bubble.pics.length ? picRow.height + 8 : 0)
                                text: (bubble.mine ? row.body : win.linkMd(row.body)) + (bubble.attached.length > bubble.pics.length ? "\n\n" + bubble.attached.filter(f => !win.isImage(f)).map(f => "📎 " + win.baseName(f)).join("\n") : "")
                                textFormat: bubble.mine ? TextEdit.PlainText : TextEdit.MarkdownText
                                onLinkActivated: link => win.openLink(link)
                                HoverHandler { cursorShape: msg.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                                color: win.cText
                                font.pixelSize: 15
                                wrapMode: TextEdit.Wrap
                                readOnly: true
                                selectByMouse: true
                                selectionColor: "#555555"
                            }
                        }
                    }
                }

                // Ô nhập
                Rectangle {
                    id: composer
                    parent: chat.count === 0 ? heroSlot : composerDock
                    width: parent.width
                    height: Math.min(Math.max(input.contentHeight + 64, 104), 260) + (attachModel.count ? chips.height + 8 : 0)
                    radius: 18
                    color: win.cField
                    border.color: input.activeFocus ? "#5a5a5a" : win.cBorder

                    Flow {
                        id: chips
                        visible: attachModel.count > 0
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 6
                        Repeater {
                            model: attachModel
                            Rectangle {
                                id: chip
                                required property string name
                                required property string path
                                required property int index
                                readonly property bool pic: win.isImage(path)
                                height: pic ? 64 : 28; radius: 8
                                width: pic ? 88 : Math.min(chipText.implicitWidth + 40, 260)
                                color: "#303030"; border.color: win.cBorder
                                Image { anchors.fill: parent; anchors.margins: 3; visible: chip.pic; source: chip.pic ? win.fileUrl(chip.path) : ""
                                        sourceSize.height: 160; fillMode: Image.PreserveAspectFit; asynchronous: true }
                                Label { id: chipText; visible: !chip.pic; anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 36; elide: Text.ElideMiddle
                                        text: "📎 " + name; color: win.cText; font.pixelSize: 12 }
                                Rectangle { visible: chip.pic; anchors.centerIn: chipX; width: 18; height: 18; radius: 9; color: "#cc1c1c1c" }
                                Label { id: chipX; anchors.right: parent.right; anchors.rightMargin: 8
                                        y: chip.pic ? 5 : (parent.height - height) / 2
                                        text: "✕"; color: chip.pic ? win.cText : win.cMuted; font.pixelSize: 12
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: attachModel.remove(index) } }
                            }
                        }
                    }
                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 14
                        anchors.topMargin: attachModel.count ? chips.height + 20 : 14
                        anchors.bottomMargin: 46
                        TextArea {
                            id: input
                            placeholderText: "Em có thể giúp gì cho " + win.userName + "?   ( / lệnh nhanh · @ nhắc tệp )"
                            placeholderTextColor: "#7a7a7a"
                            color: win.cText
                            font.pixelSize: 15
                            wrapMode: TextArea.Wrap
                            background: null
                            onTextChanged: Qt.callLater(win.updateSuggest)
                            onCursorPositionChanged: Qt.callLater(win.updateSuggest)
                            Keys.onPressed: event => {
                                if (event.matches(StandardKey.Paste)) { event.accepted = win.pasteClipboard(); return }
                                if (!win.suggest.length) return
                                if (event.key === Qt.Key_Down) { win.sugIdx = (win.sugIdx + 1) % win.suggest.length; event.accepted = true }
                                else if (event.key === Qt.Key_Up) { win.sugIdx = (win.sugIdx + win.suggest.length - 1) % win.suggest.length; event.accepted = true }
                                else if (event.key === Qt.Key_Tab) { win.pickSuggest(win.sugIdx); event.accepted = true }
                                else if (event.key === Qt.Key_Escape) { win.suggest = []; event.accepted = true }
                            }
                            Keys.onReturnPressed: event => {
                                if (win.suggest.length) win.pickSuggest(win.sugIdx)
                                else if (event.modifiers & Qt.ShiftModifier) event.accepted = false
                                else win.send(text)
                            }
                            Keys.onEnterPressed: win.suggest.length ? win.pickSuggest(win.sugIdx) : win.send(text)
                        }
                    }

                    Label {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 14
                        text: "＋"
                        color: plusArea.containsMouse ? win.cText : win.cMuted
                        font.pixelSize: 18
                        MouseArea { id: plusArea; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor; onClicked: fileDialog.open()
                                    ToolTip.visible: containsMouse; ToolTip.text: "Đính kèm tệp (hoặc kéo-thả vào đây)"; ToolTip.delay: 500 }
                    }
                    // Chế độ: 💬 chỉ chat · 🛡 an toàn · ⚡ toàn quyền (chỉ có ý nghĩa với Claude Code)
                    Rectangle {
                        id: modeBtn
                        readonly property var info: win.modeInfo[win.chatMode] || win.modeInfo.full
                        visible: (win.providers.find(x => x.id === store.provider) || {}).kind === "claude"
                        anchors.left: parent.left; anchors.leftMargin: 44
                        anchors.verticalCenter: sendBtn.verticalCenter
                        height: 24; radius: 6; width: modeLbl.implicitWidth + 12
                        color: "transparent"
                        Label { id: modeLbl; anchors.centerIn: parent; text: modeBtn.info[1] + "  ⌄"
                                color: modeArea.containsMouse ? win.cText : win.cMuted; font.pixelSize: 13 }
                        MouseArea { id: modeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: modeMenu.popup(modeBtn, 0, -modeMenu.implicitHeight - 6)
                                    ToolTip.visible: containsMouse; ToolTip.delay: 500; ToolTip.text: modeBtn.info[2] }
                        Menu {
                            id: modeMenu
                            Repeater {
                                model: ["chat", "safe", "full"]
                                MenuItem {
                                    required property string modelData
                                    text: win.modeInfo[modelData][1] + "   —  " + win.modeInfo[modelData][2]
                                    checkable: true; checked: win.chatMode === modelData
                                    onTriggered: win.chatMode = modelData
                                }
                            }
                        }
                    }
                    // Gợi ý khi gõ "/" hoặc "@"
                    Rectangle {
                        id: sugBox
                        visible: win.suggest.length > 0 && input.activeFocus
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.bottom: parent.top; anchors.bottomMargin: 6
                        height: Math.min(sugList.contentHeight, 300) + 12
                        radius: 12; color: "#262626"; border.color: win.cBorder
                        z: 10
                        ListView {
                            id: sugList
                            anchors.fill: parent; anchors.margins: 6
                            clip: true
                            model: win.suggest
                            currentIndex: win.sugIdx
                            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: 32; radius: 8
                                color: index === win.sugIdx ? "#383838" : sgm.containsMouse ? win.cHover : "transparent"
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter; x: 10; spacing: 14
                                    Label { text: modelData.label; color: win.cText; font.pixelSize: 13
                                            font.family: modelData.label.indexOf("/") === 0 ? "monospace" : "" }
                                    Label { text: modelData.sub; color: win.cMuted; font.pixelSize: 12 }
                                }
                                MouseArea { id: sgm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { win.pickSuggest(index); input.forceActiveFocus() } }
                            }
                        }
                    }
                    // Chọn nguồn trả lời + model
                    Label {
                        id: sourceBtn
                        anchors.right: sendBtn.left
                        anchors.verticalCenter: sendBtn.verticalCenter
                        anchors.rightMargin: 14
                        text: win.sourceLabel + "  ⌄"
                        color: srcArea.containsMouse ? win.cText : win.cMuted
                        font.pixelSize: 13
                        MouseArea {
                            id: srcArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sourceMenu.popup(sourceBtn, 0, sourceBtn.height + 8)
                        }
                        // Menu nhiều tầng: hãng → dòng model → mức (vd AGY → Gemini 4 Neon → High).
                        // Dựng lại mỗi lần mở để luôn khớp danh sách mới nhất từ cầu nối.
                        Component { id: srcSubMenu; Menu { cascade: true } }
                        Component {
                            id: srcItem
                            MenuItem {
                                property string prov
                                property string mdl
                                checkable: true
                                onTriggered: { store.provider = prov; store.model = mdl }
                            }
                        }
                        Menu {
                            id: sourceMenu
                            cascade: true
                            property var dyn: []
                            onAboutToShow: { win.refreshProviders(); build() }
                            function item(parent, text, prov, mdl) {
                                return srcItem.createObject(parent, { text: text, prov: prov, mdl: mdl,
                                    checked: store.provider === prov && store.model === mdl })
                            }
                            function build() {
                                for (const o of dyn) o.isMenu ? removeMenu(o.obj) : removeItem(o.obj)
                                const made = []
                                win.sourceTree.forEach((p, i) => {
                                    if (!p.groups.length) {
                                        const it = item(sourceMenu, p.name, p.provider, "")
                                        insertItem(i, it); made.push({ isMenu: false, obj: it })
                                        return
                                    }
                                    const sub = srcSubMenu.createObject(sourceMenu,
                                        { title: p.name + (store.provider === p.provider ? "   •" : "") })
                                    sub.addItem(item(sub, "Mặc định", p.provider, ""))
                                    for (const g of p.groups) {
                                        if (g.items.length === 1) { sub.addItem(item(sub, g.items[0].full, p.provider, g.items[0].model)); continue }
                                        const on = store.provider === p.provider && g.items.some(x => x.model === store.model)
                                        const leaf = srcSubMenu.createObject(sub, { title: g.name + (on ? "   •" : "") })
                                        for (const x of g.items) leaf.addItem(item(leaf, x.label, p.provider, x.model))
                                        sub.addMenu(leaf)
                                    }
                                    insertMenu(i, sub); made.push({ isMenu: true, obj: sub })
                                })
                                dyn = made
                            }
                            MenuSeparator {}
                            Menu {
                                id: effortMenu
                                readonly property var prov: win.providers.find(x => x.id === store.provider)
                                title: "Mức suy nghĩ"
                                enabled: !!prov && !!prov.efforts
                                Repeater {
                                    model: [["", "Tự động"], ["low", "Nhanh"], ["medium", "Vừa"], ["high", "Kỹ"], ["xhigh", "Rất kỹ"], ["max", "Tối đa"]]
                                    MenuItem {
                                        required property var modelData
                                        text: modelData[1]
                                        checkable: true
                                        checked: store.effort === modelData[0]
                                        onTriggered: store.effort = modelData[0]
                                    }
                                }
                            }
                            MenuItem { text: "Cài đặt nguồn AI…"; onTriggered: win.page = "settings" }
                        }
                    }
                    Rectangle {
                        id: sendBtn
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 10
                        width: 32; height: 32; radius: 9
                        color: win.runId && win.chatId === win.runChat ? win.cText : (input.text.trim().length || attachModel.count) && !win.waiting ? win.cText : "#3a3a3a"
                        Label {
                            anchors.centerIn: parent
                            text: win.runId && win.chatId === win.runChat ? "■" : "↑"
                            color: win.cBg
                            font.pixelSize: 17
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.runId && win.chatId === win.runChat ? win.stopRun() : win.send(input.text)
                            ToolTip.visible: win.runId && win.chatId === win.runChat && containsMouse; ToolTip.text: "Dừng"
                            hoverEnabled: true
                        }
                    }
                }

                Item {
                    id: composerDock
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 24
                    width: Math.min(parent.width - 80, 760)
                    height: composer.height
                }
            }

            // ===== Khung xem tệp .md =====
            Rectangle {
                id: mdPane
                visible: win.page === "chat" && win.mdPath !== ""
                Layout.preferredWidth: Math.min(560, win.width * 0.4)
                Layout.fillHeight: true
                color: win.cSide
                radius: 16
                Rectangle { width: 16; height: parent.height; color: win.cSide }
                Rectangle { width: 1; height: parent.height; color: win.cBorder }
                Item {
                    id: mdHead
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: 22; anchors.rightMargin: 14
                    height: 56
                    Column {
                        anchors.left: parent.left; anchors.right: mdBtns.left; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Label { width: parent.width; text: win.baseName(win.mdPath); color: win.cText; font.pixelSize: 14; font.bold: true; elide: Text.ElideMiddle }
                        Label { width: parent.width; text: win.mdPath.replace(win.homePath, "~"); color: win.cMuted; font.pixelSize: 11; elide: Text.ElideMiddle }
                    }
                    Row {
                        id: mdBtns
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater {
                            model: [["Mở bằng ứng dụng", "open"], ["✕", "close"]]
                            Rectangle {
                                required property var modelData
                                width: bl.implicitWidth + 16; height: 28; radius: 7
                                color: bm.containsMouse ? win.cHover : "transparent"
                                Label { id: bl; anchors.centerIn: parent; text: modelData[0]; color: bm.containsMouse ? win.cText : win.cMuted; font.pixelSize: 12 }
                                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: modelData[1] === "open" ? Api.post("/open", { path: win.mdPath }, function () {}) : (win.mdPath = "") }
                            }
                        }
                    }
                }
                Rectangle { anchors.top: mdHead.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: win.cBorder }
                Flickable {
                    id: mdFlick
                    anchors.top: mdHead.bottom; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                    anchors.margins: 22; anchors.topMargin: 16
                    clip: true
                    contentHeight: mdView.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    TextEdit {
                        id: mdView
                        width: mdFlick.width - 10
                        text: win.mdText
                        textFormat: TextEdit.MarkdownText
                        color: win.cText; font.pixelSize: 14
                        wrapMode: TextEdit.Wrap; readOnly: true; selectByMouse: true; selectionColor: "#555555"
                        onTextChanged: mdFlick.contentY = 0
                        onLinkActivated: link => link.indexOf("http") === 0 ? Qt.openUrlExternally(link)
                                                 : win.openMd(link.charAt(0) === "/" ? link : win.mdPath.replace(/[^\/]*$/, "") + link)
                        HoverHandler { cursorShape: mdView.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                    }
                }
            }
        }
    }

    // ---- Nút thanh bên ----
    component SideButton: Rectangle {
        id: sb
        property string glyph: ""
        property string label: ""
        property bool highlighted: false
        readonly property bool hovered: mouse.containsMouse
        signal clicked()
        Layout.fillWidth: true
        height: 36
        radius: 9
        color: mouse.containsMouse ? win.cHover : (highlighted ? "#222222" : "transparent")
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10
            Label {
                visible: sb.glyph.length > 0
                text: sb.glyph
                color: win.cText
                font.pixelSize: 15
                Layout.preferredWidth: 16
                horizontalAlignment: Text.AlignHCenter
            }
            Label {
                text: sb.label
                color: win.cText
                font.pixelSize: 14
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sb.clicked()
        }
    }
}
