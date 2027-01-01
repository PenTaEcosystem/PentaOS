import { BasePage } from '@zeppos/zml/base-page'
import { createWidget, deleteWidget, setStatusBarVisible, widget, align, prop, text_style, event } from '@zos/ui'
import { onGesture, offGesture, onDigitalCrown, offDigitalCrown, GESTURE_LEFT, GESTURE_RIGHT, GESTURE_UP, GESTURE_DOWN } from '@zos/interaction'
import { setScrollLock } from '@zos/page'
import { setPageBrightTime } from '@zos/display'
import { getDeviceInfo } from '@zos/device'
import { createController, plain } from '../common/controller'
import { SAY, PAIR, sayRow, choiceRow, sizes, onLogo, logoText, logoFace } from '../common/list'
import { edgeOf, edgeAt, COLORS, CX, CY, SIZE, TOP, ROW, WIDTH, HEIGHT, sources, SOURCE_MODES, LOGO, NAME, ASK, TURN_MS, TITLE, SHORT, MESSAGE, fit, unfit, ledAt } from '../common/dial'

const WHITE = 0xffffff, GREY = 0x8a8a8a, CARD = 0x17171c, RED = 0xff6b6b, SOFT = 0xc9c9d2
const HEAD = { x: CX - 130, y: 34, w: 260, h: 40, text_size: 26 }
const MARK = { x: 194, y: 8, w: 44, h: 44 }, HEAD_AI = { ...HEAD, y: 50, h: 32, text_size: 24 } // logo nhỏ trên đầu danh sách của PentaAI
const PILL = 0x34343c, PILL_OFF = 0x101013, DIM = 0x77777f
// Yêu cầu dài thì chữ nhỏ lại để vẫn nằm trong ngũ giác.
const titleSize = text => text.length > 60 ? 24 : text.length > 30 ? 30 : 42
const clip = text => text.length > 90 ? text.slice(0, 89) + '…' : text
const FACE = { offline: 'off', error: 'err' }          // còn lại dùng 'idle'
const LIT = { ready: 1, done: 1 }                        // cạnh của lệnh đang chọn sáng; lúc chạy chỉ có đốm sáng

// Khung vẽ thật mà đồng hồ cấp cho app, không đoán theo tên máy.
let SCREEN = { width: WIDTH, height: HEIGHT }
try { const { width, height } = getDeviceInfo(); if (width && height) SCREEN = { width, height } } catch (_) {}
const at = fit(SCREEN.width, SCREEN.height), from = unfit(SCREEN.width, SCREEN.height)
const inside = box => { const zero = at({ x: 0, y: 0 }), out = at(box); return { ...out, x: out.x - zero.x, y: out.y - zero.y } } // toạ độ trong một dòng

