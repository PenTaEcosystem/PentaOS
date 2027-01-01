// Store Agent: xem mẫu theo phòng ban, chọn skill, bỏ vào giỏ rồi "lưu vào dự án" như bước thanh toán.
// Mẫu nằm trong catalog.json, KHÔNG ở trong kho agent: AI vẽ flow chỉ thấy agent đã lưu vào dự án.
const SKILL_H = "## Kỹ năng: ", FULL_H = "## Bản gốc đầy đủ (tiếng Anh)"
const COMMON = () => CAT.common || ""
let CAT = { departments: [], skills: [], agents: [] }, cart = [], stInd = "", stTeam = "", stSrc = "", stThen = null
const SRC = [["", "Tất cả nguồn"], ["vi", "🇻🇳 Bản gọn tiếng Việt"], ["agency-agents", "agency-agents"], ["ECC", "ECC"]]
const fromSrc = (t, k) => !k || (k === "vi" ? t.vi : t.src.startsWith(k + "/"))
const fold = t => String(t || "").normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/đ/gi, "d").toLowerCase()
const skillById = id => CAT.skills.find(s => s.id === id)
const deptById = id => CAT.departments.find(i => i.id === id) || { name: "Chưa xếp phòng", icon: "📁", color: "#8a94a3", teams: [] }
const tokens = n => Math.round(n / 3 / 100) * 100 || 100         // ước lượng thô: khoảng 3 ký tự một token
const num = n => n.toLocaleString("vi-VN")
const projName = id => id ? (projects.find(p => p.id === id) || { name: "dự án đã xóa" }).name : "Dùng chung"
const icoHtml = (icon, color) => `<span class="ico" style="background:${esc(color || "#8a94a3")}26">${esc(icon || "🤖")}</span>`

// ---------- skill nằm ngay trong hướng dẫn, nên mọi nguồn AI, PentaAI và điện thoại đều dùng được ----------
const skillBlock = s => SKILL_H + s.name + "\n" + s.text
const hasSkill = (text, s) => ("\n" + text + "\n").includes("\n" + SKILL_H + s.name + "\n")
function toggleSkill(text, s) {
  if (!hasSkill(text, s)) {
    const at = text.indexOf(FULL_H)
    return at < 0 ? (text.trim() + "\n\n" + skillBlock(s)).trim()
                  : (text.slice(0, at).trim() + "\n\n" + skillBlock(s)).trim() + "\n\n" + text.slice(at)
  }
  const a = ("\n" + text).indexOf("\n" + SKILL_H + s.name + "\n")
  const ends = [text.indexOf("\n" + SKILL_H, a + 1), text.indexOf("\n" + FULL_H, a + 1)].filter(x => x >= 0)
  return (text.slice(0, a).trim() + "\n\n" + (ends.length ? text.slice(Math.min(...ends)).trim() : "")).trim()
}
async function compose(it) {
  if (it.own) return it.own.instructions || ""
  const t = CAT.agents.find(a => a.id === it.id)
  let s = ((t.text ? t.text + "\n\n" : "") + COMMON()).trim()
  for (const k of it.skills) s = toggleSkill(s, skillById(k))
  if (it.full) {
    const r = await fetch("/store/goc/" + t.id + ".md")
    if (!r.ok) throw new Error("Không đọc được bản gốc của “" + t.name + "”")
    s += "\n\n" + FULL_H + "\n" + CAT.full_note + "\n\n" + (await r.text()).trim()
  }
  return s
}
function lengthOf(it) {           // độ dài gần đúng, khỏi phải tải bản gốc
  if (it.own) return (it.own.instructions || "").length
  const t = CAT.agents.find(a => a.id === it.id)
  return t.text.length + COMMON().length + it.skills.reduce((n, k) => n + skillBlock(skillById(k)).length + 2, 0) + (it.full ? t.full + 100 : 0)
}

