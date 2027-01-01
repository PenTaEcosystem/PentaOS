// Khi không tới được PentaKuru: đồng hồ điều khiển PentaMusic / PentaClip ngay trên điện thoại,
// qua app vn.pentaos.media (phone/media) đang mở cửa trong chính máy đó.
import { withTimeout } from './pc.js'

const HOST = 'http://127.0.0.1:3912'
export const DEFAULT_VIDEO = 'Mở video kiến thức'

// Năm câu cố định khi không có máy tính. Chỉ câu 2 (tìm video) đổi được chữ.
// SLOTS: số lệnh mà app trên điện thoại hiểu (1 playlist, 4 tìm video, 5 tắt video, 6 tắt nhạc, 7 hẹn giờ tắt nhạc).
const SLOTS = [1, 4, 5, 6, 7]
export function phonePrompts(video) {
  return ['Mở playlist', String(video || '').trim().slice(0, 60) || DEFAULT_VIDEO, 'Đóng video', 'Tắt nhạc', 'Hẹn giờ tắt nhạc']
}
export function fromPhone(id) { return String(id || '').indexOf('phone-') === 0 }

export function createPhone(fetcher) {
  async function request(path, body, ms = 8000) {
    const response = await withTimeout(fetcher({
      url: HOST + path, method: 'POST', headers: { 'Content-Type': 'application/json', 'X-PentaOS': '1' }, body: JSON.stringify(body || {})
    }), ms)
    let data = response.body
    if (typeof data === 'string') {
      try { data = JSON.parse(data) } catch (_) { data = null }
    }
    if (!data || typeof data !== 'object') throw new Error('PentaMusic trên điện thoại không trả lời')
    if (response.status >= 400 || data.error) throw new Error(data.error || `Lỗi ${response.status}`)
    return data
  }
  return {
    request,
    alive: () => request('/api/hello', null, 2000).then(data => !!data.pentamedia, () => false),
    run(prompt, video) {
      const slot = SLOTS[phonePrompts(video).indexOf(prompt)]
      if (!slot) return Promise.reject(new Error('Không có câu lệnh này'))
      return request('/api/run', { slot, text: prompt })
    }
  }
}

// Nối được máy tính thì luôn theo PentaKuru; chỉ khi chắc chắn không nối được mới sang điện thoại.
// step: 'ready' | 'pair' = máy tính đang nhận đồng hồ; 'pc' = máy tính bảo ngắt (hoặc PentaKuru chưa chạy); 'phone' = không tới được máy tính.
export function createChooser(phone) {
  let kept = null // lần trả lời tốt gần nhất, để mạng chớp một nhịp không làm đồng hồ nhảy qua lại
  const onPhone = video => ({ step: 'ready', via: 'phone', prompts: phonePrompts(video), message: '', event: null })
  async function choose(pcState, video, stay = false) { // stay: đang ở AI Flow, chỉ máy tính làm được nên không sang điện thoại
    const state = await pcState
    if (state.step === 'ready' || state.step === 'pair') {
      kept = state.step === 'ready' ? { ...state, event: null } : null
      return state
    }
    const last = kept
    kept = null
    if (state.step === 'phone' && last) return { ...last, shaky: true }
    if (stay) return state
    if (await phone.alive()) return onPhone(video)
    return state.step === 'phone' ? { ...state, message: 'Không thấy máy tính. Đang gọi điện thoại, sẽ tự nối' } : state
  }
  // Lệnh vừa gửi hụt: đừng tin lần trả lời cũ nữa.
  choose.forget = () => { kept = null }
  // Anh chọn hẳn "Điện thoại" ở đáy màn hình: không dò máy tính.
  choose.phoneOnly = async video => await phone.alive() ? onPhone(video)
    : { step: 'phone', via: 'phone', prompts: phonePrompts(video), message: 'Đang gọi điện thoại, sẽ tự nối' }
  return choose
}
