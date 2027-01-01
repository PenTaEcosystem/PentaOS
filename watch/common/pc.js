// Điện thoại (Zepp) → máy tính, qua pentaphone-link cổng 3911.
export const PORT = 3911

// "100.1.2.3" | "may-tinh" | "http://100.1.2.3:3911/" → "http://100.1.2.3:3911"
export function hostUrl(text) {
  const match = /^(?:http:\/\/)?([A-Za-z0-9.-]+)(?::(\d{1,5}))?\/?$/.exec(String(text || '').trim())
  return match ? `http://${match[1]}:${match[2] || PORT}` : ''
}

export function withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Máy tính không trả lời')), ms)
    Promise.resolve(promise).then(
      value => { clearTimeout(timer); resolve(value) },
      error => { clearTimeout(timer); reject(error) }
    )
  })
}

// known: địa chỉ nhúng sẵn lúc đóng gói, dùng khi ô cài đặt trống hoặc sai.
export function createPC(fetcher, store, known = []) {
  let active = ''

  async function call(base, path, body, ms) {
    const headers = { 'Content-Type': 'application/json' }
    // Chỉ gửi mã ghép cho lệnh cần quyền, không gửi khi mới dò xem máy nào đang trả lời.
    const token = path.indexOf('/api/watch/') === 0 ? store.get('token') : ''
    if (token) headers['X-Penta-Token'] = token
    const options = { url: base + path, method: body ? 'POST' : 'GET', headers }
    if (body) options.body = JSON.stringify(body)
    const response = await withTimeout(fetcher(options), ms)
    let data = response.body
    if (typeof data === 'string') {
      try { data = JSON.parse(data) } catch (_) { data = null }
    }
    if (!data || typeof data !== 'object') throw new Error('Địa chỉ này không phải máy PentaOS')
    if (response.status >= 400 || data.error) {
      const error = new Error(data.error || `Lỗi ${response.status}`)
      error.status = response.status
      error.fromPC = true
      throw error
    }
    return data
  }

  function hosts() {
    const list = [hostUrl(store.get('address'))]
    try { JSON.parse(store.get('hosts') || '[]').forEach(item => list.push(hostUrl(item))) } catch (_) {}
    known.forEach(item => list.push(hostUrl(item)))
    return list.filter((item, i) => item && list.indexOf(item) === i)
  }

  async function connect() {
    if (active) {
      try { await call(active, '/api/hello', null, 2500); return active } catch (_) { active = '' }
    }
    const all = hosts()
    if (!all.length) throw new Error('Nhập địa chỉ máy tính trong Zepp')
    // Dò cùng lúc, đường nào trả lời trước thì dùng: Tailscale đang tắt không được bắt Wi-Fi hay cáp phải đợi.
    active = await new Promise(resolve => {
      let left = all.length
      all.forEach(base => call(base, '/api/hello', null, 3000).then(hello => !!hello.pentaos, () => false).then(ok => {
        left--
        if (ok) resolve(base)
        else if (!left) resolve('')
      }))
    })
    if (active) return active
    throw new Error('Không thấy máy tính. Bật Tailscale trên điện thoại')
  }

  return {
    connect,
    async request(path, body, ms = 15000) {
      const base = active || await connect()
      try {
        return await call(base, path, body, ms)
      } catch (error) {
        if (!error.fromPC) active = '' // Không tự gửi lại: lệnh có thể đã chạy trên máy tính.
        throw error
      }
    },
    reset() { active = '' }
  }
}
