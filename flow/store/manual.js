// Chế độ "Tự vẽ": thêm, sửa, xóa từng bước bằng tay, không gọi AI (không tốn token).
let mode = localStorage.getItem("pf-mode") === "tay" ? "tay" : "ai"
const stepById = id => F.steps.find(s => s.id === id)
const normKids = id => (tree().kids[id] || []).filter(k => !k.merge)
function ancestors(id) {            // từ bước này ngược về bước đầu
  const out = []; let s = stepById(id)
  while (s && !out.includes(s)) { out.push(s); s = stepById(s.parent) }
  return out
}
function setMode(m) {
  if (busy) return toast("AI đang vẽ, đợi một chút rồi đổi nhé")
  mode = m; localStorage.setItem("pf-mode", m); closeMenu(); applyMode(); renderAI()
}
function applyMode() {
  for (const x of $("mode").children) x.classList.toggle("on", x.dataset.m === mode)
  for (const id of ["chat", "chips", "compose"]) $(id).hidden = mode === "tay"
  $("manual").hidden = mode !== "tay"; if (mode === "tay") $("ctx").hidden = true
}

const ADD = { agent: ["🤖", "Agent"], approve: ["✋", "Người duyệt"], choose: ["☰", "Người chọn"], goto: ["↩", "Quay lại bước trước"], end: ["■", "Kết thúc"], merge: ["⇣", "Gộp các nhánh"] }
function addable(s) {               // các loại bước thêm được sau s
  if (!s) return ["agent", "approve", "choose"]
  const k = kindOf(s), kids = normKids(s.id)
  if (k === "goto" || k === "end") return []
  if (k === "approve" && kids.length >= 2) return []
  const out = ["agent", "approve", "choose", "goto", "end"]
  if (k === "agent" && s.mode === "all" && kids.length > 1 && !(tree().kids[s.id] || []).some(x => x.merge)) out.push("merge")
  return out
}
function addStep(type, parentId, agentId) {
  closeMenu()
  const par = stepById(parentId), kids = par ? normKids(par.id) : []
  if (!par && F.steps.length) return toast("Flow chỉ có một bước đầu. Bấm ＋ trên một bước để thêm tiếp.")
  const s = { id: "s" + Date.now().toString(36) + F.steps.length, parent: par ? par.id : "", kind: type === "merge" ? "agent" : type, mode: "route",
              label: "", agent: agentId || "", job: "", target: "" }
  if (type === "merge") s.merge = true
  else if (par && kindOf(par) === "approve") s.label = kids.some(k => fold(k.label) === "khong duyet") || !kids.length ? "Duyệt" : "Không duyệt"
  else if (kids.length) {           // rẽ nhánh: nhánh nào cũng phải có tên thì AI mới chọn được
    kids.forEach((k, i) => { if (!k.label) k.label = "Trường hợp " + (i + 1) })
    s.label = "Trường hợp " + (kids.length + 1)
  }
  if (type === "goto") { const an = ancestors(par.id); s.target = (kindOf(par) === "approve" && an[1] || an[0]).id }
  F.steps.push(s)
  if (!par) s.pos = { x: 0, y: 0 }
  else if (s.merge) {
    const under = F.steps.filter(x => x !== s && x.pos && ancestors(x.id).includes(par))
    s.pos = { x: Math.max(...under.map(x => x.pos.x)) + W + GX, y: par.pos.y }
  } else { s.pos = { x: par.pos.x + W + GX, y: par.pos.y }; placeNear([s.id]) }
  dirty(true); selectNode(s.id); par ? reveal(s) : setView(1)
}
function reveal(s) {                // bước mới nằm ngoài khung thì kéo sơ đồ vừa đủ để thấy
  const r = $("vp").getBoundingClientRect(), x = s.pos.x * view.s + view.x, y = s.pos.y * view.s + view.y, w = (W + 40) * view.s, h = (H + 60) * view.s
  if (x + w > r.width) view.x -= x + w - r.width; if (x < 20) view.x += 20 - x
  if (y + h > r.height) view.y -= y + h - r.height; if (y < 20) view.y += 20 - y
  applyView()
}
async function deleteStep(id) {
  const s = stepById(id), kids = tree().kids[id] || []
  if (kids.length > 1) return toast("Bước này đang có nhiều nhánh. Xóa bớt nhánh phía sau trước nhé.")
  if (!s.parent && kids[0] && ["goto", "end"].includes(kindOf(kids[0]))) return toast("Xóa bước phía sau trước nhé.")
  if (!(await ask("Xóa bước " + stepNo(id) + "?", "“" + title(s) + "” sẽ bị bỏ khỏi sơ đồ" + (kids.length ? ", bước sau được nối vào bước trước." : "."), "Xóa bước"))) return
  for (const k of kids) { k.parent = s.parent; k.label = s.label; k.merge = s.merge }
  F.steps = F.steps.filter(x => x !== s)
  for (const g of F.steps) if (g.target === id) { const an = ancestors(g.parent); g.target = an.length ? an[an.length - 1].id : "" }
  dirty(true); selectNode("")
}