// ---------- màn hình Store ----------
async function loadCat() { CAT = await fetch("/store/catalog.json").then(r => r.json()).catch(() => CAT) }
async function openStore(then) {
  stThen = typeof then === "function" ? then : null
  if (!CAT.agents.length) await loadCat()
  if (!CAT.agents.length) return toast("Không đọc được danh mục Store")
  $("store").hidden = false; renderStore(); $("stQ").focus()
}
function closeStore() { $("store").hidden = true; stThen = null }
const inCart = key => cart.some(c => c.key === key)
// agent đã có trong máy, gộp các bản sao giống nhau để dùng lại cho dự án khác
function ownAgents() {
  const m = new Map()
  for (const a of agents) {
    const k = a.name + "\n" + (a.instructions || "")
    if (m.has(k)) m.get(k).where.push(a.project || ""); else m.set(k, { a, where: [a.project || ""] })
  }
  return [...m.values()]
}
const haveHere = name => agents.some(a => a.name === name && ((a.project || "") === curProj || !a.project))
function renderStore() {
  const q = fold($("stQ").value).split(/[^a-z0-9]+/).filter(Boolean)
  const hit = (...f) => { const t = " " + fold(f.join(" ")).replace(/[^a-z0-9]+/g, " "); return q.every(w => t.includes(" " + w)) }
  const found = CAT.agents.filter(t => hit(t.name, t.role, t.origin, t.src, deptById(t.dept).name, t.team, t.skills.map(k => skillById(k).name).join(" ")))
  const tpl = found.filter(t => fromSrc(t, stSrc))
  const own = ownAgents().filter(o => hit(o.a.name, o.a.role))
  const nav = [["", "✨", "Tất cả", tpl.length]].concat(CAT.departments.map(i => [i.id, i.icon, i.name, tpl.filter(t => t.dept === i.id).length]))
  const btn = ([id, ic, name, n]) => `<button data-i="${id}" class="${stInd === id && !stTeam ? "on" : ""} ${n ? "" : "zero"}">${ic}<span>${esc(name)}</span><small>${n}</small></button>`
  $("stSrc").hidden = stInd === "_own"
  // số trên nút đếm theo phòng đang xem; phòng không có nguồn đó thì bấm vào sẽ chuyển sang mọi phòng
  const here = k => found.filter(t => fromSrc(t, k) && (!stInd || t.dept === stInd) && (!stTeam || t.team === stTeam)).length
  $("stSrc").innerHTML = SRC.map(([k, n]) => `<button class="pill ${k === stSrc ? "on" : ""}" data-v="${k}">${n} <small style="display:inline">${here(k)}</small></button>`).join("")
  for (const b of $("stSrc").children) b.onclick = () => {
    const k = b.dataset.v
    if (stInd && !here(k) && found.some(t => fromSrc(t, k))) { toast(`${deptById(stInd).name} không có agent ${SRC.find(x => x[0] === k)[1]}, đang hiện ở mọi phòng`); stInd = ""; stTeam = "" }
    stSrc = k; renderStore(); $("stMain").scrollTop = 0 }
  const teams = id => id && id === stInd && deptById(id).teams.length > 1 ? deptById(id).teams.map(t =>
      `<button class="tm ${stTeam === t ? "on" : ""}" data-i="${id}" data-t="${esc(t)}"><span>${esc(t)}</span><small>${tpl.filter(x => x.dept === id && x.team === t).length}</small></button>`).join("") : ""
  $("stNav").innerHTML = nav.map(n => btn(n) + teams(n[0])).join("") + "<hr>" + btn(["_own", "👤", "Agent của tôi", own.length])
  for (const b of $("stNav").querySelectorAll("button")) b.onclick = () => { stInd = b.dataset.i; stTeam = b.dataset.t || ""; renderStore(); $("stMain").scrollTop = 0 }

  const card = (key, icon, color, name, role, tags, origin) => `<div class="card ${inCart(key) ? "on" : ""}" data-k="${esc(key)}" tabindex="0">
      <div class="hd">${icoHtml(icon, color)}<div><b>${esc(name)}</b>${origin ? `<small class="or">${esc(origin)}</small>` : ""}</div></div><p>${esc(role || "Chưa có mô tả")}</p>
      <div class="tags">${tags}</div>
      <div class="row"><button class="sm ${inCart(key) ? "in" : ""}" data-pick>${inCart(key) ? "✓ Đã chọn" : "＋ Chọn"}</button></div></div>`
  const tcard = t => card("t:" + t.id, t.icon, deptById(t.dept).color, t.name, t.role,
      `<span class="tag">${t.src.split("/")[0]}</span>` + (t.vi ? `<span class="tag">🇻🇳 Gọn</span>` : "") + t.skills.map(k => `<span class="tag">${skillById(k).icon} ${esc(skillById(k).name)}</span>`).join("")
      + (haveHere(t.name) ? `<span class="tag have">Đã có ở ${esc(curProj ? projName(curProj) : "kho chung")}</span>` : ""), t.origin)
  const ocard = o => card("a:" + o.a.id, o.a.icon, o.a.color, o.a.name, o.a.role,
      [...new Set(o.where)].map(w => `<span class="tag">${w ? "▤ " : ""}${esc(projName(w))}</span>`).join(""))
  const none = t => `<div class="stNone"><div>${t}</div><button onclick="editAgent(null)">＋ Tự tạo agent</button></div>`
  let h = ""
  if (stInd === "_own") h = own.length ? `<div class="stGrid">${own.map(ocard).join("")}</div>` : none("Không có agent nào của anh khớp.")
  else {                            // xem tất cả: chia theo phòng; trong một phòng: chia theo tổ
    const sec = (t, l) => l.length ? `<h3>${t} <small class="muted">${l.length}</small></h3><div class="stGrid">${l.map(tcard).join("")}</div>` : ""
    h = (stInd ? deptById(stInd).teams.filter(t => !stTeam || t === stTeam).map(t => sec(esc(t), tpl.filter(x => x.dept === stInd && x.team === t)))
               : CAT.departments.map(d => sec(d.icon + " " + esc(d.name), tpl.filter(t => t.dept === d.id)))).join("")
      || none(stInd ? "Phòng này không có agent nào khớp." + (stSrc ? ` <a href="#" onclick="stSrc = ''; renderStore(); return false" style="color:var(--text)">Bỏ lọc nguồn</a>` : "") : "Không tìm thấy agent phù hợp.")
  }
  $("stMain").innerHTML = h
  for (const el of $("stMain").querySelectorAll(".card")) {
    el.onclick = e => e.target.closest("[data-pick]") ? togglePick(el.dataset.k) : viewCard(el.dataset.k)
    el.onkeydown = e => { if (e.key === "Enter" && e.target === el) viewCard(el.dataset.k) }
  }
  renderCart()
}
function makeItem(key) {
  const id = key.slice(2)
  if (key[0] === "a") return { key, own: agentById(id) }
  const t = CAT.agents.find(a => a.id === id)
  return { key, id, skills: t.skills.slice(), full: !t.vi }          // chưa có bản gọn thì dùng bản gốc
}
const itemInfo = it => { if (it.own) return it.own
  const t = CAT.agents.find(a => a.id === it.id); return { ...t, color: deptById(t.dept).color } }
