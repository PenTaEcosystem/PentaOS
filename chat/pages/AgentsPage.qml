// Agent Flow: tạo agent (vai trò, hướng dẫn, model, quyền), giao việc, và nối nhiều agent
// thành một flow chạy lần lượt (kết quả bước trước chuyển cho bước sau). Chạy ở cầu nối.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "../Db.js" as Db
import "../Api.js" as Api

Item {
    id: page
    property string tab: "agents"          // agents | flows | runs
    property var agents: []
    property var flows: []
    property var runs: []
    property string msg: ""

    // ----- agent đang sửa -----
    property string aId: ""
    property string aName: ""
    property string aRole: ""
    property string aProvider: ""
    property string aModel: ""
    property string aEffort: ""
    property var aTools: []
    property bool refining: false

    // ----- flow đang sửa -----
    property string fId: ""
    property string fName: ""
    property var fSteps: []                // [{agent: id, job: ""}]
    property bool designing: false         // AI đang thiết kế flow / thêm bước
    property string designNote: ""
    readonly property bool flowHasContent: fSteps.some(s => s.agent || s.job || (s.kind && s.kind !== "agent"))

    // ----- lần chạy đang xem -----
    property string runId: ""
    property var run: null

    readonly property var installed: win.providers.filter(p => p.installed)
    readonly property var aProv: win.providers.find(p => p.id === aProvider) || null
    readonly property var toolInfo: [
        { id: "read", label: "📂  Đọc tệp", tip: "Đọc và tìm tệp trên máy" },
        { id: "web", label: "🌐  Tìm trên web", tip: "Tìm kiếm và đọc trang web" },
        { id: "write", label: "✏️  Tạo / sửa tệp", tip: "Chỉ trong thư mục làm việc của agent" },
        { id: "desktop", label: "🖥  Mở app, đổi giao diện", tip: "Mở tệp/ứng dụng, đổi hình nền, sáng/tối" }
    ]

    function defaultProvider() {
        const c = installed.find(p => p.kind === "claude")
        return c ? c.id : (installed.length ? installed[0].id : "claude")
    }
    function reload() { agents = Db.agents(); flows = Db.flows(); runs = Db.runs() }
    function openAiSettings() { win.settingsTab = "general"; win.page = "settings" }
    function agentById(id) { return agents.find(a => a.id === id) }

    // ===== Agent =====
    function editAgent(a) {
        aId = a ? a.id : ""
        aName = a ? a.name : ""
        aRole = a ? (a.role || "") : ""
        nameField.text = aName
        roleField.text = aRole
        instr.text = a ? (a.instructions || "") : ""
        aProvider = a ? (a.provider || defaultProvider()) : defaultProvider()
        aModel = a ? (a.model || "") : ""
        aEffort = a ? (a.effort || "") : ""
        aTools = a ? (a.tools || []) : ["read"]
        goal.text = ""; taskField.text = ""
        msg = ""
        nameField.forceActiveFocus()
    }
    function currentAgent() {
        return { id: aId, name: nameField.text.trim() || "Agent", role: roleField.text.trim(), instructions: instr.text.trim(),
                 provider: aProvider, model: aModel, effort: aEffort, tools: aTools }
    }
    function saveAgent() {
        const a = Object.assign({}, agentById(aId) || {}, currentAgent())   // giữ dự án, icon do PentaFlow đặt
        aId = Db.saveAgent(a)
        msg = "Đã lưu agent " + a.name
        reload()
    }
    function toggleTool(t) { aTools = aTools.indexOf(t) >= 0 ? aTools.filter(x => x !== t) : aTools.concat([t]) }
    function refine() {
        refining = true
        msg = "AI đang viết lại hướng dẫn…"
        Api.post("/agent/refine", { agent: currentAgent(), goal: goal.text.trim() }, function (st, d) {
            page.refining = false
            if (st === 200 && d && d.text && d.text.indexOf("Lỗi") !== 0) {
                instr.text = d.text.trim()
                page.msg = "Đã tinh chỉnh hướng dẫn. Xem lại rồi bấm Lưu."
            } else page.msg = (d && d.text) || "Không tinh chỉnh được (cầu nối chưa chạy?)"
        }, 620000)
    }

    // ===== Flow =====
    function editFlow(f) {
        fId = f ? f.id : ""
        fName = f ? f.name : ""
        flowName.text = fName
        fSteps = f ? normSteps(f.steps) : [newStep("")]
        selNode = fSteps.length ? fSteps[0].id : ""
        flowTask.text = ""
        msg = ""
        designNote = ""
        Qt.callLater(diaView.reset)
    }
    // ----- flow dạng cây: mỗi bước {id, parent, label, mode, agent, job}; flow cũ (không id) = hàng thẳng -----
    property string selNode: ""
    readonly property var selStep: fSteps.find(x => x.id === selNode) || null
    readonly property int selIndex: fSteps.findIndex(x => x.id === selNode)
    readonly property var tree: layoutTree(fSteps)
    function newStep(parent) { return { id: Db.uid(), parent: parent, label: "", mode: "route", kind: "agent", merge: false, target: "",
                                        agent: agents.length ? agents[0].id : "", job: "" } }
    readonly property var kindInfo: ({ agent: "Agent", approve: "✋ Người duyệt", goto: "↩ Quay lại", end: "■ Kết thúc" })
    function stepNo(id) { return fSteps.findIndex(x => x.id === id) + 1 }
    function stepTitle(x) {
        if (!x) return ""
        const k = x.kind || "agent"
        if (k === "agent") { const a = agentById(x.agent); return (x.merge ? "⇣ Gộp · " : "") + (a ? a.name : "Chưa chọn agent") }
        return kindInfo[k]
    }
    function stepSub(x, nKids) {
        const k = x.kind || "agent"
        if (k === "goto") return x.target ? "về bước " + stepNo(x.target) + " · tối đa 3 lần" : "chưa chọn bước quay về"
        if (k === "end") return x.job || "Dừng flow tại đây"
        if (k === "approve") return nKids > 1 ? "⑂ theo quyết định duyệt" : (x.job || "Chờ người bấm Duyệt")
        if (nKids > 1) return x.mode === "all" ? "⑂ chạy tất cả nhánh" : "⑂ AI chọn 1 nhánh"
        return x.merge ? "nhận kết quả mọi nhánh" : (x.job || "Làm theo vai trò")
    }
    function ancestors(id) {
        const out = []; let x = fSteps.find(y => y.id === id)
        while (x && x.parent) { x = fSteps.find(y => y.id === x.parent); if (x) out.push(x) }
        return out
    }
    function normSteps(st) {
        st = JSON.parse(JSON.stringify(st || []))
        let prev = ""
        for (const x of st) {
            if (!x.id) { x.id = Db.uid(); x.parent = prev }
            x.parent = x.parent || ""; x.label = x.label || ""; x.mode = x.mode || "route"
            x.kind = x.kind || "agent"; x.merge = !!x.merge; x.target = x.target || ""
            prev = x.id
        }
        return st
    }
    function layoutTree(S) {
        const ids = {}, kids = {}, roots = [], pos = []
        S.forEach(x => ids[x.id] = true)
        S.forEach((x, i) => { const p = x.parent || ""; if (!p || !ids[p]) roots.push(i); else (kids[p] = kids[p] || []).push(i) })
        let col = 0, maxD = 0
        const from = {}
        // trả [x, độ sâu lớn nhất, các bước lá] của cây con
        function place(i, d, fixX) {
            maxD = Math.max(maxD, d)
            const all = kids[S[i].id] || []
            const ch = all.filter(c => !S[c].merge), mg = all.filter(c => S[c].merge)
            let x, deep = d, leaves = []
            if (!ch.length) { x = (fixX !== undefined && !mg.length) ? fixX : col++; leaves = [i] }
            else {
                const xs = []
                for (const c of ch) { const r = place(c, d + 1); xs.push(r[0]); deep = Math.max(deep, r[1]); leaves = leaves.concat(r[2]) }
                x = (xs[0] + xs[xs.length - 1]) / 2
            }
            pos[i] = { x: x, d: d }
            let lastLeaves = leaves
            for (const m of mg) {
                from[m] = lastLeaves.map(l => S[l].id)
                const r = place(m, deep + 1, x)
                deep = Math.max(deep, r[1]); lastLeaves = r[2]
            }
            return [x, deep, mg.length ? lastLeaves : leaves]
        }
        roots.forEach(r => place(r, 0))
        const items = []
        S.forEach((x, i) => {
            if (!pos[i]) return
            const sib = x.parent ? (kids[x.parent] || []).filter(c => !S[c].merge).length : 0
            items.push({ i: i, x: pos[i].x, d: pos[i].d, branch: !x.merge && sib > 1, from: from[i] || null })
        })
        const kidIds = {}, branchIds = {}
        for (const k in kids) { kidIds[k] = kids[k].map(i => S[i].id); branchIds[k] = kids[k].filter(i => !S[i].merge).map(i => S[i].id) }
        return { items: items, cols: Math.max(col, 1), rows: maxD + 1, kids: kidIds, branches: branchIds }
    }
    function isBranch(x) { return !!x.parent && !x.merge && (tree.branches[x.parent] || []).length > 1 }
    function setNode(id, key, val) {
        fSteps = fSteps.map(x => x.id === id ? Object.assign({}, x, { [key]: val }) : x)
    }
    function addChild(id) {
        if (fSteps.length >= 20) { msg = "Flow tối đa 20 bước."; return }
        const par = fSteps.find(x => x.id === id)
        if (par && (par.kind === "goto" || par.kind === "end")) { msg = "Bước quay lại / kết thúc không có bước sau."; return }
        const n = newStep(id)
        const sib = fSteps.filter(x => x.parent === id && !x.merge)
        if (par && par.kind === "approve") n.label = sib.length === 0 ? "duyệt" : sib.length === 1 ? "không duyệt" : "nhánh " + (sib.length + 1)
        else if (sib.length) n.label = "nhánh " + (sib.length + 1)
        // đang là bước sau duy nhất → thành nhánh 1
        let s = fSteps.map(x => (sib.length === 1 && x.id === sib[0].id && !x.label && !(par && par.kind === "approve"))
                                ? Object.assign({}, x, { label: "nhánh 1" }) : x)
        fSteps = s.concat([n])
        selNode = n.id
    }
    function removeNode(id) {
        const x = fSteps.find(y => y.id === id); if (!x) return
        const kids = fSteps.filter(y => y.parent === id)
        if (!x.parent && kids.length > 1) { msg = "Bước đầu đang chẻ nhánh: xóa bớt các nhánh trước."; return }
        if (fSteps.length === 1) { msg = "Flow cần ít nhất một bước."; return }
        // các bước con nối lên bước cha của bước bị xóa
        fSteps = fSteps.filter(y => y.id !== id).map(y => y.parent === id
            ? Object.assign({}, y, { parent: x.parent, label: kids.length === 1 ? x.label : y.label }) : y)
            .map(y => y.target === id ? Object.assign({}, y, { target: "" }) : y)
        selNode = x.parent || (fSteps[0] ? fSteps[0].id : "")
    }
    function modelName(m) { return m ? m.charAt(0).toUpperCase() + m.slice(1) : "" }
    // AI thiết kế flow (focus = "") hoặc thêm bước sau bước focus; tự tạo agent còn thiếu, tự chọn model tiết kiệm
    function designFlow(req, focus) {
        req = (req || "").trim()
        if (!req || designing) return
        designing = true
        designNote = focus ? "AI đang nghĩ bước tiếp theo…" : (flowHasContent ? "AI đang sửa flow…" : "AI đang thiết kế flow…")
        const cur = flowHasContent ? { name: flowName.text.trim(), steps: fSteps } : { steps: [] }
        Api.post("/flow/design", { request: req, current: cur, focus: focus || "",
                                   agents: agents.map(a => ({ id: a.id, name: a.name, role: a.role || "", model: a.model || "" })) },
                 function (st, d) {
            page.designing = false
            if (st !== 200 || !d || d.error || !d.steps) { page.designNote = (d && d.error) || "Không gọi được AI (cầu nối chưa chạy?)"; return }
            const prov = page.defaultProvider(), map = {}, made = []
            for (const a of d.agents || []) {
                map[a.key] = Db.saveAgent({ name: a.name, role: a.role, instructions: a.instructions, provider: prov,
                                            model: a.model, effort: "", tools: a.tools, modelWhy: a.why || "" })
                made.push(a.name + " (" + page.modelName(a.model) + ")")
            }
            page.reload()
            const steps = d.steps.map(x => Object.assign({}, x, { agent: map[x.agent] || x.agent }))
            if (d.focus) page.fSteps = page.normSteps(page.fSteps.concat(steps))
            else {
                page.fSteps = page.normSteps(steps)
                if (!cur.steps.length && d.name) flowName.text = d.name
                Qt.callLater(diaView.reset)
            }
            page.selNode = steps[0].id
            page.designNote = "✓ " + (d.focus ? "Đã thêm " + steps.length + " bước" : (d.summary || "Đã tạo " + steps.length + " bước"))
                              + (made.length ? "\nAgent mới: " + made.join(", ") : "")
                              + "\nXem sơ đồ, chỉnh nếu cần rồi bấm “Lưu flow”."
            aiAsk.text = ""; nextAsk.text = ""
        }, 620000)
    }
    function saveFlow() {
        fId = Db.saveFlow({ id: fId, name: flowName.text.trim() || "Flow", steps: fSteps })
        msg = "Đã lưu flow"
        reload()
    }

    // ===== Chạy =====
    function start(name, task, steps) {
        task = task.trim()
        if (!task) { msg = "Hãy viết việc cần làm trước."; return }
        const payload = []
        for (const s of steps) {
            const k = s.kind || "agent"
            const a = k === "agent" ? (typeof s.agent === "string" ? agentById(s.agent) : s.agent) : null
            if (k === "agent" && !a) { msg = "Bước " + (steps.indexOf(s) + 1) + " chưa chọn agent."; return }
            if (k === "goto" && !s.target) { msg = "Bước " + (steps.indexOf(s) + 1) + " (quay lại) chưa chọn bước quay về."; return }
            payload.push({ id: s.id || "", parent: s.parent || "", label: s.label || "", mode: s.mode || "route",
                           kind: k, merge: !!s.merge, target: s.target || "", agent: a || {}, job: s.job || "" })
        }
        if (!payload.length) { msg = "Flow chưa có bước nào."; return }
        Api.post("/flow/start", { name: name, task: task, steps: payload }, function (st, d) {
            if (st !== 200 || !d || !d.id) { page.msg = "Không chạy được (cầu nối chưa chạy?)"; return }
            const r = { id: d.id, name: name, task: task, status: "running", created: Date.now(),
                        steps: [] }
            Db.saveRun(r)
            page.msg = ""
            page.reload()
            page.openRun(r)
        })
    }
    function openRun(r) { run = r; runId = r.id; tab = "runs"; poll() }
    function poll() {
        if (!run || run.status !== "running") return
        const id = run.id
        Api.get("/flow/status?id=" + id, function (st, d) {
            if (!page.run || page.run.id !== id) return
            let r = page.run
            if (st === 200 && d) {
                // không đổi gì (vd đang chờ duyệt) → giữ nguyên, để ô góp ý không bị dựng lại
                if (d.status === r.status && JSON.stringify(d.steps) === JSON.stringify(r.steps)) return
                r = Object.assign({}, r, { status: d.status, steps: d.steps })
            }
            else if (st === 404) r = Object.assign({}, r, { status: "lost" })
            else return
            page.run = r
            if (r.status !== "running") { Db.saveRun(r); page.reload() }
        })
    }
    function finalOutput(r) {
        for (let i = r.steps.length - 1; i >= 0; i--) if (r.steps[i].output) return r.steps[i].output
        return ""
    }
    function toChat(r) {
        let body = ""
        if (r.steps.length > 1)
            for (const s of r.steps.slice(0, -1)) body += "**" + s.name + "**\n\n" + s.output + "\n\n---\n\n"
        body += (r.steps.length > 1 ? "**" + r.steps[r.steps.length - 1].name + " (kết quả cuối)**\n\n" : "") + finalOutput(r)
        win.importChat((r.name ? r.name + ": " : "") + r.task, [{ who: "user", body: r.task }, { who: "ai", body: body }])
    }

    // ===== Bộ mẫu =====
    function addTemplates() {
        const p = defaultProvider()
        const mk = (name, role, instructions, tools, model) => Db.saveAgent({ name: name, role: role, instructions: instructions,
                                                                              provider: p, model: model, effort: "", tools: tools })
        const r = mk("Nhà nghiên cứu", "Tìm và tổng hợp thông tin từ web",
                     "- Tìm 3–5 nguồn đáng tin cậy, ưu tiên nguồn chính thức và mới.\n- Tóm tắt ý chính bằng gạch đầu dòng, kèm link nguồn.\n- Nói rõ điều gì còn chưa chắc chắn.\n- Không bịa số liệu.",
                     ["web"], "sonnet")
        const w = mk("Người viết", "Viết bài, email, báo cáo rõ ràng, dễ đọc",
                     "- Viết tiếng Việt tự nhiên, câu ngắn, có tiêu đề và đoạn rõ ràng.\n- Giữ đúng thông tin được cung cấp, không thêm chi tiết không có nguồn.\n- Cuối bài có phần tóm tắt 2–3 câu.",
                     [], "sonnet")
        const v = mk("Người duyệt", "Kiểm tra lỗi, góp ý và hoàn thiện bản cuối",
                     "- Kiểm tra sự kiện, logic, chính tả và giọng văn.\n- Liệt kê ngắn các vấn đề tìm thấy.\n- Cuối cùng trả về bản đã sửa hoàn chỉnh.",
                     [], "haiku")
        mk("Trợ lý tệp", "Đọc, sắp xếp và tạo tệp trong thư mục làm việc",
           "- Đọc tệp được nhắc tới rồi mới làm.\n- Chỉ tạo/sửa tệp trong thư mục làm việc của mình.\n- Báo lại tên các tệp đã tạo hoặc sửa.",
           ["read", "write"], "sonnet")
        Db.saveFlow({ name: "Nghiên cứu → Viết → Duyệt", steps: [
            { agent: r, job: "Tìm và tổng hợp thông tin cho nhiệm vụ." },
            { agent: w, job: "Viết bài hoàn chỉnh từ bản tổng hợp." },
            { agent: v, job: "Duyệt và trả về bản cuối." }] })
        reload()
        msg = "Đã thêm 4 agent mẫu và 1 flow mẫu. Anh có thể sửa tùy ý."
    }

    Component.onCompleted: {
        reload()
        win.refreshProviders()
        // tiếp tục theo dõi lần chạy còn dang dở
        const r = runs.find(x => x.status === "running")
        if (r) { run = r; runId = r.id }
        if (agents.length) editAgent(agents[0]); else editAgent(null)
        if (flows.length) editFlow(flows[0]); else editFlow(null)
        // pentaai-toggle agents flows|runs : mở thẳng tab
        const args = Qt.application.arguments, i = args.indexOf("--")
        if (i >= 0 && ["agents", "flows", "runs"].indexOf(args[i + 3]) >= 0) tab = args[i + 3]
        if (tab === "runs" && !run && runs.length) openRun(runs[0])
    }
    Timer { interval: 1500; repeat: true; running: !!page.run && page.run.status === "running"; onTriggered: page.poll() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 40
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            Label { text: "Agent Flow"; color: win.cText; font.pixelSize: 30; font.family: win.serif }
            Row {
                spacing: 4
                Layout.alignment: Qt.AlignBottom
                Repeater {
                    model: [["agents", "Agent"], ["flows", "Flow"], ["runs", "Kết quả"]]
                    Rectangle {
                        required property var modelData
                        readonly property bool on: page.tab === modelData[0]
                        width: tl.implicitWidth + 28; height: 32; radius: 16
                        color: on ? win.cText : (tm.containsMouse ? win.cHover : "transparent")
                        border.color: on ? win.cText : win.cBorder
                        Label { id: tl; anchors.centerIn: parent; font.pixelSize: 13; color: parent.on ? win.cBg : win.cText
                                text: modelData[1] + (modelData[0] === "runs" && page.run && page.run.status === "running" ? "  ⟳" : "") }
                        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.tab = modelData[0] }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            PButton { visible: page.agents.length === 0; text: "＋ Thêm bộ mẫu"; onClicked: page.addTemplates() }
        }
        Label {
            text: page.tab === "agents" ? "Agent là một trợ lý có vai trò riêng: anh đặt tên, viết hướng dẫn, chọn model và quyền, rồi giao việc."
                : page.tab === "flows" ? "Flow nối nhiều agent: kết quả bước trước chuyển cho bước sau. Bấm ＋ để thêm bước hoặc chẻ nhánh (AI chọn nhánh, hoặc chạy tất cả)."
                : "Kết quả các lần giao việc và chạy flow."
            color: win.cMuted; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
        }
        Rectangle {
            visible: page.msg.length > 0
            Layout.fillWidth: true
            implicitHeight: msgText.implicitHeight + 18
            radius: 10; color: win.cField; border.color: win.cBorder
            Label { id: msgText; anchors.fill: parent; anchors.margins: 9; text: page.msg; color: win.cText; font.pixelSize: 13; wrapMode: Text.Wrap }
        }

        // ================= Tab Agent =================
        RowLayout {
            visible: page.tab === "agents"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 24

            ColumnLayout {
                Layout.preferredWidth: 260
                Layout.fillHeight: true
                spacing: 8
                PButton { text: "＋ Tạo agent"; primary: true; onClicked: page.editAgent(null) }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: page.agents
                    delegate: ListRow {
                        required property var modelData
                        width: ListView.view.width
                        letter: modelData.name.charAt(0)
                        title: modelData.name
                        sub: modelData.role || ""
                        on: modelData.id === page.aId
                        onClicked: page.editAgent(modelData)
                    }
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: Math.min(parent.width, 820)
                    spacing: 10

                    Label { text: page.aId ? "Sửa agent" : "Agent mới"; color: win.cText; font.pixelSize: 17; font.bold: true }
                    GridLayout {
                        columns: 2; columnSpacing: 10; rowSpacing: 8
                        Layout.fillWidth: true
                        PField { id: nameField; placeholderText: "Tên agent (vd: Nhà nghiên cứu)"; Layout.fillWidth: true }
                        PField { id: roleField; placeholderText: "Vai trò, 1 câu (vd: tìm và tổng hợp thông tin)"; Layout.fillWidth: true }
                    }

                    Label { text: "Hướng dẫn làm việc"; color: win.cMuted; font.pixelSize: 12; Layout.topMargin: 4 }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 150
                        radius: 10; color: win.cField
                        border.color: instr.activeFocus ? "#5a5a5a" : win.cBorder
                        ScrollView {
                            anchors.fill: parent; anchors.margins: 10
                            TextArea {
                                id: instr
                                placeholderText: "Agent nên làm gì, làm theo bước nào, trả kết quả dạng gì…\nChưa biết viết? Bấm ✧ AI tinh chỉnh để AI viết giúp."
                                placeholderTextColor: "#7a7a7a"; color: win.cText; font.pixelSize: 13
                                wrapMode: TextArea.Wrap; background: null; selectByMouse: true
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PField { id: goal; Layout.fillWidth: true; placeholderText: "Muốn agent giỏi hơn ở điểm nào? (tùy chọn, vd: trả lời ngắn hơn, có bảng)"
                                 onAccepted: if (!page.refining) page.refine() }
                        PButton { text: page.refining ? "Đang tinh chỉnh…" : "✧ AI tinh chỉnh"; enabled: !page.refining; onClicked: page.refine() }
                    }

                    Label { text: "Trợ lý AI chạy agent"; color: win.cMuted; font.pixelSize: 12; Layout.topMargin: 8 }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: win.providers
                            Pill {
                                required property var modelData
                                text: modelData.name + (modelData.kind === "api" ? " · API" : "") + (modelData.installed ? "" : " · chưa cài")
                                tip: modelData.installed ? "" : "Bấm để cài / đăng nhập trong Cài đặt"
                                opacity: modelData.installed ? 1 : 0.5
                                on: page.aProvider === modelData.id
                                onClicked: {
                                    if (!modelData.installed) { page.openAiSettings(); return }
                                    if (page.aProvider !== modelData.id) { page.aModel = ""; page.aEffort = "" }
                                    page.aProvider = modelData.id
                                }
                            }
                        }
                        Pill {
                            text: "+ API key / CLI riêng"
                            tip: "OpenAI, Gemini, OpenRouter, Groq, DeepSeek, Ollama… hoặc lệnh CLI của anh"
                            onClicked: page.openAiSettings()
                        }
                    }
                    Label {
                        visible: !!page.aProv && page.aProv.kind === "api" && page.aTools.length > 0
                        text: "Trợ lý API chỉ trả lời bằng chữ: quyền đọc/sửa tệp, tìm web, mở app không dùng được."
                        color: win.cMuted; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                    ModelPicker {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        provider: page.aProv
                        model: page.aModel
                        effort: page.aEffort
                        onModelPicked: m => page.aModel = m
                        onEffortPicked: e => page.aEffort = e
                    }

                    Label { text: "Quyền của agent"; color: win.cMuted; font.pixelSize: 12; Layout.topMargin: 8 }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: page.toolInfo
                            Pill {
                                required property var modelData
                                text: (on ? "✓ " : "") + modelData.label
                                tip: modelData.tip
                                on: page.aTools.indexOf(modelData.id) >= 0
                                onClicked: page.toggleTool(modelData.id)
                            }
                        }
                    }
                    Label {
                        text: (page.aProv && page.aProv.kind !== "claude" ? "Quyền chỉ áp dụng khi chạy bằng Claude Code.  " : "")
                              + "Thư mục làm việc: ~/PentaAI/Agents/" + (nameField.text.trim() || "Agent")
                        color: "#6a6a6a"; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 8
                        Layout.topMargin: 6
                        PButton { text: "Lưu agent"; primary: true; onClicked: page.saveAgent() }
                        PButton {
                            property bool armed: false
                            visible: page.aId.length > 0
                            text: armed ? "Bấm lần nữa để xóa" : "Xóa"; danger: false
                            onClicked: { if (!armed) { armed = true; return } armed = false; Db.deleteAgent(page.aId); page.reload(); page.editAgent(page.agents[0] || null) }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; Layout.topMargin: 10; height: 1; color: win.cBorder }
                    Label { text: "Giao việc"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 4 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PField { id: taskField; Layout.fillWidth: true; placeholderText: "Việc cần agent làm (vd: tóm tắt tin AI tuần này)"
                                 onAccepted: runBtn.clicked() }
                        PButton { id: runBtn; text: "▷ Giao việc"; primary: true
                                  onClicked: { const a = page.currentAgent(); page.start(a.name, taskField.text, [{ agent: a, job: "" }]) } }
                    }
                    Item { height: 20 }
                }
            }
        }

        // ================= Tab Flow =================
        RowLayout {
            visible: page.tab === "flows"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 24

            ColumnLayout {
                Layout.preferredWidth: 260
                Layout.fillHeight: true
                spacing: 8
                PButton { text: "＋ Tạo flow"; primary: true; onClicked: page.editFlow(null) }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: page.flows
                    delegate: ListRow {
                        required property var modelData
                        width: ListView.view.width
                        letter: "⛓"
                        title: modelData.name
                        sub: (modelData.steps || []).map(s => (s.kind && s.kind !== "agent") ? page.kindInfo[s.kind]
                                 : (page.agentById(s.agent) || { name: "?" }).name).join(" → ")
                             + ((modelData.steps || []).some(s => s.label) ? "  ⑂" : "")
                        on: modelData.id === page.fId
                        onClicked: page.editFlow(modelData)
                    }
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: Math.min(parent.width, 820)
                    spacing: 10

                    Label { visible: page.agents.length === 0; text: "Chưa có agent. Tạo agent ở tab Agent hoặc bấm “Thêm bộ mẫu”."
                            color: win.cText; font.pixelSize: 13 }
                    // ----- ✨ Nhờ AI tạo / sửa flow -----
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: aiCol.implicitHeight + 24
                        radius: 12; color: win.cField; border.color: page.designing ? win.cText : win.cBorder
                        ColumnLayout {
                            id: aiCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                            spacing: 8
                            Label { text: page.flowHasContent ? "✨ Nhờ AI sửa flow này" : "✨ Nhờ AI tạo flow"
                                    color: win.cText; font.pixelSize: 14; font.bold: true }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                PField { id: aiAsk; Layout.fillWidth: true; enabled: !page.designing
                                         placeholderText: page.flowHasContent ? "Muốn sửa thế nào? (vd: thêm bước sếp duyệt trước khi gửi)"
                                                                              : "Mô tả việc anh muốn tự động hóa…"
                                         onAccepted: page.designFlow(text, "") }
                                PButton { text: page.designing ? "Đang nghĩ…" : (page.flowHasContent ? "Sửa" : "Tạo flow"); primary: true
                                          enabled: !page.designing; onClicked: page.designFlow(aiAsk.text, "") }
                            }
                            Flow {
                                Layout.fillWidth: true; spacing: 6
                                visible: !page.designing
                                Label { text: "Gợi ý:"; color: win.cMuted; font.pixelSize: 12; height: 30; verticalAlignment: Text.AlignVCenter }
                                Repeater {
                                    model: page.flowHasContent
                                           ? ["Thêm bước sếp duyệt trước khi gửi", "Thêm nhánh xử lý khi lỗi", "Rút gọn, bỏ bước thừa"]
                                           : ["Chăm sóc khách hàng nhắn tin hỏi giá và khiếu nại",
                                              "Báo giá vật liệu xây dựng, có sếp duyệt trước khi gửi",
                                              "Viết bài marketing Facebook cho sản phẩm mới",
                                              "Lọc hồ sơ tuyển dụng và soạn thư mời phỏng vấn"]
                                    Pill { required property string modelData
                                           text: modelData.length > 34 ? modelData.slice(0, 32) + "…" : modelData; tip: modelData
                                           onClicked: { aiAsk.text = modelData; page.designFlow(modelData, "") } }
                                }
                            }
                            Label { visible: page.designNote.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap
                                    text: page.designNote; color: page.designNote.indexOf("✓") === 0 || page.designing ? win.cText : "#e5534b"
                                    font.pixelSize: 12 }
                            Label { visible: page.designing; text: "Thường mất 30–60 giây. AI tự tạo agent còn thiếu và chọn model vừa đủ để tiết kiệm."
                                    color: win.cMuted; font.pixelSize: 11 }
                        }
                    }

                    PField { id: flowName; Layout.fillWidth: true; placeholderText: "Tên flow (vd: Viết bài blog)" }

                    // ----- Sơ đồ flow: bấm ＋ dưới một bước để thêm bước sau; bấm thêm lần nữa là chẻ nhánh -----
                    RowLayout {
                        Layout.fillWidth: true; spacing: 6
                        Label { Layout.fillWidth: true; elide: Text.ElideRight; color: win.cMuted; font.pixelSize: 12
                                text: "Bấm ô để sửa · ＋ thêm bước / chẻ nhánh · lăn chuột: phóng to, thu nhỏ · kéo: di chuyển" }
                        Pill { text: "−"; tip: "Thu nhỏ"; onClicked: diaView.zoomBy(1 / 1.2) }
                        Pill { text: Math.round(diaView.zoom * 100) + "%"; tip: "Về 100%"; onClicked: diaView.reset() }
                        Pill { text: "＋"; tip: "Phóng to"; onClicked: diaView.zoomBy(1.2) }
                        Pill { text: "⤢ Vừa khung"; tip: "Thu cả sơ đồ vào khung"; onClicked: diaView.fit() }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 460
                        radius: 12; color: win.cBg; border.color: win.cBorder
                        clip: true
                    Flickable {
                        id: diaView
                        anchors.fill: parent; anchors.margins: 1
                        property real zoom: 1
                        readonly property int pad: 24
                        contentWidth: Math.max(width, dia.width * zoom + 2 * pad)
                        contentHeight: Math.max(height, dia.height * zoom + 2 * pad)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        // vị trí sơ đồ trong vùng cuộn khi zoom = z (căn giữa nếu nhỏ hơn khung)
                        function offX(z) { return Math.max(pad, (Math.max(width, dia.width * z + 2 * pad) - dia.width * z) / 2) }
                        // phóng to / thu nhỏ, giữ nguyên điểm (px, py) của khung nhìn dưới con trỏ
                        function zoomAt(z, px, py) {
                            z = Math.max(0.3, Math.min(2, z))
                            const u = (contentX + px - offX(zoom)) / zoom, v = (contentY + py - pad) / zoom
                            zoom = z
                            contentX = Math.max(0, Math.min(contentWidth - width, u * z + offX(z) - px))
                            contentY = Math.max(0, Math.min(contentHeight - height, v * z + pad - py))
                        }
                        function zoomBy(f) { zoomAt(zoom * f, width / 2, height / 2) }
                        function reset() { zoom = 1; contentY = 0; contentX = Math.max(0, (contentWidth - width) / 2) }
                        function fit() {
                            zoom = Math.max(0.3, Math.min(1, (width - 2 * pad) / Math.max(1, dia.width), (height - 2 * pad) / Math.max(1, dia.height)))
                            contentX = 0; contentY = 0
                        }
                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: (ev) => {
                                const dy = ev.angleDelta.y || ev.pixelDelta.y
                                if (dy) diaView.zoomAt(diaView.zoom * Math.pow(1.0015, dy), point.position.x, point.position.y)
                                ev.accepted = true
                            }
                        }
                        Item {
                            id: dia
                            readonly property int nw: 200
                            readonly property int nh: 64
                            readonly property int gx: 22
                            readonly property int rowH: 150
                            readonly property int top0: 26
                            scale: diaView.zoom
                            transformOrigin: Item.TopLeft
                            x: diaView.offX(diaView.zoom); y: diaView.pad
                            width: page.tree.cols * (nw + gx) - gx
                            height: page.tree.rows * rowH
                            function nx(it) { return it.x * (nw + gx) }
                            function ny(it) { return it.d * rowH + top0 }

                            Canvas {
                                id: lines
                                anchors.fill: parent
                                onPaint: {
                                    const c = getContext("2d"); c.reset()
                                    c.strokeStyle = win.cBorder; c.lineWidth = 1.5
                                    const T = page.tree, S = page.fSteps
                                    const pos = {}
                                    for (const it of T.items) pos[S[it.i].id] = it
                                    for (const it of T.items) {
                                        const x = S[it.i], cx = dia.nx(it) + dia.nw / 2, cy = dia.ny(it)
                                        if (x.kind !== "goto" && x.kind !== "end") {
                                            c.beginPath(); c.moveTo(cx, cy + dia.nh); c.lineTo(cx, cy + dia.nh + 10); c.stroke()
                                        }
                                        const srcs = it.from ? it.from.map(id => pos[id]).filter(Boolean) : [pos[x.parent || ""]].filter(Boolean)
                                        for (const par of srcs) {
                                            const px = dia.nx(par) + dia.nw / 2, sy = dia.ny(par) + dia.nh + (it.from ? 0 : 36)
                                            const my = it.from ? cy - 16 : sy + 10
                                            if (it.from) c.setLineDash([4, 4]); else c.setLineDash([])
                                            c.beginPath(); c.moveTo(px, sy); c.lineTo(px, my); c.lineTo(cx, my); c.lineTo(cx, cy); c.stroke()
                                        }
                                        c.setLineDash([])
                                    }
                                }
                                Connections { target: page; function onTreeChanged() { lines.requestPaint() } }
                                Component.onCompleted: requestPaint()
                            }

                            Repeater {
                                model: page.tree.items
                                Item {
                                    id: nd
                                    required property var modelData
                                    readonly property var st: page.fSteps[modelData.i] || ({})
                                    readonly property var ag: page.agentById(st.agent)
                                    readonly property int nKids: (page.tree.branches[st.id] || []).length
                                    readonly property bool leafOnly: st.kind === "goto" || st.kind === "end"
                                    x: dia.nx(modelData); y: dia.ny(modelData) - dia.top0
                                    width: dia.nw; height: dia.rowH

                                    // nhãn nhánh (AI chọn nhánh theo nhãn này)
                                    Rectangle {
                                        visible: nd.modelData.branch
                                        anchors.horizontalCenter: parent.horizontalCenter; y: 0
                                        height: 20; radius: 10; width: brl.implicitWidth + 16
                                        color: win.cBg; border.color: win.cBorder
                                        Label { id: brl; anchors.centerIn: parent; font.pixelSize: 11; color: win.cText
                                                text: nd.st.label ? "“" + nd.st.label + "”" : "nhánh (chưa đặt nhãn)" }
                                    }
                                    // ô bước
                                    Rectangle {
                                        y: dia.top0; width: dia.nw; height: dia.nh; radius: nd.leafOnly ? 32 : 12
                                        color: nm.containsMouse ? win.cHover : win.cField
                                        border.color: page.selNode === nd.st.id ? win.cText : win.cBorder
                                        border.width: page.selNode === nd.st.id ? 2 : 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 8
                                            Rectangle { width: 24; height: 24; radius: 12; color: "transparent"; border.color: win.cMuted
                                                        Label { anchors.centerIn: parent; text: nd.modelData.i + 1; color: win.cText; font.pixelSize: 11; font.bold: true } }
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 1
                                                Label { Layout.fillWidth: true; elide: Text.ElideRight; font.pixelSize: 13; font.bold: true
                                                        color: ((nd.st.kind || "agent") === "agent" && !nd.ag) || (nd.st.kind === "goto" && !nd.st.target) ? "#e5534b" : win.cText
                                                        text: page.stepTitle(nd.st) }
                                                Label { Layout.fillWidth: true; elide: Text.ElideRight; font.pixelSize: 11; color: win.cMuted
                                                        text: page.stepSub(nd.st, nd.nKids) }
                                            }
                                        }
                                        MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: page.selNode = nd.st.id }
                                        Rectangle {
                                            visible: !!nd.ag && !!nd.ag.model && (nd.st.kind || "agent") === "agent"
                                            anchors.right: parent.right; anchors.rightMargin: 10; y: -9
                                            height: 18; radius: 9; width: mdl.implicitWidth + 12
                                            color: win.cBg; border.color: win.cBorder
                                            Label { id: mdl; anchors.centerIn: parent; font.pixelSize: 10; color: win.cMuted
                                                    text: nd.ag ? page.modelName(nd.ag.model) : "" }
                                            MouseArea { id: mdm; anchors.fill: parent; hoverEnabled: true
                                                        ToolTip.visible: containsMouse && !!nd.ag && !!nd.ag.modelWhy; ToolTip.delay: 300
                                                        ToolTip.text: nd.ag && nd.ag.modelWhy ? "AI chọn: " + nd.ag.modelWhy : "" }
                                        }
                                    }
                                    // nút ＋: thêm bước sau / chẻ nhánh
                                    Rectangle {
                                        visible: !nd.leafOnly
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: dia.top0 + dia.nh + 12; width: 24; height: 24; radius: 12
                                        color: pm.containsMouse ? win.cText : win.cBg; border.color: win.cMuted
                                        Label { anchors.centerIn: parent; text: "＋"; font.pixelSize: 13
                                                color: pm.containsMouse ? win.cBg : win.cText }
                                        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: page.addChild(nd.st.id)
                                                    ToolTip.visible: containsMouse; ToolTip.delay: 300
                                                    ToolTip.text: nd.nKids === 0 ? "Thêm bước sau" : "Thêm nhánh mới" }
                                    }
                                }
                            }
                        }
                    }
                    }

                    // ----- Sửa bước đang chọn -----
                    Rectangle {
                        visible: !!page.selStep
                        Layout.fillWidth: true
                        implicitHeight: edCol.implicitHeight + 24
                        radius: 12; color: win.cField; border.color: win.cBorder
                        ColumnLayout {
                            id: edCol
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                            spacing: 8
                            Label { text: "Bước " + (page.selIndex + 1); color: win.cText; font.pixelSize: 14; font.bold: true }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Label { text: "Loại bước:"; color: win.cMuted; font.pixelSize: 12; height: 30; verticalAlignment: Text.AlignVCenter }
                                Repeater {
                                    model: [["agent", "Agent", "AI làm việc theo vai trò"],
                                            ["approve", "✋ Người duyệt", "Dừng chờ người bấm Duyệt / Không duyệt (máy tính hoặc điện thoại)"],
                                            ["goto", "↩ Quay lại", "Quay về một bước trước để làm lại (tối đa 3 lần)"],
                                            ["end", "■ Kết thúc", "Dừng flow ở nhánh này, kèm lời nhắn"]]
                                    Pill {
                                        required property var modelData
                                        visible: !!page.selStep && (!!page.selStep.parent || modelData[0] === "agent" || modelData[0] === "approve")
                                        text: modelData[1]; tip: modelData[2]
                                        on: !!page.selStep && (page.selStep.kind || "agent") === modelData[0]
                                        onClicked: {
                                            if ((modelData[0] === "goto" || modelData[0] === "end") && (page.tree.kids[page.selNode] || []).length) {
                                                page.msg = "Bước này đang có bước sau: xóa các bước sau trước."; return }
                                            page.setNode(page.selNode, "kind", modelData[0])
                                        }
                                    }
                                }
                                Pill {
                                    visible: !!page.selStep && (page.selStep.kind || "agent") === "agent" && !!page.selStep.parent
                                             && (page.fSteps.find(x => x.id === page.selStep.parent) || {}).mode === "all"
                                    text: (page.selStep && page.selStep.merge ? "✓ " : "") + "⇣ Bước gộp"
                                    tip: "Chạy sau khi mọi nhánh song song xong, nhận kết quả của tất cả"
                                    onClicked: page.setNode(page.selNode, "merge", !page.selStep.merge)
                                }
                            }
                            Flow {
                                visible: !!page.selStep && page.selStep.kind === "goto"
                                Layout.fillWidth: true
                                spacing: 6
                                Label { text: "Quay về:"; color: win.cMuted; font.pixelSize: 12; height: 30; verticalAlignment: Text.AlignVCenter }
                                Repeater {
                                    model: page.selStep && page.selStep.kind === "goto" ? page.ancestors(page.selNode).filter(x => (x.kind || "agent") === "agent") : []
                                    Pill {
                                        required property var modelData
                                        text: "Bước " + page.stepNo(modelData.id) + " · " + page.stepTitle(modelData)
                                        on: page.selStep.target === modelData.id
                                        onClicked: page.setNode(page.selNode, "target", modelData.id)
                                    }
                                }
                            }
                            Flow {
                                visible: !!page.selStep && (page.selStep.kind || "agent") === "agent"
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: page.agents
                                    Pill {
                                        required property var modelData
                                        text: modelData.name
                                        on: !!page.selStep && page.selStep.agent === modelData.id
                                        onClicked: page.setNode(page.selNode, "agent", modelData.id)
                                    }
                                }
                            }
                            PField {
                                visible: !!page.selStep && page.selStep.kind !== "goto"
                                Layout.fillWidth: true
                                text: page.selStep ? (page.selStep.job || "") : ""
                                placeholderText: !page.selStep ? "" : page.selStep.kind === "approve" ? "Lời nhắn cho người duyệt (vd: Sếp xem giá trước khi gửi khách)"
                                               : page.selStep.kind === "end" ? "Lời nhắn khi kết thúc (vd: Chuyển cho nhân viên trực)"
                                               : "Việc của bước này (tùy chọn, vd: lập báo giá từ yêu cầu của khách)"
                                onEditingFinished: if (page.selStep && text !== (page.selStep.job || "")) page.setNode(page.selNode, "job", text)
                            }
                            PField {
                                visible: !!page.selStep && page.isBranch(page.selStep)
                                Layout.fillWidth: true
                                text: page.selStep ? (page.selStep.label || "") : ""
                                placeholderText: (page.fSteps.find(x => x.id === (page.selStep ? page.selStep.parent : "")) || {}).kind === "approve"
                                                 ? "Nhãn: duyệt / không duyệt" : "Nhãn nhánh: AI chọn nhánh theo nhãn này (vd: hỏi giá, kỹ thuật, khác, lỗi)"
                                onEditingFinished: if (page.selStep && text !== (page.selStep.label || "")) page.setNode(page.selNode, "label", text.trim())
                            }
                            RowLayout {
                                visible: !!page.selStep && (page.selStep.kind || "agent") === "agent" && (page.tree.branches[page.selNode] || []).length > 1
                                spacing: 6
                                Label { text: "Khi có nhiều nhánh:"; color: win.cMuted; font.pixelSize: 12 }
                                Pill { text: "AI chọn 1 nhánh"; on: !!page.selStep && page.selStep.mode !== "all"
                                       tip: "AI đọc kết quả rồi chọn đúng một nhánh theo nhãn"
                                       onClicked: page.setNode(page.selNode, "mode", "route") }
                                Pill { text: "Chạy tất cả nhánh"; on: !!page.selStep && page.selStep.mode === "all"
                                       tip: "Mọi nhánh chạy song song, cùng nhận kết quả của bước này"
                                       onClicked: page.setNode(page.selNode, "mode", "all") }
                            }
                            Label {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.cMuted; font.pixelSize: 11
                                text: "Mẹo: nhánh có nhãn “khác” chạy khi không khớp nhãn nào · nhánh nhãn “lỗi” chạy khi bước này bị lỗi."
                            }
                            // ✨ AI thêm bước sau bước này: bấm gợi ý hoặc nói một câu
                            ColumnLayout {
                                visible: !!page.selStep && page.selStep.kind !== "goto" && page.selStep.kind !== "end"
                                Layout.fillWidth: true; spacing: 6
                                Rectangle { Layout.fillWidth: true; height: 1; color: win.cBorder }
                                Label { text: "✨ AI thêm bước sau bước này"; color: win.cText; font.pixelSize: 13; font.bold: true }
                                Flow {
                                    Layout.fillWidth: true; spacing: 6
                                    visible: !page.designing
                                    Repeater {
                                        model: !page.selStep ? []
                                               : (page.selStep.ideas && page.selStep.ideas.length) ? page.selStep.ideas
                                               : page.selStep.kind === "approve" ? ["Không duyệt thì quay lại làm lại", "Duyệt xong thì gửi cho khách"]
                                               : ["Thêm người duyệt kết quả", "Gửi kết quả cho khách", "Nếu lỗi thì báo cho tôi"]
                                        Pill { required property string modelData; text: "＋ " + modelData
                                               onClicked: page.designFlow(modelData, page.selNode) }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    PField { id: nextAsk; Layout.fillWidth: true; enabled: !page.designing
                                             placeholderText: "Hoặc nói bước tiếp theo (vd: nếu khách đồng ý thì tạo đơn hàng)"
                                             onAccepted: page.designFlow(text, page.selNode) }
                                    PButton { text: page.designing ? "Đang nghĩ…" : "✨ Thêm"; enabled: !page.designing
                                              onClicked: page.designFlow(nextAsk.text, page.selNode) }
                                }
                                Label { visible: page.designing || page.designNote.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap
                                        text: page.designNote; color: win.cMuted; font.pixelSize: 11 }
                            }
                            RowLayout {
                                spacing: 8
                                PButton { text: "＋ Bước sau / nhánh"; visible: !!page.selStep && page.selStep.kind !== "goto" && page.selStep.kind !== "end"
                                          onClicked: page.addChild(page.selNode) }
                                PButton { text: "Xóa bước"; onClicked: page.removeNode(page.selNode) }
                            }
                        }
                    }

                    RowLayout {
                        spacing: 8
                        PButton { text: "Lưu flow"; primary: true; onClicked: page.saveFlow() }
                        PButton {
                            property bool armed: false
                            visible: page.fId.length > 0
                            text: armed ? "Bấm lần nữa để xóa" : "Xóa flow"; danger: false
                            onClicked: { if (!armed) { armed = true; return } armed = false; Db.deleteFlow(page.fId); page.reload(); page.editFlow(page.flows[0] || null) }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; Layout.topMargin: 10; height: 1; color: win.cBorder }
                    Label { text: "Chạy flow"; color: win.cText; font.pixelSize: 17; font.bold: true; Layout.topMargin: 4 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PField { id: flowTask; Layout.fillWidth: true; placeholderText: "Nhiệm vụ chung (vd: bài viết về xu hướng AI 2027 cho blog công ty)"
                                 onAccepted: flowRun.clicked() }
                        PButton { id: flowRun; text: "▷ Chạy flow"; primary: true
                                  onClicked: page.start(flowName.text.trim() || "Flow", flowTask.text, page.fSteps) }
                    }
                    Item { height: 20 }
                }
            }
        }

        // ================= Tab Kết quả =================
        RowLayout {
            visible: page.tab === "runs"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 24

            ListView {
                Layout.preferredWidth: 260
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: page.runs
                delegate: ListRow {
                    required property var modelData
                    width: ListView.view.width
                    letter: ({ running: "⟳", done: "✓", stopped: "□" })[modelData.status] || "!"
                    title: modelData.task
                    sub: (modelData.name || "") + " · " + new Date(modelData.created).toLocaleString(Qt.locale("vi_VN"), "dd/MM HH:mm")
                    on: modelData.id === page.runId
                    onClicked: page.openRun(page.run && page.run.id === modelData.id ? page.run : modelData)
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: Math.min(parent.width, 860)
                    spacing: 12

                    Label { visible: !page.run; text: "Chưa có kết quả. Giao việc cho một agent hoặc chạy một flow."
                            color: win.cMuted; font.pixelSize: 14 }
                    Label { visible: !!page.run; text: page.run ? page.run.task : ""; color: win.cText; font.pixelSize: 18
                            wrapMode: Text.Wrap; Layout.fillWidth: true }
                    RowLayout {
                        visible: !!page.run
                        spacing: 8
                        Label {
                            text: !page.run ? "" : ({ running: "Đang chạy…", done: "Xong", stopped: "Đã dừng", lost: "Mất kết nối với cầu nối (đã khởi động lại?)" })[page.run.status] || page.run.status
                            color: page.run && page.run.status === "done" ? win.cText : win.cMuted; font.pixelSize: 13
                        }
                        Item { width: 10 }
                        PButton { visible: !!page.run && page.run.status === "running"; text: "□ Dừng"; danger: false
                                  onClicked: Api.post("/flow/stop", { id: page.run.id }) }
                        PButton { visible: !!page.run && page.run.status !== "running"; text: "Mở trong chat để hỏi tiếp"; primary: true
                                  onClicked: page.toChat(page.run) }
                        PButton { visible: !!page.run && page.run.status !== "running"; text: "Chép kết quả"
                                  onClicked: { clipBuf.text = page.finalOutput(page.run); clipBuf.selectAll(); clipBuf.copy(); page.msg = "Đã chép kết quả cuối" } }
                        PButton { visible: !!page.run && page.run.status !== "running"; text: "Xóa"; danger: false
                                  onClicked: { Db.deleteRun(page.run.id); page.run = null; page.runId = ""; page.reload() } }
                    }
                    Repeater {
                        model: page.run ? page.run.steps : []
                        Rectangle {
                            id: rs
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: rsCol.implicitHeight + 24
                            radius: 12; color: win.cField
                            border.color: modelData.status === "run" ? win.cText : win.cBorder
                            ColumnLayout {
                                id: rsCol
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                                spacing: 6
                                RowLayout {
                                    spacing: 8
                                    Label { text: ({ wait: "◌", run: "⟳", done: "✓", error: "✕", stopped: "□", ask: "✋" })[rs.modelData.status] || "·"
                                            color: rs.modelData.status === "wait" ? win.cMuted : win.cText
                                            font.pixelSize: 16
                                            RotationAnimation on rotation { running: rs.modelData.status === "run"; from: 0; to: 360; duration: 1200; loops: Animation.Infinite }
                                    }
                                    Label { text: (rs.index + 1) + ". " + rs.modelData.name + (rs.modelData.route ? "   → chọn nhánh “" + rs.modelData.route + "”" : ""); color: win.cText; font.pixelSize: 14; font.bold: true }
                                    Label { text: rs.modelData.job ? "· " + rs.modelData.job : ""; color: win.cMuted; font.pixelSize: 12
                                            elide: Text.ElideRight; Layout.fillWidth: true }
                                    Label { text: rs.modelData.secs ? rs.modelData.secs + " giây" : (rs.modelData.status === "run" ? "đang làm…" : ""); color: "#6a6a6a"; font.pixelSize: 11 }
                                }
                                RowLayout {
                                    visible: rs.modelData.status === "ask" && !!page.run && page.run.status === "running"
                                    Layout.fillWidth: true
                                    spacing: 8
                                    PField { id: askNote; Layout.fillWidth: true; placeholderText: "Góp ý (tùy chọn, vd: giảm 5% rồi gửi lại)" }
                                    PButton { text: "✓ Duyệt"; primary: true
                                              onClicked: Api.post("/flow/answer", { id: page.run.id, node: rs.modelData.node, ok: true, note: askNote.text }) }
                                    PButton { text: "✕ Không duyệt"
                                              onClicked: Api.post("/flow/answer", { id: page.run.id, node: rs.modelData.node, ok: false, note: askNote.text }) }
                                }
                                TextEdit {
                                    visible: rs.modelData.output.length > 0
                                    Layout.fillWidth: true
                                    text: rs.modelData.output
                                    textFormat: TextEdit.MarkdownText
                                    readOnly: true; selectByMouse: true
                                    wrapMode: TextEdit.Wrap
                                    color: win.cText; font.pixelSize: 14
                                    selectionColor: "#4a4a4a"
                                }
                            }
                        }
                    }
                    Item { height: 20 }
                }
            }
        }
    }
    TextEdit { id: clipBuf; visible: false }

    component Pill: Rectangle {
        id: pl
        property string text
        property string tip: ""
        property bool on: false
        signal clicked()
        implicitWidth: plt.implicitWidth + 24; implicitHeight: 30; radius: 15
        color: on ? win.cText : (plm.containsMouse ? win.cHover : "transparent")
        border.color: on ? win.cText : win.cBorder
        Label { id: plt; anchors.centerIn: parent; text: pl.text; font.pixelSize: 12; color: pl.on ? win.cBg : win.cText }
        MouseArea { id: plm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.clicked()
                    ToolTip.visible: containsMouse && pl.tip.length > 0; ToolTip.delay: 400; ToolTip.text: pl.tip }
    }
    component ListRow: Rectangle {
        id: lr
        property string letter
        property string title
        property string sub
        property bool on: false
        signal clicked()
        height: 54; radius: 10
        color: on ? "#222222" : (lrm.containsMouse ? win.cHover : "transparent")
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
            Rectangle { width: 30; height: 30; radius: 15; color: "transparent"; border.color: lr.on ? win.cText : win.cMuted
                        Label { anchors.centerIn: parent; text: lr.letter; font.pixelSize: 13; font.bold: true; color: win.cText } }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Label { text: lr.title; color: win.cText; font.pixelSize: 14; elide: Text.ElideRight; Layout.fillWidth: true }
                Label { visible: text.length > 0; text: lr.sub; color: "#6a6a6a"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
            }
        }
        MouseArea { id: lrm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lr.clicked() }
    }
}