// ---------- menu của nút ＋ ----------
function closeMenu() { $("menu").hidden = true }
function openMenu(x, y, id) {
  const list = addable(stepById(id))
  if (!list.length) return toast("Bước duyệt đã có đủ hai nhánh Duyệt và Không duyệt.")
  $("menu").innerHTML = list.map(t => `<button data-t="${t}">${ADD[t][0]} ${ADD[t][1]}</button>`).join("") + `<button data-t="store">🏪 Agent từ Store…</button>`
  for (const b of $("menu").children) b.onclick = () => b.dataset.t === "store" ? (closeMenu(), openStore(a => addStep("agent", id, a))) : addStep(b.dataset.t, id)
  $("menu").hidden = false
  const r = $("menu").getBoundingClientRect()
  $("menu").style.left = Math.min(x, innerWidth - r.width - 10) + "px"; $("menu").style.top = Math.min(y, innerHeight - r.height - 10) + "px"
}
window.addEventListener("mousedown", e => { if (!e.target.closest("#menu") && !e.target.closest(".plus")) closeMenu() })

// ---------- bảng sửa bước ----------
function problems() {
  return F.steps.map(s => {
    const k = kindOf(s), kids = normKids(s.id), labels = kids.map(x => fold(x.label).trim())
    if (k === "agent" && !agentById(s.agent)) return [s, "chưa chọn agent"]
    if (k === "goto" && !ancestors(s.parent).some(x => x.id === s.target)) return [s, "chưa chọn bước để quay lại"]
    if (k === "agent" && kids.length > 1 && s.mode !== "all" && (labels.includes("") || new Set(labels).size < labels.length)) return [s, "các nhánh phía sau cần tên, không trùng nhau"]
    if (k === "choose" && !s.parent && kids.length < 2) return [s, "đứng đầu flow thì cần từ 2 nhánh phía sau để chọn"]
    if (k === "choose" && kids.length > 1 && (labels.includes("") || new Set(labels).size < labels.length)) return [s, "mỗi lựa chọn cần tên riêng"]
  }).filter(Boolean)
}
function stepSet(k, v, redraw) { const s = stepById(sel); if (!s) return; s[k] = v; dirty(true); render(); if (redraw) renderAI() }
function renderManual() {
  const el = $("manual"), s = stepById(sel)
  const addBtns = id => `<div class="pills">${addable(stepById(id)).map(t => `<button class="pill" onclick="addStep('${t}', '${esc(id)}')">${ADD[t][0]} ${ADD[t][1]}</button>`).join("")}
    ${addable(stepById(id)).length ? `<button class="pill" onclick="openStore(a => addStep('agent', '${esc(id)}', a))">🏪 Từ Store</button>` : ""}</div>`
  if (!F.steps.length) { el.innerHTML = `<div class="muted">Tự vẽ không gọi AI nên không tốn token.</div><label class="f">Thêm bước đầu tiên</label>${addBtns("")}`; return }
  if (!s) {
    const bad = problems()
    el.innerHTML = `<div class="muted">Bấm một bước để sửa. Bấm ＋ trên bước để thêm bước sau nó; thêm hai bước sau cùng một bước là rẽ nhánh.</div>
      <label class="f">Kiểm tra flow</label>` + (bad.length ? bad.map(([x, t]) => `<button class="pb" data-id="${esc(x.id)}">⚠ Bước ${stepNo(x.id)}: ${esc(t)}</button>`).join("")
        : `<div style="color:var(--ok);font-size:13px">✓ ${F.steps.length} bước, không thiếu gì</div>`)
    el.querySelectorAll(".pb").forEach(b => b.onclick = () => { selectNode(b.dataset.id); reveal(stepById(b.dataset.id)) })
    return
  }
  const k = kindOf(s), par = stepById(s.parent), kids = normKids(s.id)
  const JOB = { agent: ["Việc ở bước này", "vd: Soạn báo giá từ yêu cầu của khách. Để trống thì làm theo vai trò."], approve: ["Lời nhắc người duyệt", "vd: Kiểm tra giá và chiết khấu"], choose: ["Câu hỏi khi chọn", "vd: Gửi báo giá nào?"], end: ["Lời nhắn khi kết thúc", "vd: Đã xong"] }[k]
  el.innerHTML = `<div class="mh"><div><span class="muted">Bước ${stepNo(s.id)}</span><b>${KIND[k][0]} ${esc(s.merge ? "Gộp các nhánh" : KIND[k][1])}</b></div>
      <button class="sm" onclick="selectNode('')" title="Bỏ chọn">✕</button></div>
    ${k === "agent" ? `<div class="ctx"><div class="tx">${agentRows(s)}</div></div>` : ""}
    ${JOB ? `<label class="f">${JOB[0]}</label><textarea rows="4" id="mJob" placeholder="${esc(JOB[1])}">${esc(s.job || "")}</textarea>` : ""}
    ${k === "goto" ? `<label class="f">Quay lại bước nào</label><select id="mTarget"><option value="">— chọn bước —</option>${ancestors(s.parent).reverse().map(a =>
        `<option value="${esc(a.id)}" ${a.id === s.target ? "selected" : ""}>${stepNo(a.id)}. ${esc(title(a))}</option>`).join("")}</select><div class="muted" style="margin-top:6px">Làm lại tối đa 3 lần.</div>` : ""}
    ${par && !s.merge ? `<label class="f">${kindOf(par) === "approve" ? "Đi nhánh này khi" : kindOf(par) === "choose" ? "Lựa chọn này" : "Tên nhánh"}</label>` + (kindOf(par) === "approve"
        ? `<div class="pills">${["Duyệt", "Không duyệt"].map(l => `<button class="pill ${fold(s.label) === fold(l) ? "on" : ""}" onclick="stepSet('label', '${l}', true)">${l}</button>`).join("")}</div>`
        : `<input id="mLabel" maxlength="40" value="${esc(s.label || "")}" placeholder="vd: khách đồng ý"><div class="muted" style="margin-top:6px">Chỉ cần khi rẽ nhánh. Gõ “lỗi” để chạy khi bước trước bị lỗi.</div>`) : ""}
    ${k === "choose" ? `<div class="muted" style="margin-top:6px">${kids.length > 1 ? "Mỗi nhánh phía sau là một lựa chọn." : par ? "Danh sách do bước trước tự đưa ra. Muốn lựa chọn cố định thì thêm từ 2 nhánh phía sau." : "Đứng đầu flow thì cần từ 2 nhánh phía sau, mỗi nhánh là một lựa chọn."}</div>` : ""}
    ${k === "agent" && kids.length > 1 ? `<label class="f">Khi có nhiều nhánh phía sau</label><div class="pills">
        <button class="pill ${s.mode === "all" ? "" : "on"}" onclick="stepSet('mode', 'route', true)">AI chọn 1 nhánh</button>
        <button class="pill ${s.mode === "all" ? "on" : ""}" onclick="stepSet('mode', 'all', true)">Chạy song song tất cả</button></div>` : ""}
    ${addable(s).length ? `<label class="f">Thêm bước sau bước này</label>${addBtns(s.id)}` : ""}
    <div style="margin-top:22px"><button class="sm" onclick="deleteStep('${esc(s.id)}')">🗑 Xóa bước</button></div>`
  if ($("mJob")) $("mJob").oninput = e => stepSet("job", e.target.value)
  if ($("mLabel")) $("mLabel").oninput = e => stepSet("label", e.target.value.trim())
  if ($("mTarget")) $("mTarget").onchange = e => stepSet("target", e.target.value)
}
applyMode()
