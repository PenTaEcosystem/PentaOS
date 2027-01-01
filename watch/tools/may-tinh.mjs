// Ghi common/may-tinh.js: địa chỉ và tên đăng nhập của máy đang đóng gói, để đồng hồ tự tìm, không phải gõ.
// Thứ tự thử: Tailscale, mạng nhà, cáp USB. File này chỉ nằm trên máy, không đưa lên git.
import { networkInterfaces, userInfo } from 'node:os'
import { writeFileSync } from 'node:fs'
const ips = Object.entries(networkInterfaces())
  .filter(([name]) => !/^(lo|docker|br-|veth|virbr|vmnet|lxc|podman|cni)/.test(name))
  .flatMap(([, list]) => list.filter(item => item.family === 'IPv4').map(item => item.address))
const tailscale = ips.filter(ip => /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(ip))
const home = ips.filter(ip => /^(192\.168|10|172\.(1[6-9]|2\d|3[01]))\./.test(ip))
const PC = { hosts: [...tailscale, ...home, '127.0.0.1'], user: userInfo().username }
writeFileSync(new URL('../common/may-tinh.js', import.meta.url), `export const PC = ${JSON.stringify(PC)}\n`)
console.log(PC)
