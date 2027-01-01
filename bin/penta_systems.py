"""Hệ thống chạy nền (Docker) cài từ Frappe Store / Penta Store: liệt kê, bật, tắt, mở app bên trong.

Mọi app Frappe (ERPNext, Learning, CRM...) dùng chung MỘT máy chủ, nên bật/tắt theo máy chủ.
Bật/tắt đi qua lệnh sẵn có của từng kho: penta-frappe, penta-suite.
Không gọi docker khi Docker đang ngủ: docker.socket sẽ đánh thức nó dậy.
"""
import fcntl
import os
import subprocess
import threading
import time
import urllib.request

HOME = os.path.expanduser("~")
BIN = os.path.join(HOME, ".local/bin")
SHARE = os.path.join(HOME, ".local/share/penta")
ICONS = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(__file__))), "chat/logos/frappe")
FRAPPE_URL = "http://localhost:8090"

# mã app (như trong penta-frappe) -> tên, đường dẫn mở, mô tả. Khớp catalog/frappe.json của PentaStore-App.
# App nền (framework, payments, telephony) không có giao diện riêng nên không hiện.
FRAPPE_APPS = {
    "erpnext": ("ERPNext", "/app", "Kế toán, bán hàng, mua hàng, kho, sản xuất"),
    "hrms": ("Frappe HR", "/app/hr", "Nhân sự và tính lương"),
    "lending": ("Frappe Lending", "/app/lending", "Quản lý cho vay"),
    "crm": ("Frappe CRM", "/crm", "CRM cho đội bán hàng"),
    "helpdesk": ("Frappe Helpdesk", "/helpdesk", "Yêu cầu hỗ trợ của khách"),
    "webshop": ("Frappe Webshop", "/app", "Cửa hàng trực tuyến nối với ERPNext"),
    "suite": ("Frappe Suite", "/suite", "Bộ văn phòng"),
    "raven": ("Raven", "/raven", "Nhắn tin nhóm"),
    "gameplan": ("Gameplan", "/g", "Thảo luận theo chủ đề"),
    "wiki": ("Frappe Wiki", "/wiki-app", "Tài liệu và cẩm nang nội bộ"),
    "lms": ("Frappe Learning", "/lms", "Khóa học trực tuyến"),
    "education": ("Frappe Education", "/app/education", "Quản lý trường học"),
    "marley": ("Marley Health", "/app", "Phòng khám và bệnh viện"),
    "builder": ("Frappe Builder", "/builder", "Dựng trang web kéo thả"),
    "insights": ("Frappe Insights", "/insights", "Phân tích dữ liệu"),
    "print-designer": ("Print Designer", "/app", "Thiết kế mẫu in"),
}
# phần của Penta Business -> tên, project Docker, địa chỉ kiểm tra
BUSINESS_PARTS = {
    "erpnext": ("Penta ERP", "erpnext", "http://localhost:8080/api/method/ping"),
    "chatwoot": ("Chat khách hàng", "chatwoot", "http://localhost:3000/api"),
    "mattermost": ("Team Chat", "mattermost", "http://localhost:8065/team/api/v4/system/ping"),
}

_jobs = {}                  # id hệ thống -> {"op": "start"|"stop"|"", "error": str, "open": url}
_lock = threading.Lock()


def _read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def _frappe_installed():
    return _read(os.path.join(SHARE, "frappe/installed")).split()


def _registry():
    """Các hệ thống ĐÃ CÀI trên máy này."""
    out = []
    have = _frappe_installed()
    if have:
        out.append({"id": "frappe", "store": "Frappe Store", "name": "Máy chủ Frappe",
                    "apps": [FRAPPE_APPS[a][0] for a in have if a in FRAPPE_APPS],
                    "icon": "frappe-store", "cmd": ["penta-frappe"], "arg": [],
                    "projects": ["penta-frappe"], "ping": [FRAPPE_URL + "/api/method/ping"],
                    "installing": os.path.join(HOME, ".cache/penta-frappe/lock")})
    word = _read(os.path.join(SHARE, "suites/business/installed")).split()
    parts = [p for p in (word[1].split(",") if len(word) > 1 else []) if p in BUSINESS_PARTS]
    if parts:
        info = [BUSINESS_PARTS[p] for p in parts]
        out.append({"id": "business", "store": "Penta Store", "name": "Penta Business",
                    "apps": [i[0] for i in info], "icon": "penta-store",
                    "cmd": ["penta-suite"], "arg": ["business"],
                    "projects": [i[1] for i in info], "ping": [i[2] for i in info], "installing": ""})
    return out


def _find(sid):
    return next((s for s in _registry() if s["id"] == sid), None)


def _docker_awake():
    return subprocess.run(["systemctl", "is-active", "--quiet", "docker.service"]).returncode == 0


