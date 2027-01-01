// Ngũ giác đứng yên ở giữa màn hình. Mỗi yêu cầu là một cạnh, cạnh đang chọn sáng lên bằng màu của nó.
// Danh sách chọn: cuộn tới sát đáy màn hình; `end` là khoảng trống sau dòng cuối để nó không kẹt trong góc bo.
export const ROW = { x: 24, y: 84, w: 384, h: 84, gap: 6, end: 80 }
// Màn hình Bip Max 432×514 (docs.zepp.com, Device list), tâm ở (216, 257). Đỉnh trên cách tâm R, cạnh đáy chỉ cách
// R·cos36° ≈ 0,81R, nên tâm vẽ phải thấp hơn tâm màn hình 18px thì khoảng trống trên và dưới hình mới bằng nhau.
export const CX = 216, CY = 257 + 18, R = 186, SIZE = 432, TOP = CY - SIZE / 2
export const EDGES = 5
// Chữ trong ngũ giác. Có lời nhắn thì tên nhường chỗ, lời nhắn nằm ngay dưới; đáy màn hình dành cho nút chọn máy.
export const TITLE = { x: CX - 118, y: CY - 80, w: 236, h: 160 }
export const SHORT = { x: CX - 118, y: CY - 92, w: 236, h: 84 }
export const MESSAGE = { x: CX - 112, y: CY - 4, w: 224, h: 112, text_size: 22 }

// Cạnh i nối đỉnh i với đỉnh i+1, theo chiều kim đồng hồ từ đỉnh trên: xanh dương, đỏ, tím, vàng, xanh lá.
// Cùng thứ tự và màu với art/render.py và trang Đồng hồ trong PentaKuru.
export const COLORS = [0x3b9dff, 0xff4d4d, 0xb26bff, 0xffc933, 0x3ddc84]
export function edgeOf(index) { return ((index % EDGES) + EDGES) % EDGES }

// Chạm gần một cạnh (hoặc phía ngoài cạnh đó) → số thứ tự cạnh; chạm vùng giữa → -1. Toạ độ theo khung 432×514.
const TOUCH = 46 // bề dày vùng chạm tính từ cạnh vào trong
export function edgeAt(x, y) {
  const dx = x - CX, dy = y - CY
  const edge = Math.floor(((Math.atan2(dy, dx) * 180 / Math.PI + 450) % 360) / 72) % EDGES
  const normal = (-54 + 72 * edge) * Math.PI / 180
  return dx * Math.cos(normal) + dy * Math.sin(normal) >= R * Math.cos(Math.PI / 5) - TOUCH ? edge : -1
}

// Nút chọn nơi nhận lệnh ở đáy màn hình: hai nửa, nửa đang nối thì sáng. `hit` cao và rộng hơn hình để dễ bấm.
export const SOURCES = [
  { via: '', text: 'Máy tính', pill: { x: 72, y: 452, w: 142, h: 50, radius: 25 }, hit: { x: 70, y: 440, w: 146, h: 74 } },
  { via: 'phone', text: 'Điện thoại', pill: { x: 218, y: 452, w: 142, h: 50, radius: 25 }, hit: { x: 216, y: 440, w: 146, h: 74 } }
]
// PentaKuru bật AI Flow thì có thêm nút "PentaAI": màn hình logo. Ba nút hẹp hơn, vẫn nằm trong góc bo của màn hình.
const third = (via, text, x, w) => ({ via, text, size: 20, pill: { x, y: 452, w, h: 50, radius: 25 }, hit: { x: x - 2, y: 440, w: w + 4, h: 74 } })
const WITH_AI = [third('ai', 'PentaAI', 50, 98), third('', 'Máy tính', 152, 104), third('phone', 'Điện thoại', 260, 122)]
export function sources(ai) { return ai ? WITH_AI : SOURCES }
// Màn hình PentaAI: logo ở trên, tên, rồi câu hỏi. Lúc AI đang làm thì mảnh trắng của logo chạy vòng quanh.
export const LOGO = { x: 66, y: 10, w: 300, h: 300 }
export const NAME = { x: 46, y: 270, w: 340, h: 50, text_size: 38 }
export const ASK = { x: 28, y: 322, w: 376, h: 90 }
export const TURN_MS = 170
export const SOURCE_MODES = { connecting: 1, pair: 1, ready: 1, done: 1, offline: 1, error: 1 }

export function corners(cx, cy, r) {
  return [0, 1, 2, 3, 4].map(i => {
    const a = (-90 + 72 * i) * Math.PI / 180
    return { x: Math.round(cx + r * Math.cos(a)), y: Math.round(cy + r * Math.sin(a)) }
  })
}

// Số đo ở trên theo khung thiết kế 432×514. Đồng hồ có thể chỉ cấp cho app một khung nhỏ hơn (Bip Max cấp 390×450 khi
// app.json thiếu _pikeCompatibled), nên mọi thứ vẽ ra đều đi qua đây: co theo khung thật và nằm chính giữa khung đó.
export const WIDTH = 432, HEIGHT = 514
export function fit(width, height) {
  const k = Math.min(width / WIDTH, height / HEIGHT)
  const left = (width - WIDTH * k) / 2, top = (height - HEIGHT * k) / 2
  return box => {
    const out = { ...box }
    if ('x' in box) out.x = Math.round(left + box.x * k)
    if ('y' in box) out.y = Math.round(top + box.y * k)
    for (const key of ['w', 'h', 'radius', 'text_size']) if (key in box) out[key] = Math.round(box[key] * k)
    return out
  }
}

// Ngược lại của fit: điểm chạm trên màn hình thật → toạ độ khung thiết kế.
export function unfit(width, height) {
  const k = Math.min(width / WIDTH, height / HEIGHT)
  return point => ({ x: (point.x - (width - WIDTH * k) / 2) / k, y: (point.y - (height - HEIGHT * k) / 2) / k })
}

// Lúc gửi lệnh: một đốm sáng có đuôi chạy vòng quanh ngũ giác theo chiều kim đồng hồ. Không dùng màu của các lệnh.
export const LED = { edgeMs: 360, sizes: [48, 44, 40, 36, 32, 28, 24, 20], gap: 0.085 } // đầu sáng to, đuôi nhỏ và mờ dần
export function ledAt(ms) {
  const at = corners(CX, CY, R)
  return LED.sizes.map((size, tail) => {
    const p = ((ms / LED.edgeMs - tail * LED.gap) % EDGES + EDGES) % EDGES
    const from = at[Math.floor(p)], to = at[(Math.floor(p) + 1) % EDGES], t = p % 1
    return { x: from.x + (to.x - from.x) * t - size / 2, y: from.y + (to.y - from.y) * t - size / 2, w: size, h: size, src: `led${tail}.png` }
  }).reverse() // đầu vẽ sau cùng nên nằm trên đuôi
}
