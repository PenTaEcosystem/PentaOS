import test from 'node:test'
import assert from 'node:assert/strict'
import { createController } from '../common/controller.js'
import { createPC, hostUrl } from '../common/pc.js'
import { readPrompts, DEFAULT_PROMPTS } from '../common/prompts.js'
import { sayRow, choiceRow, measure, sizes, onLogo, logoText, logoFace, SAY, PAIR } from '../common/list.js'
import { createPhone, createChooser, phonePrompts, fromPhone } from '../common/phone.js'
import { corners, edgeOf, COLORS, CX, CY, R, SIZE, TOP, fit, unfit, edgeAt, SOURCES, sources, ledAt, LED, ROW } from '../common/dial.js'

const tick = () => new Promise(resolve => setImmediate(resolve))
const prompts = DEFAULT_PROMPTS

function rig(answers, now = (t => () => t += 5000)(0)) { // mặc định đồng hồ trôi nhanh: dải LED đã chạy đủ
  const calls = [], queue = []
  const control = createController({
    request: async (method, params) => {
      calls.push([method, params])
      const next = answers[method].length > 1 ? answers[method].shift() : answers[method][0]
      if (next instanceof Error) throw next
      return next
    },
    render() {},
    now,
    schedule: fn => { queue.push(fn); return queue.length },
    cancel: id => { queue[id - 1] = null }
  })
  const step = async () => { const i = queue.findIndex(Boolean); const fn = queue[i]; queue[i] = null; fn(); await tick() }
  return { control, calls, step, idle: () => !queue.some(Boolean) }
}

test('một chạm: gửi đúng câu lệnh một lần rồi hiện kết quả', async () => {
  const f = rig({
    STATE: [{ step: 'ready', prompts }],
    RUN: [{ task: { id: 't1', phase: 'pending' } }],
    TASK: [{ task: { id: 't1', phase: 'running' } }, { task: { id: 't1', phase: 'completed', message: 'Đang phát: A' } }]
  })
  await f.control.start()
  assert.equal(f.control.view.title, 'Mở nhạc hợp gu')
  assert.equal(f.control.view.message, '') // bình thường chỉ có ngũ giác và yêu cầu
  assert.equal(f.control.swipe(1), true)
  f.control.tap(); f.control.tap(); await tick()
  assert.deepEqual(f.calls.filter(c => c[0] === 'RUN'), [['RUN', { prompt: 'Bài tiếp theo' }]])
  await f.step(); assert.equal(f.control.view.mode, 'running')
  await f.step(); assert.equal(f.control.view.mode, 'done')
  assert.equal(f.control.view.title, 'Đang phát: A')
  await f.step(); assert.equal(f.control.view.mode, 'ready')
})

const choices = n => Array.from({ length: n }, (_, i) => ({ title: `Bài ${i + 1}`, note: 'Ca sĩ' }))
test('máy tính trả danh sách: chạm để chọn, chọn playlist rồi tới bài', async () => {
  const f = rig({
    STATE: [{ step: 'ready', prompts }],
    RUN: [{ task: { id: 't', phase: 'pending' } }],
    TASK: [
      { task: { id: 't', phase: 'choose', message: 'Chọn playlist', choices: choices(2) } },
      { task: { id: 't', phase: 'choose', message: 'Chọn bài', choices: choices(10) } },
      { task: { id: 't', phase: 'completed', message: '**Đang phát:** Bài 9' } }
    ],
    CHOOSE: [{ task: { id: 't', phase: 'pending' } }]
  })
  await f.control.start(); await f.control.tap(); await f.step()
  assert.deepEqual([f.control.view.mode, f.control.view.title, f.control.view.choices.length], ['choose', 'Chọn playlist', 2])
  assert.ok(f.idle()) // đang chờ anh chọn thì không hỏi máy tính liên tục
  assert.equal(f.control.turn(1), false) // để hệ thống cuộn danh sách
  await f.control.choose(5); assert.equal(f.control.view.mode, 'choose') // dòng trống
  await f.control.choose(1); await f.step()
  assert.equal(f.control.view.title, 'Chọn bài')
  f.control.choose(8); f.control.choose(8); await tick(); await f.step()
  assert.deepEqual(f.calls.filter(c => c[0] === 'CHOOSE').map(c => c[1]), [{ id: 't', index: 1 }, { id: 't', index: 8 }])
  assert.deepEqual([f.control.view.mode, f.control.view.title], ['done', 'Đang phát: Bài 9'])
})

