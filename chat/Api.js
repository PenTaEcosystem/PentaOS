// Gọi cầu nối PentaAI (bin/pentaai-bridge, 127.0.0.1:3901).
.pragma library

var BASE = "http://127.0.0.1:3901"
function call(method, path, body, cb, timeout) {
    var x = new XMLHttpRequest()
    x.open(method, BASE + path)
    x.setRequestHeader("Content-Type", "application/json")
    x.setRequestHeader("X-PentaOS", "1")
    x.timeout = timeout || 30000
    x.onreadystatechange = function () {
        if (x.readyState !== XMLHttpRequest.DONE) return
        var d = null
        try { d = JSON.parse(x.responseText) } catch (e) {}
        if (cb) cb(x.status, d, x.responseText)
    }
    x.send(body === undefined ? null : JSON.stringify(body))
}
function get(path, cb) { call("GET", path, undefined, cb) }
function post(path, body, cb, timeout) { call("POST", path, body, cb, timeout) }
