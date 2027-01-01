// Toàn bộ hành vi của ngũ giác, tách khỏi giao diện để thử được trên máy tính.
//   connecting → pair → code → ready → running → done
//                                     └→ choose → running …  (máy tính trả danh sách thì hiện để chọn)
// via 'ai' = AI Flow: logo PentaAI thay cho năm cạnh, chạm là mở năm yêu cầu; AI hỏi tiếp bằng danh sách kèm lời nói (`say`).
//                  offline: tự nối lại mỗi 5 giây · error: chạm để thử lại
// `message` chỉ có chữ khi anh cần làm gì đó (ghép máy, mất nối, lỗi); bình thường chỉ còn ngũ giác và yêu cầu.
import { EDGES, SOURCE_MODES } from './dial.js'

export const LED_MS = 1800 // dải LED chạy ít nhất chừng này, dù máy tính trả lời ngay
export const GLOW_MS = 900 // chạm logo: logo chạy ít nhất chừng này rồi mới đưa ra năm yêu cầu
const SHAKY_MS = 1000 // vừa hụt một nhịp mạng: hỏi lại ngay để đổi máy cho nhanh
const SYNC_MS = 5000 // đang mở app thì hỏi lại danh sách yêu cầu, sửa trên máy tính là đổi theo

// Câu trả lời của máy tính → một dòng gọn cho đồng hồ.
export function plain(text) {
  return String(text || '').replace(/[*_#`]+/g, '').replace(/\s+/g, ' ').trim()
}

export function createController({ request, render, schedule = setTimeout, cancel = clearTimeout, now = Date.now }) {
  const view = { mode: 'connecting', title: 'PentaAI', message: '', index: 0, step: 1, via: '', ai: '', say: '', prompts: [], choices: [] }
  let timer = null, taskId = '', misses = 0, lost = 0, asked = 0, dead = false, began = 0, glow = 0, left = '' // left: danh sách anh vừa vuốt bỏ, không tự hiện lại

  function show(changes) {
    if (dead) return
    Object.assign(view, changes)
    render(view)
  }
  function later(fn, ms) {
    if (timer !== null) cancel(timer)
    timer = dead ? null : schedule(() => { timer = null; if (!dead) fn() }, ms)
  }
  function name() { return view.prompts[view.index] || 'PentaAI' }
  function ready(note = '', ms = SYNC_MS) {
    show({ mode: 'ready', title: name(), message: note, choices: [] })
    later(sync, ms)
  }
  function fail(message) { taskId = ''; show({ mode: 'error', title: 'Chưa được', message, choices: [] }) }

  // Lỗi mạng ở đây thì bỏ qua: màn hình vẫn dùng được, lần sau hỏi lại.
  async function sync() {
    const mine = ++asked
    let state = null
    try { state = await request('STATE') } catch (_) {}
    if (dead || mine !== asked || view.mode !== 'ready') return
    lost = state ? 0 : lost + 1
    if (state ? state.step !== 'ready' : lost >= 3) return land(state) // mất thật: báo ra và tự nối lại
    if (state && news(state.event)) return
    if (state && state.prompts && (state.prompts.join('\n') !== view.prompts.join('\n') || (state.via || '') !== view.via || (state.ai || '') !== view.ai)) {
      const kept = state.prompts.indexOf(name())
      view.prompts = state.prompts
      view.via = state.via || ''
      view.ai = state.ai || ''
      if (kept >= 0) view.index = kept
      else if (view.index >= view.prompts.length) view.index = 0
      ready()
      return
    }
    if (view.message) show({ message: '' }) // lời nhắn lúc đổi máy chỉ hiện một nhịp
    later(sync, state && state.shaky ? SHAKY_MS : SYNC_MS)
  }

  // Flow chạy trên máy tính báo tin: chờ duyệt thì hiện nút chọn, xong thì báo tên flow.
  function news(task) {
    if (!task || (task.phase === 'choose' && task.id === left)) return false
    taskId = task.id
    return settle(task)
  }

  async function refresh(method = 'STATE', params) {
    const mine = ++asked
    if (timer !== null) { cancel(timer); timer = null }
    show({ mode: 'connecting', title: 'PentaAI', message: '', choices: [] })
    let state = null
    try { state = await request(method, params) } catch (_) {}
    if (!dead && mine === asked) land(state, method === 'SOURCE' && !params.source)
  }
  // Đang mất nối: hỏi lại lặng lẽ, máy tính (hoặc điện thoại) lên là tự dùng được, không cần chạm.
  async function retry() {
    const mine = ++asked
    let state = null
    try { state = await request('STATE') } catch (_) {}
    if (!dead && mine === asked && view.mode === 'offline') land(state)
  }
  function offline(title, message) { show({ mode: 'offline', title, message, choices: [] }); later(retry, SYNC_MS) }

  function land(state, wantedPC) {
    lost = 0
    if (!state) return offline('Mất nối', 'Mở Zepp và bật Bluetooth trên điện thoại')
    view.prompts = state.prompts || []
    view.via = state.via || ''
    view.ai = state.ai || ''
    if (view.index >= view.prompts.length) view.index = 0
    if (state.step === 'ready') { if (!news(state.event)) ready(wantedPC && view.via === 'phone' ? 'Không thấy máy tính' : '') }
    else if (state.step === 'pair') show({ mode: 'pair', title: 'Ghép máy', message: state.message })
    else offline(state.step === 'pc' ? 'PentaKuru' : 'Mất nối', state.message)
  }

  async function pair() {
    show({ mode: 'connecting', message: '' })
    try {
      const { code } = await request('PAIR')
      show({ mode: 'code', title: `${code.slice(0, 3)} ${code.slice(3)}`, message: 'Bấm Cho phép trên máy tính' })
      later(pollPair, 2000)
    } catch (error) { fail(error.message) }
  }
  async function pollPair() {
    let status
    try { status = (await request('PAIR_STATUS')).status } catch (_) { status = 'pending' }
    if (dead || view.mode !== 'code') return
    if (status === 'pending') later(pollPair, 2000)
    else if (status === 'approved') refresh()
    else fail(status === 'denied' ? 'Máy tính đã từ chối' : 'Mã đã hết hạn')
  }

  async function run() {
    taskId = ''
    left = ''
    misses = 0
    began = now()
    glow = view.via === 'ai' ? GLOW_MS : 0
    show({ mode: 'running', title: name(), message: '' })
    try {
      const { task } = await request('RUN', view.via === 'ai' ? { prompt: name(), ai: true } : { prompt: name() })
      if (dead) return
      taskId = task.id
      if (settle(task)) return // flow: máy tính nhận là xong, tin báo tới sau
      later(poll, 700)
    } catch (error) { fail(error.message) }
  }
  async function poll() {
    try {
      const { task } = await request('TASK', { id: taskId })
      misses = 0
      if (!dead && !settle(task)) later(poll, 1200)
    } catch (_) {
      if (++misses < 5) later(poll, 2000)
      else fail('Mất kết nối. Xem kết quả trên máy tính')
    }
  }
  function settle(task) {
    if (!taskId) return true
    if (task.phase === 'pending' || task.phase === 'running') return false
    if (task.phase === 'choose' && task.choices && task.choices.length) {
      const id = taskId, wait = view.mode === 'running' ? began + glow - now() : 0
      const offer = () => { taskId = id; show({ mode: 'choose', title: plain(task.message) || 'Chọn một', message: '', say: task.say || '', choices: task.choices }) }
      glow = 0
      if (wait > 0) { taskId = ''; later(offer, wait) }
      else offer()
      return true
    }
    taskId = ''
    if (task.phase !== 'completed') { fail(task.message || 'Đã dừng'); return true }
    const done = () => { show({ mode: 'done', title: plain(task.message) || 'Xong', message: '' }); later(() => ready(), 4000) }
    const rest = view.mode === 'running' ? began + LED_MS - now() : 0
    if (rest > 0) later(done, rest)
    else done()
    return true
  }
  async function choose(index) {
    const choice = view.choices[index]
    if (view.mode !== 'choose' || !choice) return
    misses = 0
    began = now()
    show({ mode: 'running', title: plain(choice.title), message: '', choices: [] })
    try {
      const { task } = await request('CHOOSE', { id: taskId, index })
      if (dead || settle(task)) return // có sẵn câu kế thì hiện luôn
      later(poll, 700)
    } catch (error) { fail(error.message) }
  }
  function leave() {
    const id = taskId
    taskId = ''
    left = id
    ready()
    request('CANCEL', { id }).catch(() => {})
  }
  async function stop() {
    if (!taskId) return
    show({ title: 'Đang dừng' })
    try { await request('CANCEL', { id: taskId }) } catch (_) { show({ message: 'Chưa dừng được · chạm lại' }) }
  }

  return {
    view,
    choose,
    start: () => refresh(),
    // Bấm một nửa của nút đáy màn hình: '' = máy tính, 'phone' = điện thoại.
    source(via) {
      if (!SOURCE_MODES[view.mode] || (view.mode === 'ready' && view.via === via)) return
      view.via = via
      return refresh('SOURCE', { source: via })
    },
    // Chạm một cạnh: nhảy thẳng tới yêu cầu của cạnh đó; chạm lần nữa vào cạnh đang sáng, hoặc chạm giữa, là gửi.
    touch(edge) {
      if (edge < 0 || view.via === 'ai' || (view.mode !== 'ready' && view.mode !== 'done')) return this.tap()
      let to = view.index - view.index % EDGES + edge
      while (to >= view.prompts.length) to -= EDGES // vòng này không đủ năm câu thì lấy câu cùng cạnh ở vòng trước
      if (to < 0) return
      if (to === view.index) return this.tap()
      view.index = to
      ready()
    },
    tap() {
      if (view.mode === 'ready') return run()
      if (view.mode === 'running') return stop()
      if (view.mode === 'pair') return pair()
      if (view.mode === 'done') { ready(); return }
      if (view.mode === 'offline' || view.mode === 'error') return refresh()
    },
    // true = đã xử lý. Vuốt phải ở câu đầu tiên trả false để đồng hồ thoát app như bình thường.
    swipe(step) {
      if (view.mode === 'choose') { if (step < 0) leave(); return true } // vuốt phải: bỏ danh sách, về ngũ giác
      if (view.mode !== 'ready' && view.mode !== 'done') return view.mode === 'running' && step > 0
      if (step < 0 && view.index === 0) return false
      return this.turn(step)
    },
    // Kéo lên/xuống hoặc núm xoay: vệt sáng sang cạnh kế, đi vòng cả hai chiều. Ngũ giác không xoay.
    turn(step) {
      if (view.mode === 'choose') return false // danh sách tự cuộn
      const count = view.prompts.length
      if ((view.mode !== 'ready' && view.mode !== 'done') || !count) return true
      view.index = (view.index + step + count) % count
      view.step = step
      if (timer !== null) { cancel(timer); timer = null }
      ready()
      return true
    },
    destroy() { dead = true; if (timer !== null) cancel(timer) }
  }
}