test('đang xem danh sách, vuốt phải là bỏ và về ngũ giác', async () => {
  const f = rig({
    STATE: [{ step: 'ready', prompts }], RUN: [{ task: { id: 't', phase: 'pending' } }], CANCEL: [new Error('mạng')],
    TASK: [{ task: { id: 't', phase: 'choose', message: '', choices: choices(3) } }]
  })
  await f.control.start(); await f.control.tap(); await f.step()
  assert.equal(f.control.swipe(-1), true); await tick()
  assert.deepEqual([f.control.view.mode, f.control.view.choices.length, f.calls.at(-1)], ['ready', 0, ['CANCEL', { id: 't' }]])
})

test('sửa yêu cầu trên máy tính: app đang mở đổi theo, giữ câu đang chọn', async () => {
  const f = rig({ STATE: [
    { step: 'ready', prompts }, new Error('mạng'),
    { step: 'ready', prompts: ['Chọn playlist', 'Mở nhạc hợp gu'] }, { step: 'ready', prompts: ['Chọn playlist'] }
  ] })
  await f.control.start()
  await f.step(); assert.equal(f.control.view.mode, 'ready') // mất mạng một nhịp vẫn dùng được
  await f.step(); assert.deepEqual([f.control.view.index, f.control.view.title], [1, 'Mở nhạc hợp gu'])
  await f.step(); assert.deepEqual([f.control.view.index, f.control.view.title], [0, 'Chọn playlist'])
  f.control.destroy(); assert.ok(f.idle())
})

test('ghép máy: hiện mã, chờ duyệt, rồi sẵn sàng', async () => {
  const f = rig({
    STATE: [{ step: 'pair', prompts, message: 'Chạm để ghép' }, { step: 'ready', prompts }],
    PAIR: [{ code: '012345' }],
    PAIR_STATUS: [{ status: 'pending' }, { status: 'approved' }]
  })
  await f.control.start(); await f.control.tap()
  assert.equal(f.control.view.title, '012 345')
  await f.step(); assert.equal(f.control.view.mode, 'code')
  await f.step(); await tick(); assert.equal(f.control.view.mode, 'ready')
})

test('đang chạy thì chạm là dừng; mất mạng lâu thì báo lỗi, không gửi lại lệnh', async () => {
  const f = rig({
    STATE: [{ step: 'ready', prompts }], RUN: [{ task: { id: 't', phase: 'pending' } }],
    CANCEL: [{ task: { id: 't', phase: 'running' } }], TASK: [new Error('mạng')]
  })
  await f.control.start(); await f.control.tap(); await f.control.tap()
  assert.equal(f.calls.at(-1)[0], 'CANCEL')
  for (let i = 0; i < 5; i++) await f.step()
  assert.equal(f.control.view.mode, 'error')
  assert.equal(f.calls.filter(c => c[0] === 'RUN').length, 1)
  assert.ok(f.idle())
})

test('vuốt phải ở câu đầu để hệ thống thoát app; vuốt trái đi vòng', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts }] })
  await f.control.start()
  assert.equal(f.control.swipe(-1), false)
  for (let i = 0; i < 5; i++) f.control.swipe(1)
  assert.equal(f.control.view.index, 0)
})

test('kéo lên/xuống: đi vòng hai chiều, chỉ khi đang chọn', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts }], RUN: [{ task: { id: 't', phase: 'pending' } }], TASK: [{ task: { id: 't', phase: 'running' } }] })
  await f.control.start()
  f.control.turn(-1)
  assert.deepEqual([f.control.view.index, f.control.view.title], [4, 'Đóng video'])
  f.control.turn(1); assert.equal(f.control.view.index, 0)
  await f.control.tap(); f.control.turn(1)
  assert.equal(f.control.view.index, 0)
})

