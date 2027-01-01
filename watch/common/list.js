// Danh sách chọn → từng dòng đã ngắt chữ sẵn. Dùng chung cho đồng hồ và trang xem thử, không dựa vào việc hệ thống tự xuống dòng.
import { ROW, HEIGHT } from './dial.js'

// Chữ trên màn hình logo. Lúc đang nối cũng dùng màn hình này nên mở app là thấy logo ngay.
export function onLogo(view) { return view.via === 'ai' || view.mode === 'connecting' }
const SPEAK = { ready: 1, running: 1, done: 1 }
export function logoText(view) {
  const [name, ask] = SPEAK[view.mode] ? ['PentaAI', view.message || view.title] : [view.title, view.message || '']
  return { name, ask, size: ask.length > 56 ? 22 : 27 }
}
export function logoFace(view, turn = 0) {
  if (view.mode === 'offline' || view.mode === 'error') return 'logo-off'
  return view.mode === 'running' || view.mode === 'done' ? `logo${turn % 5}` : 'logo'
}

export const SAY = { size: 26, line: 34, pad: 16 } // lời của AI, nằm trên các lựa chọn
export const PAIR = { size: 26, line: 34, y: 8 }   // lựa chọn dài: hai dòng trong một ô cao như ô thường
const INNER = ROW.w - 44

// Bề ngang ước lượng của chữ, tính rộng tay một chút để không tràn.
export function measure(text, size) {
  let sum = 0
  for (const c of text) sum += /[iljtfrI.,:;'!|() ]/.test(c) ? 0.34 : /[mwMW]/.test(c) ? 0.9 : /[A-ZĐ]/.test(c) ? 0.72 : 0.58
  return sum * size
}
export function wrap(text, width, size) {
  const out = []
  String(text || '').split('\n').forEach(part => {
    let line = ''
    part.split(/\s+/).filter(Boolean).forEach(word => {
      const next = line ? line + ' ' + word : word
      if (line && measure(next, size) > width) { out.push(line); line = word } else line = next
    })
    if (line) out.push(line)
  })
  return out
}
export function sayRow(say) {
  const lines = wrap(say, ROW.w - 16, SAY.size)
  return lines.length ? { lines, h: lines.length * SAY.line + SAY.pad } : null
}
// title một dòng + note, hoặc title dài không có note thì ngắt làm hai.
export function choiceRow(title, note) {
  if (note || measure(title, 28) <= INNER) return { title, note: note || '' }
  const [first, ...rest] = wrap(title, INNER, PAIR.size)
  return rest.length ? { title: first, more: rest.join(' ') } : { title: first, note: '' }
}
// Lời AI cùng các khối nằm gọn một màn hình khi có thể: dòng nào cũng chỉ một hàng chữ thì khối thấp lại.
export function sizes(rows, sayHeight) {
  const h = rows.some(row => row.note || row.more) ? ROW.h : 70
  const used = (sayHeight ? sayHeight + ROW.gap : 0) + rows.length * (h + ROW.gap), room = HEIGHT - ROW.y
  return { h, y: Math.round((h - 40) / 2), end: used + 30 <= room ? 30 : ROW.end }
}
