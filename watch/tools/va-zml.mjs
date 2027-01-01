// ZML 0.0.50 có `class{set=new Set}`, trình biên dịch của đồng hồ (QuickJS 2020) báo "invalid property name". Đổi tên biến đó.
// Tự chạy sau `npm install` (postinstall); không còn mẫu này thì bỏ qua.
import { readFileSync, writeFileSync } from 'node:fs'
for (const name of ['app', 'page', 'side']) {
  const file = new URL(`../node_modules/@zeppos/zml/dist/zml-${name}.js`, import.meta.url)
  const code = readFileSync(file, 'utf8')
  const fixed = code
    .replace(/([{;])set(?==\s*(?:\/\*.*?\*\/\s*)?new Set\b)/g, '$1_set')
    .replace(/this\.set(?=\s*=\s*new Set|\.(?:add|delete|clear|has|forEach|size)\b|\))/g, 'this._set')
  if (fixed !== code) { writeFileSync(file, fixed); console.log(`đã vá zml-${name}.js`) }
}