test('ngũ giác đứng yên chính giữa, mỗi yêu cầu một cạnh một màu', () => {
  assert.deepEqual([CX, TOP + SIZE / 2], [432 / 2, CY]) // tâm ảnh trùng tâm vẽ
  const at = corners(CX, CY, R), ys = at.map(v => v.y), xs = at.map(v => v.x)
  assert.ok(Math.abs(Math.min(...ys) - (514 - Math.max(...ys))) <= 1) // khoảng trống trên = dưới
  assert.ok(Math.abs(Math.min(...xs) - (432 - Math.max(...xs))) <= 1) // trái = phải
  assert.equal(new Set(COLORS).size, 5)
  assert.deepEqual([0, 4, 5, 7, -1].map(edgeOf), [0, 4, 0, 2, 4])
})

test('đồng hồ cấp khung nào thì hình vẫn nằm giữa khung đó', () => {
  for (const [width, height] of [[432, 514], [390, 450], [480, 480]]) {
    const at = fit(width, height), face = at({ x: 0, y: TOP, w: SIZE, h: SIZE }), all = at({ x: 0, y: 0, w: 432, h: 514 })
    assert.ok(Math.abs(face.x + face.w / 2 - width / 2) <= 1)
    assert.ok(Math.abs(all.y + all.h / 2 - height / 2) <= 1)
    assert.ok(all.x >= 0 && all.y >= 0 && all.w <= width && all.h <= height)
  }
  assert.deepEqual(fit(432, 514)({ x: 24, y: 84, w: 384, h: 84, radius: 26, color: 1 }), { x: 24, y: 84, w: 384, h: 84, radius: 26, color: 1 })
})

test('đốm sáng chạy vòng quanh, hết một cạnh thì sang cạnh kế, đuôi theo sau', () => {
  const heads = ms => ledAt(ms).filter(d => d.src === 'led0.png').map(d => [Math.round(d.x + d.w / 2), Math.round(d.y + d.h / 2)])
  const at = corners(CX, CY, R).map(v => [v.x, v.y])
  for (let i = 0; i <= 5; i++) assert.deepEqual(heads(i * LED.edgeMs), [at[i % 5]])
  assert.equal(ledAt(12345).length, 8)
  assert.equal(ledAt(0).at(-1).src, 'led0.png') // đầu sáng nằm trên cùng
})

test('máy tính trả lời ngay thì dải LED vẫn chạy đủ rồi mới báo xong; chạm lúc đó không gửi gì thêm', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts }], RUN: [{ task: { id: 'ai-1', phase: 'completed', message: 'Đã gửi' } }] }, () => 0)
  await f.control.start(); await f.control.tap()
  assert.equal(f.control.view.mode, 'running')
  f.control.tap(); await tick()
  assert.deepEqual(f.calls.map(c => c[0]), ['STATE', 'RUN'])
  await f.step(); assert.deepEqual([f.control.view.mode, f.control.view.title], ['done', 'Đã gửi'])
})

test('flow: bấm là máy tính nhận, chờ duyệt thì tự hiện nút, vuốt bỏ thì không hiện lại', async () => {
  const ask = { id: 'flow-1', phase: 'choose', message: 'Báo giá chờ duyệt', choices: [{ title: 'Duyệt', note: '' }, { title: 'Không duyệt', note: '' }] }
  const list = ['Báo giá', ...prompts]
  const f = rig({
    STATE: [{ step: 'ready', prompts: list }, { step: 'ready', prompts: list, event: ask }, { step: 'ready', prompts: list, event: ask },
      { step: 'ready', prompts: list, event: { id: 'flow-1', phase: 'completed', message: 'Xong: Báo giá' } }],
    RUN: [{ task: { id: 'flow-1', phase: 'completed', message: 'Đang chạy: Báo giá' } }],
    CANCEL: [{}]
  })
  await f.control.start(); await f.control.tap()
  assert.deepEqual([f.control.view.mode, f.control.view.title], ['done', 'Đang chạy: Báo giá'])
  await f.step(); assert.equal(f.control.view.mode, 'ready') // làm việc khác được ngay, không phải đợi flow
  await f.step(); assert.deepEqual([f.control.view.mode, f.control.view.choices.length], ['choose', 2])
  f.control.swipe(-1); await tick(); assert.equal(f.control.view.mode, 'ready')
  await f.step(); assert.equal(f.control.view.mode, 'ready')
  await f.step(); assert.deepEqual([f.control.view.mode, f.control.view.title], ['done', 'Xong: Báo giá'])
  assert.equal(f.calls.filter(c => c[0] === 'RUN').length, 1)
})