Page(BasePage({
  build() {
    try { setStatusBarVisible(false) } catch (_) {}
    try { setPageBrightTime({ brightTime: 60000 }) } catch (_) {}
    try { setScrollLock({ lock: true }) } catch (_) {} // trang đứng yên, kéo lên/xuống là để đổi cạnh sáng
    createWidget(widget.FILL_RECT, { x: 0, y: 0, w: SCREEN.width, h: SCREEN.height, color: 0x000000 })
    this.face = createWidget(widget.IMG, this.picture('idle'))
    this.light = createWidget(widget.IMG, this.picture('e0')) // ảnh trong suốt, chỉ có một cạnh màu
    this.leds = ledAt(0).map(dot => createWidget(widget.IMG, this.dot(dot)))
    this.showLeds(false)
    this.logo = createWidget(widget.IMG, this.dot({ ...LOGO, src: 'logo.png' }))
    this.title = this.text({ ...TITLE, text_size: 42, color: WHITE })
    this.message = this.text({ ...MESSAGE, color: GREY })

    this.pad = this.text({ x: 0, y: 0, w: WIDTH, h: HEIGHT, text_size: 20, color: 0x000000 }) // lớp hứng chạm phủ kín, để biết chạm vào cạnh nào
    this.spots = sources(true) // tạo đủ ba nút; AI Flow tắt thì chỉ dùng hai nút đầu
    this.pills = this.spots.map(item => createWidget(widget.FILL_RECT, { ...at(item.pill), color: PILL_OFF }))
    this.names = this.spots.map(item => this.text({ ...item.hit, text: item.text, text_size: 22, color: DIM }))

    this.head = this.text({ ...HEAD, color: WHITE })
    this.mark = createWidget(widget.IMG, this.dot({ ...MARK, src: 'logo-s.png' }))
    this.mark.setProperty(prop.VISIBLE, false)
    this.showList(null)

    this.control = createController({
      request: (method, params) => this.ask(method, params),
      render: view => this.paint(view)
    })
    this.onTap([this.face, this.logo, this.light, ...this.leds, this.title, this.message, this.pad], point => {
      const spot = point && point.x !== undefined ? from(point) : null
      this.control.touch(spot ? edgeAt(spot.x, spot.y) : -1)
    })
    this.pills.forEach((pill, i) => this.onTap([pill, this.names[i]], () => { if (this.spots[i]) this.control.source(this.spots[i].via) }))
    onGesture({
      callback: gesture => {
        if (gesture === GESTURE_UP) return this.control.turn(1)
        if (gesture === GESTURE_DOWN) return this.control.turn(-1)
        if (gesture === GESTURE_LEFT) return this.control.swipe(1)
        return gesture === GESTURE_RIGHT ? this.control.swipe(-1) : false
      }
    })
    this.crown(true)
    this.control.start()
  },
  // Ở ngũ giác núm xoay đổi lệnh; ở danh sách thì trả núm cho hệ thống để cuộn.
  crown(on) {
    try {
      if (!on) return offDigitalCrown()
      let turned = 0
      onDigitalCrown({ callback: (_, degree) => {
        turned += degree
        if (Math.abs(turned) < 25) return
        this.control.turn(turned < 0 ? 1 : -1)
        turned = 0
      } })
    } catch (_) {}
  },
  text(options) {
    return createWidget(widget.TEXT, { align_h: align.CENTER_H, align_v: align.CENTER_V, text_style: text_style.WRAP, text: '', ...at(options) })
  },
  // Chạm thật (không phải kéo) thì gọi `tap`.
  onTap(items, tap) {
    let down = null
    items.forEach(item => {
      item.addEventListener(event.CLICK_DOWN, info => { down = info || {} })
      item.addEventListener(event.CLICK_UP, info => {
        const start = down
        down = null
        if (start && !(info && Math.abs(info.x - start.x) + Math.abs(info.y - start.y) > 30)) tap(start)
      })
    })
  },
  // Danh sách do hệ thống cuộn (SCROLL_LIST): lướt theo ngón tay và có quán tính, không phải vẽ lại từng dòng.
  list(choices, say) {
    const rows = choices.map(item => choiceRow(plain(item.title), item.note)), spoken = sayRow(say), size = sizes(rows, spoken && spoken.h)
    const w = ROW.w - 44, look = { align_h: align.LEFT, align_v: align.CENTER_V, text_style: text_style.ELLIPSIS }
    const title = y => ({ ...inside({ x: 22, y, w, h: 40, text_size: 28 }), key: 'title', color: WHITE, ...look })
    const note = { ...inside({ x: 22, y: 48, w, h: 28, text_size: 20 }), key: 'note', color: GREY, ...look }
    const row = (type_id, views, h = size.h, color = CARD) => ({
      type_id, item_height: at({ h }).h, item_bg_color: color, item_bg_radius: at({ radius: 26 }).radius, text_view: views, text_view_count: views.length
    })
    const line = (key, x, y, width, look2) => ({ ...inside({ x, y, w: width, h: look2.line, text_size: look2.size }), key, color: WHITE, ...look })
    const kinds = [row(1, [title(9), note]), row(2, [title(size.y)]), row(3, [{ ...title(0), key: 'blank' }], size.end, 0x000000),
      row(4, [line('title', 22, PAIR.y, w, PAIR), line('more', 22, PAIR.y + PAIR.line, w, PAIR)])]
    const data = rows.slice()
    const types = data.map(item => ({ type_id: item.more ? 4 : item.note ? 1 : 2 }))
    const skip = spoken ? 1 : 0 // lời của AI là dòng đầu của danh sách, cuộn theo, chạm vào không làm gì
    if (spoken) {
      kinds.push(row(5, spoken.lines.map((_, i) => line(`say${i}`, 8, i * SAY.line, ROW.w - 16, SAY)), spoken.h, 0x000000))
      data.unshift(spoken.lines.reduce((all, text, i) => ({ ...all, [`say${i}`]: text }), {}))
      types.unshift({ type_id: 5 })
    }
    types.forEach((type, i) => { type.start = type.end = i })
    types.push({ start: data.length, end: data.length, type_id: 3 })
    data.push({ blank: '' })
    return createWidget(widget.SCROLL_LIST, {
      ...at({ x: ROW.x, y: ROW.y, w: ROW.w, h: HEIGHT - ROW.y }), item_space: at({ h: ROW.gap }).h,
      item_config: kinds, item_config_count: kinds.length,
      data_array: data, data_count: data.length,
      data_type_config: types, data_type_config_count: types.length,
      // Đợi hàm này xong mới đổi màn hình, vì đổi màn hình là xoá chính danh sách đang gọi nó.
      item_click_func: (_, index) => setTimeout(() => { if (this.listed === choices) this.control.choose(index - skip) }, 0)
    })
  },
  showList(choices, say) {
    if (this.listed === choices) return
    const was = !!this.listed, on = !!choices
    this.listed = choices
    if (this.scroll) deleteWidget(this.scroll)
    this.scroll = on ? this.list(choices, say) : null
    this.head.setProperty(prop.VISIBLE, on)
    ;[this.title, this.message, this.pad].forEach(item => item.setProperty(prop.VISIBLE, !on))
    this.showFace(on ? '' : this.kind || 'dial')
    if (was === on) return
    if (on) { this.showLeds(false); this.showSource(null) }
    this.crown(!on)
    try { setScrollLock({ lock: !on }) } catch (_) {}
  },
  paintList(view) {
    this.stopTimer()
    this.shine = ''
    this.showList(view.choices, view.say)
    const ai = view.via === 'ai'
    this.mark.setProperty(prop.VISIBLE, ai)
    this.head.setProperty(prop.MORE, at({ ...(ai ? HEAD_AI : HEAD), text: view.title, color: ai ? WHITE : COLORS[edgeOf(view.index)] }))
  },
  async ask(method, params = {}) {
    if (method === 'STATE') params = { screen: `${SCREEN.width}x${SCREEN.height}` } // máy tính ghi lại để biết khung thật
    const answer = await this.request({ method, params }, { timeout: 30000 })
    if (!answer || !answer.ok) throw new Error(answer && answer.error || 'Zepp không trả lời')
    return answer.data
  },
  picture(name) {
    return this.dot({ x: 0, y: TOP, w: SIZE, h: SIZE, src: `${name}.png` })
  },
  dot(box) { return { ...at(box), auto_scale: true } },
  // 'dial' = ngũ giác câu lệnh, 'logo' = PentaAI, '' = đang xem danh sách.
  showFace(kind) {
    if (this.shown === kind) return
    this.shown = kind
    ;[this.face, this.light].forEach(item => item.setProperty(prop.VISIBLE, kind === 'dial'))
    this.logo.setProperty(prop.VISIBLE, kind === 'logo')
    if (kind) this.mark.setProperty(prop.VISIBLE, false)
    if (kind !== 'dial') this.showLeds(false)
    this.shine = ''
  },
  paintLogo(view) {
    const words = logoText(view), run = view.mode === 'running', draw = turn => this.logo.setProperty(prop.MORE, this.dot({ ...LOGO, src: `${logoFace(view, turn)}.png` }))
    this.title.setProperty(prop.MORE, at({ ...NAME, text: words.name, color: WHITE }))
    this.message.setProperty(prop.MORE, at({ ...ASK, text: clip(words.ask), text_size: words.size, color: view.mode === 'error' ? RED : SOFT }))
    const shine = `logo ${logoFace(view)} ${run}`
    if (shine === this.shine) return
    this.shine = shine
    this.stopTimer()
    if (run) this.animate(ms => draw(Math.floor(ms / TURN_MS)), TURN_MS)
    else draw(0)
  },
  showLeds(on) {
    if (this.ledOn === on) return
    this.ledOn = on
    this.leds.forEach(led => led.setProperty(prop.VISIBLE, on))
  },
  // Nửa đang nối sáng lên. null = ẩn (đang chạy lệnh, đang ghép, đang xem danh sách).
  showSource(via, ai) {
    const spots = sources(ai)
    if (this.via === via && (via === null || this.spots === spots)) return
    this.via = via
    if (via !== null) this.spots = spots
    this.pills.forEach((pill, i) => {
      const item = via === null ? null : spots[i], on = item && item.via === via
      if (item) {
        pill.setProperty(prop.MORE, { ...at(item.pill), color: on ? PILL : PILL_OFF })
        this.names[i].setProperty(prop.MORE, at({ ...item.hit, text: item.text, text_size: item.size || 22, color: on ? WHITE : DIM }))
      }
      ;[pill, this.names[i]].forEach(part => part.setProperty(prop.VISIBLE, !!item))
    })
  },
  paint(view) {
    if (view.mode === 'choose') return this.paintList(view)
    this.showList(null)
    this.showSource(SOURCE_MODES[view.mode] ? view.via : null, !!view.ai)
    this.kind = onLogo(view) ? 'logo' : 'dial'
    this.showFace(this.kind)
    if (this.kind === 'logo') return this.paintLogo(view)
    const title = clip(view.title)
    this.title.setProperty(prop.MORE, at({ ...(view.message ? SHORT : TITLE), text: title, text_size: titleSize(title), color: WHITE }))
    this.message.setProperty(prop.MORE, at({ ...MESSAGE, text: view.message || '', color: view.mode === 'error' ? RED : GREY }))
    this.face.setProperty(prop.MORE, this.picture(FACE[view.mode] || 'idle'))
    const lit = !!(LIT[view.mode] && view.prompts.length), run = view.mode === 'running'
    const name = `e${edgeOf(view.index)}`
    const shine = `${name} ${lit} ${run}`
    if (shine === this.shine) return // danh sách vừa đồng bộ lại: không làm đốm sáng bị khựng
    this.shine = shine
    this.stopTimer()
    this.light.setProperty(prop.MORE, this.picture(name))
    this.light.setProperty(prop.VISIBLE, lit)
    this.showLeds(run)
    if (!run) return
    this.animate(ms => ledAt(ms).forEach((dot, i) => this.leds[i].setProperty(prop.MORE, this.dot(dot))), 50)
  },
  animate(draw, every = 40) {
    this.stopTimer()
    const from = Date.now()
    this.timer = setInterval(() => draw(Date.now() - from), every)
    draw(0)
  },
  stopTimer() {
    if (this.timer) clearInterval(this.timer)
    this.timer = null
  },
  onDestroy() {
    this.stopTimer()
    if (this.control) this.control.destroy()
    try { offGesture(); offDigitalCrown() } catch (_) {}
  }
}))