function togglePick(key) { inCart(key) ? cart = cart.filter(c => c.key !== key) : cart.push(makeItem(key)); renderStore() }
function renderCart() {
  $("stCart").hidden = !cart.length
  if (!cart.length) return
  $("stCart").innerHTML = `<b>${cart.length} agent</b><div class="items">${cart.map(c => `<span class="it">${esc(itemInfo(c).icon || "🤖")} ${esc(itemInfo(c).name)}
      <button data-k="${esc(c.key)}" title="Bỏ chọn">✕</button></span>`).join("")}</div>
    <button onclick="cart = []; renderStore()">Bỏ hết</button><button class="main" onclick="checkout()">Lưu vào dự án →</button>`
  for (const b of $("stCart").querySelectorAll("[data-k]")) b.onclick = () => togglePick(b.dataset.k)
}

// ---------- xem chi tiết, chọn skill ----------
function viewCard(key) {
  if (key[0] === "a") return editAgent(agentById(key.slice(2)))
  const it = JSON.parse(JSON.stringify(cart.find(c => c.key === key) || makeItem(key))), t = itemInfo(it), dlg = $("stDlg")
  const draw = async () => {
    const text = await compose({ ...it, full: !t.vi })
    const others = CAT.skills.filter(s => !t.skills.includes(s.id))
    const pill = s => `<button class="pill ${it.skills.includes(s.id) ? "on" : ""}" data-s="${s.id}">${s.icon} ${esc(s.name)}</button>`
    dlg.innerHTML = `<div class="hd">${icoHtml(t.icon, t.color)}<div><h3>${esc(t.name)}</h3><div class="muted">${esc(t.role)} · ${esc(t.origin)}</div></div></div>
      ${t.skills.length ? `<label class="f">Skill đi kèm</label><div class="pills">${t.skills.map(k => pill(skillById(k))).join("")}</div>` : ""}
      <label class="f">Thêm skill khác</label><div class="pills">${others.map(pill).join("")}</div>
      <label class="f">Độ chi tiết</label><div class="pills">
        ${t.vi ? `<button class="pill ${it.full ? "" : "on"}" data-f="">Gọn, tiếng Việt<small>khoảng ${num(tokens(lengthOf({ ...it, full: false })))} token mỗi lần chạy</small></button>` : ""}
        <button class="pill ${it.full ? "on" : ""}" data-f="1">${t.vi ? "Đầy đủ, kèm bản gốc" : "Bản gốc"} tiếng Anh, trả lời tiếng Việt<small>khoảng ${num(tokens(lengthOf({ ...it, full: true })))} token mỗi lần chạy</small></button></div>
      ${it.full && t.note ? `<div class="warn">⚠ ${esc(t.note)}${t.vi ? " Agent được dặn ưu tiên phần tiếng Việt." : ""}</div>` : ""}
      <label class="f">Hướng dẫn</label><pre>${esc(text)}</pre>
      <div class="muted" style="margin-top:8px">Nguồn: ${esc(t.src)} (MIT) · Quyền: ${t.tools.map(x => (TOOLS.find(y => y[0] === x) || ["", x])[1]).join(", ")}</div>
      <div class="acts"><button data-x>Đóng</button><button class="main" data-ok>${inCart(key) ? "Cập nhật lựa chọn" : "＋ Chọn agent này"}</button></div>`
    dlg.querySelectorAll("[data-s]").forEach(b => b.onclick = () => { const s = b.dataset.s
      it.skills = it.skills.includes(s) ? it.skills.filter(x => x !== s) : it.skills.concat(s); draw() })
    dlg.querySelectorAll("[data-f]").forEach(b => b.onclick = () => { it.full = !!b.dataset.f; draw() })
    dlg.querySelector("[data-x]").onclick = () => dlg.close()
    dlg.querySelector("[data-ok]").onclick = () => { const i = cart.findIndex(c => c.key === key); i < 0 ? cart.push(it) : cart[i] = it; dlg.close(); renderStore() }
  }
  draw().then(() => { if (!dlg.open) dlg.showModal() }).catch(e => toast(e.message || "Không mở được agent này"))
}