test('máy tính tắt: năm câu của điện thoại, chỉ câu 2 đổi được, gửi đúng số lệnh', async () => {
  assert.deepEqual(phonePrompts('  Video về lịch sử '), ['Mở playlist', 'Video về lịch sử', 'Đóng video', 'Tắt nhạc', 'Hẹn giờ tắt nhạc'])
  assert.equal(phonePrompts('')[1], 'Mở video kiến thức')
  const sent = [], phone = createPhone(async o => { sent.push(o); return { status: 200, body: JSON.stringify(o.url.endsWith('hello') ? { pentamedia: 1 } : { task: { id: 'phone-1' } }) } })
  await phone.run('Video về lịch sử', 'Video về lịch sử')
  assert.deepEqual([sent[0].url, sent[0].headers['X-PentaOS'], JSON.parse(sent[0].body)], ['http://127.0.0.1:3912/api/run', '1', { slot: 4, text: 'Video về lịch sử' }])
  for (const [text, slot] of [['Mở playlist', 1], ['Đóng video', 5], ['Tắt nhạc', 6], ['Hẹn giờ tắt nhạc', 7]]) {
    await phone.run(text, '')
    assert.equal(JSON.parse(sent.at(-1).body).slot, slot)
  }
  await assert.rejects(phone.run('Xoá hết', ''), /Không có câu lệnh/)
  assert.deepEqual([fromPhone('phone-1'), fromPhone('watch-1'), fromPhone('')], [true, false, false])
})

test('nối được máy tính thì luôn theo PentaKuru, không thì mới sang điện thoại', async () => {
  const alive = { alive: async () => true }, choose = createChooser(alive), pc = { step: 'ready', prompts: ['Của PentaKuru'] }
  const slow = new Promise(done => setTimeout(() => done(pc), 60))
  assert.deepEqual((await choose(slow, '')).prompts, ['Của PentaKuru']) // trả lời chậm vẫn là máy tính
  assert.deepEqual((await choose({ step: 'phone' }, '')).prompts, ['Của PentaKuru']) // mạng chớp một nhịp: giữ nguyên
  assert.equal((await choose({ step: 'phone' }, '')).via, 'phone') // mất thật
  assert.equal((await choose(pc, '')).via, undefined) // máy tính lên lại
  assert.equal((await choose({ step: 'pc' }, '')).via, 'phone') // gạt ngắt trong PentaKuru: chuyển ngay
  assert.equal((await choose({ step: 'pair' }, '')).step, 'pair')
  assert.equal((await createChooser({ alive: async () => false })({ step: 'phone' }, '')).step, 'phone')
})

test('Tailscale treo không bắt Wi-Fi phải đợi', async () => {
  const pc = createPC(o => o.url.includes('100.') ? new Promise(() => {}) : Promise.resolve({ status: 200, body: { pentaos: 1 } }), { get: () => '' }, ['100.1.2.3', '192.168.1.5'])
  const from = Date.now()
  assert.equal(await pc.connect(), 'http://192.168.1.5:3911')
  assert.ok(Date.now() - from < 500)
})

