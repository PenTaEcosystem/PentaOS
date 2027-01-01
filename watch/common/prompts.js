// Mỗi cạnh ngũ giác là một yêu cầu: tên flow bật cho đồng hồ trước, rồi tới yêu cầu trong PentaKuru (Cài đặt → Đồng hồ & điện thoại);
// điện thoại giữ bản gần nhất, danh sách này chỉ dùng khi chưa nối được máy tính lần nào.
export const MAX_PROMPTS = 15 // 3 vòng ngũ giác
export const DEFAULT_PROMPTS = ['Mở nhạc hợp gu', 'Bài tiếp theo', 'Dừng nhạc', 'Mở video đề xuất', 'Đóng video']

// Ô nhập của Zepp có lúc lưu chuỗi trần, có lúc lưu chuỗi JSON.
export function settingText(value) {
  if (value === null || value === undefined) return ''
  let text = value
  try {
    const parsed = JSON.parse(value)
    if (typeof parsed === 'string') text = parsed
    else if (parsed && typeof parsed.name === 'string') text = parsed.name
  } catch (_) {}
  return String(text).trim()
}

export function readPrompts(saved) {
  let list = saved
  if (typeof saved === 'string') {
    try { list = JSON.parse(saved) } catch (_) { list = null }
  }
  if (!Array.isArray(list)) return DEFAULT_PROMPTS
  list = list.filter(item => typeof item === 'string' && item.trim()).slice(0, MAX_PROMPTS)
  return list.length ? list : DEFAULT_PROMPTS
}
