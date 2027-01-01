import { BaseSideService } from '@zeppos/zml/base-side'
import { createPC } from '../common/pc'
import { createPhone, createChooser, fromPhone } from '../common/phone'
import { readPrompts, settingText } from '../common/prompts'
import { PC } from '../common/may-tinh'

AppSideService(BaseSideService({
  onInit() {
    this.pairId = ''
    this.pc = createPC(options => fetch(options), { get: key => settingText(this.settings.getItem(key)) }, PC.hosts)
    this.phone = createPhone(options => fetch(options))
    this.choose = createChooser(this.phone)
    this.onPhone = false
  },
  onSettingsChange({ key } = {}) {
    if (key === 'address' && this.pc) this.pc.reset()
  },
  prompts() { return readPrompts(this.settings.getItem('prompts')) },

  video() { return settingText(this.settings.getItem('video')) },
  // Máy tính tắt hoặc PentaKuru chưa chạy thì chuyển sang năm câu điều khiển điện thoại; máy tính lên lại thì tự về.
  async state(screen) {
    const source = settingText(this.settings.getItem('source'))
    const state = source === 'phone' ? await this.choose.phoneOnly(this.video())
      : await this.choose(this.pcState(screen), this.video(), source === 'ai')
    this.onPhone = state.via === 'phone'
    const ai = settingText(this.settings.getItem('ai')) // câu hỏi trên tinh thể; trống = AI Flow đang tắt trong PentaKuru
    if (source !== 'ai') return { ...state, ai }
    if (ai) return { ...state, ai, via: 'ai', prompts: [ai] }
    this.settings.setItem('source', '')
    return { ...state, ai }
  },

  // Nút ở đáy màn hình đồng hồ. Chọn điện thoại thì giữ nguyên cho tới khi chọn lại máy tính.
  source(source) {
    this.settings.setItem('source', source === 'phone' || source === 'ai' ? source : '')
    this.choose.forget()
    this.pc.reset()
    return this.state()
  },

  // Ba chặng: đồng hồ → điện thoại (đã tới được đây) → máy tính → PentaKuru.
  async pcState(screen) {
    const out = { prompts: this.prompts(), step: 'phone' }
    try {
      await this.pc.connect()
    } catch (error) { return { ...out, message: error.message } }
    if (!settingText(this.settings.getItem('token'))) return { ...out, step: 'pair', message: 'Chạm để ghép với máy tính' }
    try {
      const data = await this.pc.request('/api/watch/state?screen=' + encodeURIComponent(screen || ''))
      this.settings.setItem('hosts', JSON.stringify(data.hosts || []))
      if (Array.isArray(data.prompts)) this.settings.setItem('prompts', JSON.stringify(data.prompts))
      if (data.ready) this.settings.setItem('ai', data.ai && data.ai.ask || '')
      return { prompts: this.prompts(), step: data.ready ? 'ready' : 'pc', message: data.message || '', event: data.event || null }
    } catch (error) {
      if (error.status === 403) {
        this.settings.removeItem('token')
        return { ...out, step: 'pair', message: 'Mã ghép đã bị gỡ. Chạm để ghép lại' }
      }
      return { ...out, message: error.message }
    }
  },
  async pair() {
    const ask = user => this.pc.request('/api/pair/request', { user, device: 'Amazfit Bip Max', kind: 'watch' })
    const typed = settingText(this.settings.getItem('user'))
    let data
    try {
      data = await ask(typed || PC.user)
    } catch (error) {
      // Gõ nhầm tên đăng nhập thì thử tên có sẵn; vẫn phải bấm Cho phép trên máy tính.
      if (error.status !== 403 || !typed || typed === PC.user) throw error
      data = await ask(PC.user)
    }
    this.pairId = data.id
    return { code: data.code }
  },
  async pairStatus() {
    if (!this.pairId) return { status: 'expired' }
    let data
    try {
      data = await this.pc.request(`/api/pair/status?id=${encodeURIComponent(this.pairId)}`)
    } catch (error) {
      if (error.status === 404) return { status: 'expired' }
      throw error
    }
    if (data.status === 'approved' && data.token) {
      this.settings.setItem('token', data.token)
      this.settings.setItem('hosts', JSON.stringify(data.hosts || []))
    }
    if (data.status !== 'pending') this.pairId = ''
    return { status: data.status }
  },
  // Gửi đúng câu đang hiện trên đồng hồ, kể cả khi danh sách vừa đổi trên máy tính.
  async run(prompt, ai) {
    if (!prompt) throw new Error('Không có câu lệnh này')
    if (this.onPhone && !ai) return this.phone.run(prompt, this.video())
    try { return await this.pc.request('/api/watch/run', ai ? { prompt, ai: true } : { prompt }) }
    catch (error) {
      if (!error.fromPC) this.choose.forget()
      throw error
    }
  },
  // Việc của máy nào thì hỏi máy đó, kể cả khi vừa đổi máy giữa chừng.
  task(action, body) {
    return fromPhone(body.id) ? this.phone.request(`/api/${action}`, body) : this.pc.request(`/api/watch/${action}`, body)
  },

  async onRequest(req, res) {
    const params = req.params || {}
    const handlers = {
      STATE: () => this.state(params.screen),
      SOURCE: () => this.source(params.source),
      PAIR: () => this.pair(),
      PAIR_STATUS: () => this.pairStatus(),
      RUN: () => this.run(settingText(params.prompt), params.ai === true),
      TASK: () => this.task('status', { id: params.id }),
      CHOOSE: () => this.task('choose', { id: params.id, index: params.index }),
      CANCEL: () => this.task('cancel', { id: params.id })
    }
    const handler = handlers[req.method]
    if (!handler) return
    try { res(null, { ok: true, data: await handler() }) }
    catch (error) { res(null, { ok: false, error: error.message || String(error) }) }
  }
}))