test('đang mở app mà máy tính tắt rồi bật lại: tự đổi danh sách hai chiều', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts }, { step: 'ready', via: 'phone', prompts: phonePrompts('') }, { step: 'ready', prompts }] })
  await f.control.start(); f.control.swipe(1); assert.equal(f.control.view.title, 'Bài tiếp theo')
  await f.step(); assert.deepEqual([f.control.view.via, f.control.view.title, f.control.view.prompts[0]], ['phone', 'Mở video kiến thức', 'Mở playlist'])
  await f.step(); assert.deepEqual([f.control.view.via, f.control.view.prompts[0]], ['', prompts[0]])
})

test('yêu cầu: dùng danh sách từ máy tính, hỏng hoặc trống thì dùng mặc định', () => {
  assert.deepEqual(readPrompts('["Mở nhạc Trịnh"," ","Dừng nhạc"]'), ['Mở nhạc Trịnh', 'Dừng nhạc'])
  for (const bad of [null, '', '{', '[]', '[1]']) assert.deepEqual(readPrompts(bad), DEFAULT_PROMPTS)
})

test('điện thoại dò các địa chỉ, không gửi mã ghép khi dò, không gửi lại lệnh lỗi', async () => {
  assert.equal(hostUrl('100.1.2.3'), 'http://100.1.2.3:3911')
  assert.equal(hostUrl('http://may:4000/'), 'http://may:4000')
  assert.equal(hostUrl('javascript:x y'), '')
  const seen = [], store = { address: '10.0.0.9', hosts: '["http://100.1.2.3:3911"]', token: 'bimat' }
  const pc = createPC(async o => {
    seen.push(o)
    if (o.url.includes('10.0.0.9')) throw new Error('không tới được')
    if (o.url.endsWith('/api/hello')) return { status: 200, body: { pentaos: 1 } }
    throw new Error('đứt giữa chừng')
  }, { get: key => store[key] })
  await assert.rejects(pc.request('/api/watch/run', { prompt: 'x' }), /đứt giữa chừng/)
  assert.deepEqual(seen.map(o => [o.url, !!o.headers['X-Penta-Token']]), [
    ['http://10.0.0.9:3911/api/hello', false],
    ['http://100.1.2.3:3911/api/hello', false],
    ['http://100.1.2.3:3911/api/watch/run', true]
  ])
})

test('không cần gõ gì: ô cài đặt trống vẫn tìm ra máy tính, ưu tiên theo thứ tự', async () => {
  const alive = new Set(['http://100.1.2.3:3911', 'http://192.168.1.5:3911'])
  const fetcher = async o => {
    if (!alive.has(o.url.replace('/api/hello', ''))) throw new Error('không tới được')
    return { status: 200, body: { pentaos: 1 } }
  }
  const known = ['100.1.2.3', '192.168.1.5', '127.0.0.1']
  assert.equal(await createPC(fetcher, { get: () => '' }, known).connect(), 'http://100.1.2.3:3911')
  alive.delete('http://100.1.2.3:3911')
  assert.equal(await createPC(fetcher, { get: key => key === 'address' ? 'sai-dia-chi' : '' }, known).connect(), 'http://192.168.1.5:3911')
})

test('chọn flow rồi chọn việc, xong thì hiện tóm tắt dù trước đó đã vuốt bỏ danh sách duyệt của flow này', async () => {
  const timers = [], sent = []
  let task = { id: 'pick-1', phase: 'choose', message: 'Chọn flow', choices: [{ title: 'Báo giá', note: '2 việc ghi sẵn' }] }, event = null
  const request = async (method, params) => {
    sent.push([method, params && params.id, params && params.index])
    return method === 'STATE' ? { step: 'ready', prompts: ['Chọn flow'], event } : { task }
  }
  const c = createController({ request, render() {}, schedule: fn => timers.push(fn), cancel: () => { timers.length = 0 } })
  const flush = () => new Promise(resolve => setImmediate(resolve))
  const tick = async () => { const fn = timers.pop(); timers.length = 0; if (fn) fn(); await flush() }
  await c.start()
  await c.tap(); await flush()
  assert.equal(c.view.title, 'Chọn flow')
  task = { id: 'pick-1', phase: 'choose', message: 'Chọn việc', choices: [{ title: 'Xi măng' }, { title: 'Thép' }] }
  await c.choose(0); await tick()
  assert.deepEqual([c.view.mode, c.view.title, c.view.choices.length], ['choose', 'Chọn việc', 2])
  task = { id: 'flow-r1', phase: 'completed', message: 'Đang chạy: Báo giá' }
  await c.choose(1); await tick()
  assert.deepEqual(sent.filter(x => x[0] === 'CHOOSE'), [['CHOOSE', 'pick-1', 0], ['CHOOSE', 'pick-1', 1]])

  event = { id: 'flow-r1', phase: 'choose', message: 'Chờ duyệt', choices: [{ title: 'Duyệt' }, { title: 'Không duyệt' }] }
  await c.start()
  assert.equal(c.view.title, 'Chờ duyệt')
  c.swipe(-1)
  event = { id: 'done-r1', phase: 'choose', message: 'Xong: Báo giá', choices: [{ title: '1.900.000 đ' }, { title: 'Mở trên máy tính' }] }
  await tick()
  assert.deepEqual([c.view.mode, c.view.title], ['choose', 'Xong: Báo giá'])
})