def _containers():
    """[(id, project, đang chạy?)] của mọi container thuộc docker compose."""
    if not _docker_awake():
        return []
    try:
        r = subprocess.run(["docker", "ps", "-a", "--no-trunc", "--format",
                            '{{.ID}}\t{{.Label "com.docker.compose.project"}}\t{{.State}}\t{{.Label "com.docker.compose.oneoff"}}'],
                           capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return []
    rows = [l.split("\t") for l in r.stdout.splitlines()]
    return [(c[0], c[1], c[2] == "running") for c in rows if len(c) == 4 and c[1] and c[3] != "True"]


def _ping(urls):
    for u in urls:
        try:
            with urllib.request.urlopen(u, timeout=3) as r:
                if r.status >= 400:
                    return False
        except OSError:
            return False
    return True


def _ram(ids):
    """Tổng RAM thật (byte), tính như docker stats: bỏ phần đệm tệp ít dùng."""
    total = 0
    for i in ids:
        d = f"/sys/fs/cgroup/system.slice/docker-{i}.scope/"
        try:
            cache = next((int(l.split()[1]) for l in _read(d + "memory.stat").splitlines()
                          if l.startswith("inactive_file ")), 0)
            total += max(0, int(_read(d + "memory.current") or 0) - cache)
        except ValueError:
            pass
    return total


def _state(s, rows):
    """on: dùng được | off | starting | stopping | partial: còn sót vài phần đang chạy."""
    op = _jobs.get(s["id"], {}).get("op")
    if op:
        return "starting" if op == "start" else "stopping"
    mine = [r for r in rows if r[1] in s["projects"]]
    up = [r for r in mine if r[2]]
    if not up:
        return "off"
    if _ping(s["ping"]):
        return "on"
    return "starting" if len(up) == len(mine) else "partial"


def list_systems():
    rows = _containers()
    return [{"id": s["id"], "store": s["store"], "name": s["name"], "apps": s["apps"], "icon": s["icon"],
             "state": _state(s, rows), "error": _jobs.get(s["id"], {}).get("error", ""),
             "ram": _ram([r[0] for r in rows if r[1] in s["projects"] and r[2]])} for s in _registry()]


def _installing(path):
    """Kho đang cài/gỡ app (giữ khóa tệp)? Bật tắt lúc đó sẽ làm hỏng lần cài."""
    if not path or not os.path.exists(path):
        return False
    with open(path) as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return False
        except OSError:
            return True


def _work(s, op, job):
    error = ""
    try:
        r = subprocess.run([os.path.join(BIN, s["cmd"][0]), op, *s["arg"]], stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600)
        if r.returncode:
            error = (r.stdout.strip().splitlines() or ["không rõ lỗi"])[-1][:200]
        # Container thoát dở khi tắt máy sẽ bị Docker tự bật lại lần sau (on-failure), thành "chạy dở".
        # Hệ thống chỉ chạy khi anh bật, nên bỏ tự bật lại.
        ids = [c[0] for c in _containers() if c[1] in s["projects"]]
        if ids:
            subprocess.run(["docker", "update", "--restart=no", *ids], capture_output=True, timeout=60)
        if op == "start" and not error:
            end = time.time() + 240
            while not _ping(s["ping"]):
                if time.time() > end:
                    error = "Đã bật nhưng chưa trả lời sau 4 phút"
                    break
                time.sleep(2)
    except subprocess.TimeoutExpired:
        error = "Quá 10 phút chưa xong"
    except OSError as e:
        error = f"Không chạy được {s['cmd'][0]}: {e.strerror}"
    with _lock:
        url = "" if error else job["open"]
        job.update(op="", error=error, open="")
    if url:
        _browse(url)


def switch(sid, op, then_open=""):
    s = _find(sid)
    if not s or op not in ("start", "stop"):
        return {"ok": False, "error": "Không có hệ thống này"}
    if _installing(s["installing"]):
        return {"ok": False, "error": "Kho đang cài hoặc gỡ app, chờ xong rồi bật tắt"}
    with _lock:
        job = _jobs.get(sid)
        if job and job["op"]:
            if job["op"] == op == "start":
                job["open"] = then_open or job["open"]
                return {"ok": True, "wait": True}
            return {"ok": False, "error": "Đang bật hoặc tắt, chờ xong đã"}
        job = _jobs[sid] = {"op": op, "error": "", "open": then_open}
    threading.Thread(target=_work, args=(s, op, job), daemon=True).start()
    return {"ok": True, "wait": True}


def _browse(url):
    subprocess.Popen(["setsid", "-f", "xdg-open", url], stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def apps():
    """App Frappe đã cài, để hiện chung với app khác trong PentaApp."""
    return [{"id": "frappe:" + a, "name": FRAPPE_APPS[a][0], "comment": FRAPPE_APPS[a][2],
             "icon": "file://" + os.path.join(ICONS, a + ".png"), "penta": True}
            for a in _frappe_installed() if a in FRAPPE_APPS]


def open_app(aid):
    """Mở app trong trình duyệt. Máy chủ đang tắt thì bật trước, lên rồi mới mở ("wait")."""
    app = aid.split(":", 1)[1]
    if app not in FRAPPE_APPS or app not in _frappe_installed():
        return {"ok": False, "error": "App chưa được cài"}
    url = FRAPPE_URL + FRAPPE_APPS[app][1]
    if _jobs.get("frappe", {}).get("op") != "stop" and _ping([FRAPPE_URL + "/api/method/ping"]):
        _browse(url)
        return {"ok": True}
    return switch("frappe", "start", url)