// ---------- "thanh toán": chọn dự án nhận ----------
function checkout() {
  const dlg = $("stDlg"), inst = provs.filter(p => p.installed), last = agents.find(a => a.provider && inst.some(p => p.id === a.provider))
  const first = inst.find(p => p.kind === "claude") || inst[0]
  const pick = new Set(curProj ? [curProj] : stThen ? [""] : [])       // "" = dùng chung; đang ở "Chung" thì để người dùng tự chọn
  let prov = last ? last.provider : first ? first.id : "claude", model = last ? last.model || "" : first && first.kind === "claude" ? "sonnet" : ""
  let saving = false
  const draw = msg => {
    const p = provs.find(x => x.id === prov) || { models: [] }, tpl = cart.some(c => !c.own)
    const mname = m => { const i = (p.model_info || []).find(x => x.id === m); return m ? (i ? i.name : m) : "Mặc định" }
    const total = cart.reduce((n, c) => n + lengthOf(c), 0)
    dlg.innerHTML = `<h3>Lưu ${cart.length} agent vào dự án</h3>
      ${cart.map(c => `<div class="line"><span>${esc(itemInfo(c).icon || "🤖")}</span><span>${esc(itemInfo(c).name)}${c.full ? ` <small class="muted">bản đầy đủ</small>` : ""}</span>
        <small class="muted">~${num(tokens(lengthOf(c)))} token</small></div>`).join("")}
      <div class="muted" style="margin-top:8px">Nếu cả ${cart.length} agent cùng chạy một lượt, riêng phần hướng dẫn tốn khoảng ${num(tokens(total))} token.</div>
      <label class="f">Lưu vào dự án nào? (chọn được nhiều)</label><div class="pills">
        ${projects.map(x => `<button class="pill ${pick.has(x.id) ? "on" : ""}" data-p="${esc(x.id)}">▤ ${esc(x.name)}</button>`).join("")}
        <button class="pill" data-new>＋ Dự án mới</button>
        <button class="pill ${pick.has("") ? "on" : ""}" data-p="">Dùng chung mọi dự án</button></div>
      ${tpl ? `<label class="f">Nguồn AI và model</label><div style="display:flex;gap:8px">
        <select data-prov>${inst.map(x => `<option value="${esc(x.id)}" ${x.id === prov ? "selected" : ""}>${esc(x.name)}</option>`).join("")}</select>
        <select data-model>${[""].concat(p.models || []).map(m => `<option value="${esc(m)}" ${m === model ? "selected" : ""}>${esc(mname(m))}</option>`).join("")}</select></div>` : ""}
      ${msg ? `<div class="warn">${esc(msg)}</div>` : ""}
      <div class="acts"><button data-x>Quay lại</button><button class="main" data-ok ${pick.size && !saving ? "" : "disabled"}>${saving ? "Đang lưu…" : "Lưu"}</button></div>`
    dlg.querySelectorAll("[data-p]").forEach(b => b.onclick = () => { const v = b.dataset.p      // "dùng chung" đã gồm mọi dự án
      if (pick.has(v)) pick.delete(v); else { if (v === "") pick.clear(); else pick.delete(""); pick.add(v) } draw() })
    dlg.querySelector("[data-new]").onclick = async () => {
      const name = await ask("Dự án mới", "Agent vừa chọn sẽ được lưu vào dự án này.", "Tạo", "Tên dự án"); if (!name) return
      const d = await api("/api/project/save", { name }); if (!d.id) return draw(d.error || "Chưa tạo được dự án.")
      projects = (await api("/api/data")).projects || projects; renderList(); pick.delete(""); pick.add(d.id); draw() }
    if (tpl) {
      dlg.querySelector("[data-prov]").onchange = e => { prov = e.target.value; const q = provs.find(x => x.id === prov)
        model = q && q.kind === "claude" ? "sonnet" : ((q && q.models) || [])[0] || ""; draw() }
      dlg.querySelector("[data-model]").onchange = e => { model = e.target.value }
    }
    dlg.querySelector("[data-x]").onclick = () => dlg.close()
    dlg.querySelector("[data-ok]").onclick = async () => {
      saving = true; draw()
      try { await finish([...pick], prov, model); dlg.close() } catch (e) { saving = false; draw("Chưa lưu hết: " + (e.message || "lỗi kết nối") + ". Bấm Lưu để thử lại, agent đã lưu sẽ không bị trùng.") }
    }
  }
  draw(); dlg.showModal()
}
async function finish(targets, provider, model) {
  let saved = 0, skip = 0, lastId = ""
  const cur = (await api("/api/data")).agents || []
  for (const c of cart) {
    const t = itemInfo(c), instructions = await compose(c)
    for (const project of targets) {
      const dup = cur.find(a => (a.project || "") === project && a.name === t.name && (a.instructions || "") === instructions)
      if (dup) { skip++; lastId = dup.id; continue }
      const a = c.own ? { ...c.own, id: "", project }
        : { id: "", name: t.name, role: t.role, instructions, tools: t.tools, icon: t.icon, color: t.color, src: t.src, dept: t.dept, provider, model, project }
      const d = await api("/api/agent/save", { agent: a }); if (!d.id) throw new Error(d.error || "máy chủ không nhận")
      saved++; lastId = d.id; cur.push({ ...a, id: d.id })
    }
  }
  const then = stThen, one = cart.length === 1
  cart = []; closeStore()
  const d = await api("/api/data"); agents = d.agents || agents; projects = d.projects || projects
  renderList(); renderAgents(); render(); renderAI()
  toast(`✓ Đã lưu ${saved} agent vào ${targets.map(projName).join(", ")}` + (skip ? ` (${skip} đã có sẵn)` : ""))
  if (then && one && (targets.includes(curProj) || targets.includes(""))) then(lastId)      // mở Store từ một bước: gắn luôn agent vào bước đó
  else { showTab("agents"); if (targets[0] && !targets.includes(curProj)) await pickProject(targets[0]) }
}
window.addEventListener("keydown", e => {
  if (e.key === "Escape" && !$("store").hidden && !document.querySelector("dialog[open]") && !$("drawer").classList.contains("open")) closeStore() })