test('chạm cạnh nào nhận đúng cạnh đó, vùng giữa và khung nhỏ hơn vẫn đúng', () => {
  const v = corners(CX, CY, R)
  for (const [w, h] of [[432, 514], [390, 450]]) {
    const at = fit(w, h), from = unfit(w, h), hit = (x, y) => { const p = from(at({ x, y })); return edgeAt(p.x, p.y) }
    for (let i = 0; i < 5; i++) {
      const a = v[i], b = v[(i + 1) % 5]
      for (const t of [0.15, 0.5, 0.85]) for (const k of [0.8, 1, 1.1]) { // lệch vào trong, đúng cạnh, lệch ra ngoài
        const x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
        assert.equal(hit(CX + (x - CX) * k, CY + (y - CY) * k), i)
      }
    }
    for (const [x, y] of [[0, 0], [90, 0], [-90, 0], [0, 80], [0, -90]]) assert.equal(hit(CX + x, CY + y), -1)
  }
  for (const s of SOURCES) assert.ok(s.pill.y > Math.max(...v.map(p => p.y))) // nút không đè ngũ giác
})

test('chạm cạnh: nhảy tới yêu cầu đó, chạm lần nữa mới gửi; vòng thiếu câu thì lấy vòng trước', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts: ['a', 'b', 'c', 'd', 'e', 'f', 'g'] }], RUN: [{ task: { id: 't', phase: 'pending' } }], TASK: [{ task: { phase: 'running' } }] })
  await f.control.start()
  f.control.touch(3); assert.equal(f.control.view.title, 'd')
  assert.equal(f.calls.filter(c => c[0] === 'RUN').length, 0)
  f.control.turn(1); f.control.turn(1); f.control.touch(1); assert.equal(f.control.view.title, 'g')
  f.control.touch(4); assert.equal(f.control.view.title, 'e')
  f.control.touch(4); await tick()
  assert.deepEqual(f.calls.at(-1), ['RUN', { prompt: 'e' }])
})

test('mất nối thì tự nối lại, không cần chạm', async () => {
  const off = { step: 'phone', prompts, message: 'Không thấy máy tính' }
  const f = rig({ STATE: [off, off, new Error('Bluetooth'), { step: 'ready', prompts }] })
  await f.control.start(); assert.equal(f.control.view.mode, 'offline')
  await f.step(); await f.step(); assert.equal(f.control.view.mode, 'offline')
  await f.step(); assert.equal(f.control.view.mode, 'ready')
})

test('đang dùng mà mất máy tính thật thì báo ra rồi tự nối lại, không đứng yên với danh sách cũ', async () => {
  const f = rig({ STATE: [{ step: 'ready', prompts }, { step: 'ready', prompts, shaky: true }, { step: 'phone', prompts, message: 'x' }, { step: 'ready', prompts }] })
  await f.control.start(); await f.step(); assert.equal(f.control.view.mode, 'ready')
  await f.step(); assert.equal(f.control.view.mode, 'offline')
  await f.step(); assert.equal(f.control.view.mode, 'ready')
})

