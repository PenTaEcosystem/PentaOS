// Gọi phần quản trị (penta-bo-cai-may) ở 127.0.0.1:3907
import QtQuick

QtObject {
    property string ma: ""

    function docMa() {
        const x = new XMLHttpRequest()
        x.open("GET", "file:///run/penta-bo-cai/ma", false)
        try { x.send(); ma = x.responseText.trim() } catch (e) { ma = "" }
    }
    // xong(duLieu, loi): loi rỗng là thành công
    function goi(duong, guiDi, xong) {
        if (!ma) docMa()
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return
            let d = null
            try { d = JSON.parse(x.responseText) } catch (e) {}
            if (x.status === 200 && d !== null) return xong(d, "")
            if (x.status === 403) ma = ""          // phần quản trị vừa khởi động lại, đọc mã mới ở lần sau
            xong(null, d && d.loi ? d.loi : "Chưa kết nối được với bộ cài. Thử lại sau vài giây.")
        }
        x.open(guiDi ? "POST" : "GET", "http://127.0.0.1:3907" + duong)
        x.setRequestHeader("X-Penta-Ma", ma)
        x.send(guiDi ? JSON.stringify(guiDi) : undefined)
    }
    function gb(b) { return b >= 1e12 ? (b / 1e12).toFixed(1).replace(".", ",") + " TB" : Math.round(b / 1e9) + " GB" }
}