test('nút đáy: đổi sang điện thoại rồi về máy tính, máy tính tắt thì nói rõ; câu trả lời cũ tới muộn bị bỏ', async () => {
  const phone = { step: 'ready', via: 'phone', prompts: phonePrompts('') }
  const f = rig({ STATE: [{ step: 'ready', prompts }], SOURCE: [phone, phone, { step: 'ready', prompts }] })
  await f.control.start()
  await f.control.source(''); assert.equal(f.calls.length, 1) // đang ở máy tính rồi
  const late = f.step() // lượt hỏi định kỳ đang bay thì anh bấm đổi
  await f.control.source('phone'); await late
  assert.deepEqual([f.control.view.via, f.control.view.prompts[0], f.calls.at(-1)], ['phone', 'Mở playlist', ['SOURCE', { source: 'phone' }]])
  await f.control.source(''); assert.deepEqual([f.control.view.via, f.control.view.message], ['phone', 'Không thấy máy tính'])
  await f.control.source(''); assert.deepEqual([f.control.view.via, f.control.view.message], ['', ''])
})

test('chọn hẳn điện thoại thì không dò máy tính; gửi hụt thì không tin lần trả lời cũ', async () => {
  const choose = createChooser({ alive: async () => true })
  assert.equal((await choose.phoneOnly('')).via, 'phone')
  assert.match((await createChooser({ alive: async () => false }).phoneOnly('')).message, /tự nối/)
  await choose({ step: 'ready', prompts }, ''); choose.forget()
  assert.equal((await choose({ step: 'phone' }, '')).via, 'phone')
})

const ASK = 'Hôm nay anh muốn làm gì?'
const ready = { step: 'ready', via: 'ai', ai: ASK, prompts: [ASK] }
const offer = (message, say, titles) => ({ task: { id: 'aif-1', phase: 'choose', message, say, choices: titles.map(title => ({ title, note: '' })) } })

test('AI Flow: chạm chỗ nào của tinh thể cũng mở, sáng một nhịp rồi mới đưa năm yêu cầu', async () => {
  let t = 1000
  const f = rig({ STATE: [ready], RUN: [offer('Khoa', '', ['a', 'b', 'c', 'd', 'e'])] }, () => t)
  await f.control.start()
  assert.deepEqual([f.control.view.title, f.control.view.ai], [ASK, ASK])
  f.control.touch(3); await tick()
  assert.deepEqual(f.calls.at(-1), ['RUN', { prompt: ASK, ai: true }])
  assert.equal(f.control.view.mode, 'running') // đang sáng tím
  f.control.tap(); await tick()
  assert.equal(f.calls.filter(c => c[0] === 'CANCEL').length, 0)
  await f.step()
  assert.deepEqual([f.control.view.mode, f.control.view.choices.length, f.control.view.say], ['choose', 5, ''])
})

test('AI Flow: AI nghĩ thì đợi, có sẵn câu kế thì hiện luôn, dừng thì về tinh thể', async () => {
  const f = rig({
    STATE: [ready], RUN: [offer('Khoa', '', ['Đố vui'])],
    CHOOSE: [{ task: { id: 'aif-1', phase: 'running' } }, offer('Câu 2 · đúng 1', 'Đúng rồi!\nCâu kế?', ['A', 'Dừng nhé em']), { task: { id: 'aif-1', phase: 'completed', message: 'Anh đúng 1/1 câu' } }],
    TASK: [{ task: { id: 'aif-1', phase: 'running' } }, offer('Câu 1 · đúng 0', 'Câu đầu?', ['A', 'B', 'Dừng nhé em'])]
  })
  await f.control.start(); await f.control.tap()
  await f.control.choose(0); assert.equal(f.control.view.mode, 'running')
  await f.step(); await f.step()
  assert.equal(f.control.view.say, 'Câu đầu?')
  await f.control.choose(0) // không phải hỏi lại máy tính lần nào
  assert.deepEqual([f.control.view.title, f.control.view.say], ['Câu 2 · đúng 1', 'Đúng rồi!\nCâu kế?'])
  await f.control.choose(-1); assert.equal(f.control.view.mode, 'choose') // chạm vào lời của AI
  await f.control.choose(1); assert.deepEqual([f.control.view.mode, f.control.view.title], ['done', 'Anh đúng 1/1 câu'])
  await f.step(); assert.deepEqual([f.control.view.mode, f.control.view.title], ['ready', ASK])
})

test('AI Flow: PentaKuru tắt mục này thì đồng hồ tự bỏ nút và về ngũ giác', async () => {
  const f = rig({ STATE: [ready, { step: 'ready', via: '', ai: '', prompts }] })
  await f.control.start(); await f.step()
  assert.deepEqual([f.control.view.via, f.control.view.ai, f.control.view.title], ['', '', prompts[0]])
})

test('AI Flow cần máy tính: mất nối thì nói rõ, không lặng lẽ sang điện thoại', async () => {
  const choose = createChooser({ alive: async () => true })
  const off = Promise.resolve({ step: 'phone', message: 'Không thấy máy tính' })
  assert.equal((await choose(off, '', true)).step, 'phone')
  assert.equal((await choose(off, '')).via, 'phone')
})

test('ba nút đáy nằm trong góc bo, không đè nhau; lời AI và lựa chọn dài tự xuống dòng', () => {
  assert.deepEqual(sources('').map(s => s.via), ['', 'phone'])
  const spots = sources(ASK)
  assert.deepEqual(spots.map(s => s.via), ['ai', '', 'phone'])
  spots.forEach((s, i) => {
    assert.ok(measure(s.text, s.size) < s.pill.w)
    if (i) assert.ok(s.pill.x >= spots[i - 1].pill.x + spots[i - 1].pill.w && s.hit.x >= spots[i - 1].hit.x + spots[i - 1].hit.w)
  })
  assert.equal(spots[0].pill.x + spots[2].pill.x + spots[2].pill.w, 432)
  const said = sayRow('Đúng rồi! Sao Kim tự quay mất khoảng 243 ngày.\nCon vật nào có ba trái tim?')
  assert.ok(said.lines.length >= 3 && said.lines.every(line => measure(line, SAY.size) <= ROW.w - 16))
  assert.equal(sayRow(''), null)
  assert.deepEqual(choiceRow('Sao Kim', ''), { title: 'Sao Kim', note: '' })
  const long = choiceRow('Kiểm tra máy còn worktree chưa xóa không', '')
  assert.equal(`${long.title} ${long.more}`, 'Kiểm tra máy còn worktree chưa xóa không')
  assert.ok(PAIR.y * 2 + PAIR.line * 2 <= ROW.h)
})

test('màn hình PentaAI: logo, tên, câu hỏi; năm khối vừa một màn hình không phải cuộn', () => {
  const at = (mode, title, message = '') => ({ via: 'ai', mode, title, message })
  assert.ok(onLogo(at('ready', ASK)) && onLogo({ via: '', mode: 'connecting' }) && !onLogo({ via: '', mode: 'ready' }))
  assert.deepEqual(logoText(at('ready', ASK)), { name: 'PentaAI', ask: ASK, size: 27 })
  assert.equal(logoText(at('running', 'Đố vui')).ask, 'Đố vui')
  assert.deepEqual([logoText(at('offline', 'Mất nối', 'Bật Tailscale')).name, logoFace(at('offline'))], ['Mất nối', 'logo-off'])
  assert.deepEqual([logoFace(at('ready')), logoFace(at('running'), 7)], ['logo', 'logo2'])
  const rows = n => Array.from({ length: n }, () => choiceRow('Kiểm tra worktree', ''))
  const fits = (n, say) => { const said = sayRow(say), s = sizes(rows(n), said && said.h); return s.end < ROW.end }
  assert.ok(fits(5, ''))
  assert.ok(fits(4, 'Em nghe đây. Hôm nay anh muốn nói chuyện gì?'))
  assert.equal(sizes([choiceRow('api128', 'sạch')], 0).h, ROW.h) // có dòng phụ thì khối cao như cũ
})
