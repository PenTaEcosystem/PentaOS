#!/usr/bin/env python3
"""Thử flow ↔ đồng hồ của bin/pentaphone-link: kho SQLite tạm, cầu nối và PentaKuru giả. Không đụng dữ liệu thật.
Chạy: python3 ~/pentaos-shell/tests/test_watch_flow.py"""
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BIN = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin", "pentaphone-link")
loader = importlib.machinery.SourceFileLoader("phonelink", BIN)
import sys
sys.dont_write_bytecode = True
L = importlib.util.module_from_spec(importlib.util.spec_from_loader("phonelink", loader))
loader.exec_module(L)

RUNS, STARTED, ANSWERS, STOPPED, KURU_CMDS = {}, [], [], [], []
ROUTES, CHATS, REPLIES, SUMS = [], [], [], []
OPENED, NOTIFIED = [], []
L.open_result = OPENED.append
L.notify_done = NOTIFIED.append
AI_SUMMARY = ["**1.900.000 đ** :: Tổng 20 bao\nGiao thứ Sáu :: Kho Bình Tân"]
GATE = threading.Event()          # PentaAI giả chỉ trả lời khi mở cổng


def serve(handler):
    s = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s, f"http://127.0.0.1:{s.server_port}"


class Quiet(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def out(self, code, o):
        b = json.dumps(o).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def body(self):
        return json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")


class Bridge(Quiet):
    def do_GET(self):
        if self.path.startswith("/chat/poll"):
            GATE.wait(5)
            i = int(self.path.split("id=c")[1].split("&")[0])
            return self.out(200, {"n": 0, "done": True, "reply": REPLIES[i], "session": "phien-1", "stopped": False})
        st = RUNS.get(self.path.split("id=")[-1])
        self.out(200 if st else 404, st or {"error": "không có"})

    def do_POST(self):
        r = self.body()
        if self.path == "/chat/start":
            CHATS.append(r)
            return self.out(200, {"id": f"c{len(CHATS) - 1}"})
        if self.path == "/flow/start":
            if r["name"] == "Tóm tắt":               # AI rút gọn kết quả
                SUMS.append(r)
                RUNS["s1"] = {"id": "s1", "status": "done", "steps": [{"kind": "agent", "status": "done", "output": AI_SUMMARY[0]}]}
                return self.out(200, {"id": "s1"})
            fid = f"r{len(STARTED) + 1}"
            STARTED.append(r)
            RUNS[fid] = {"id": fid, "status": "running", "steps": [{"name": "Tính giá", "kind": "agent", "status": "run", "node": "a", "output": ""}]}
            return self.out(200, {"id": fid})
        if self.path == "/flow/answer":
            ANSWERS.append(r)
            step = next((s for s in RUNS[r["id"]]["steps"] if s["status"] == "ask" and s["node"] == r["node"]), None)
            if step:
                step["status"] = "done"
            return self.out(200, {"ok": bool(step)})
        STOPPED.append(r["id"])
        self.out(200, {"ok": True})


AI_FLOW = [None]                  # mục AI Flow trong PentaKuru; None = bản cũ
READY = [True]                    # nút gạt kết nối đồng hồ trong PentaKuru


class Kuru(Quiet):
    def do_GET(self):
        self.out(200, {"windows_ready": READY[0]})

    def do_POST(self):
        r = self.body()
        if self.path.endswith("/prompts"):
            names = [x["name"] for x in ROUTES] or ["Mở nhạc", "Báo giá"]
            return self.out(200, {"prompts": names, **({"routes": ROUTES} if ROUTES else {}),
                                  **({"ai_flow": AI_FLOW[0]} if AI_FLOW[0] else {})})
        KURU_CMDS.append(r)
        self.out(200, {"task": {"id": "k1", "phase": "running", "message": ""}})


class FlowOnWatch(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.TemporaryDirectory()
        L.DB_DIR = cls.dir.name
        L.DEVICES_FILE = os.path.join(cls.dir.name, "devices.json")
        L.KURU_PREFS = os.path.join(cls.dir.name, "none")
        _, L.BRIDGE = serve(Bridge)
        _, L.KURU = serve(Kuru)
        L.H.TOKEN = "phone"
        _, cls.url = serve(L.H)
        with open(L.DEVICES_FILE, "w") as f:
            json.dump([{"kind": "watch", "name": "Bip Max", "hash": L.h("watch")}], f)

    def setUp(self):
        GATE.set()
        L.AI_RUNS.clear()
        L.PICKS.clear()
        for x in (RUNS, STARTED, ANSWERS, STOPPED, KURU_CMDS, ROUTES, CHATS, REPLIES, SUMS, OPENED, NOTIFIED):
            x.clear()
        for n in os.listdir(self.dir.name):
            if n.startswith("kho"):
                os.remove(os.path.join(self.dir.name, n))
        with open(os.path.join(self.dir.name, "kho.ini"), "w") as f:
            f.write("[General]\nName=PentaAI\n")
        c = L.flow_db()
        with c:
            c.execute("INSERT INTO agents VALUES('ag', ?, 1)", (json.dumps({"id": "ag", "name": "Báo giá", "role": "Tính"}),))
            for i, (fid, name, agent) in enumerate((("f1", "Báo giá", "ag"), ("f2", "Tin sáng", "ag"), ("f3", "Hỏng", "mất"))):
                c.execute("INSERT INTO flows VALUES(?,?,?)", (fid, json.dumps(
                    {"id": fid, "name": name, "sheet": "s", "steps": [{"id": "a", "kind": "agent", "agent": agent, "job": ""}]}), i))
        c.close()

    def call(self, path, body=None, token="watch", local=False):
        h = {"Content-Type": "application/json"}
        h.update({"X-PentaOS": "1"} if local else {"X-Penta-Token": token} if token else {})
        r = urllib.request.Request(self.url + path, json.dumps(body).encode() if body is not None else None, h)
        try:
            with urllib.request.urlopen(r, timeout=10) as x:
                return x.status, json.load(x)
        except urllib.error.HTTPError as e:
            return e.code, json.load(e)

    FLOW = "Báo giá (2)"

    def on(self, fid="f1", task="Báo giá 20 bao xi măng"):
        self.assertEqual(self.call("/api/flow/watch", {"id": fid, "on": True, "task": task}, "phone")[0], 200)

    def state(self):
        code, d = self.call("/api/watch/state")
        self.assertEqual(code, 200)
        return d

    def test_only_enabled_and_runnable_flows_are_added(self):
        self.assertEqual(self.state()["prompts"], ["Mở nhạc", "Báo giá"])
        self.on("f1"), self.on("f3")
        self.assertEqual(self.state()["prompts"], ["Mở nhạc", "Báo giá", "Báo giá (2)"])   # năm câu lệnh đứng trước
        d = self.call("/api/flows", token="phone")[1]
        f = {x["id"]: x for x in d["flows"]}
        self.assertTrue(f["f1"]["watch"]["on"] and not f["f2"]["watch"]["on"])
        self.assertTrue(f["f3"]["problem"] and not f["f1"]["problem"])
        self.assertTrue(d["watch"]["paired"] and d["watch"]["seen"])

    def test_who_may_choose_flows(self):
        body = {"id": "f1", "on": True}
        self.assertEqual(self.call("/api/flow/watch", body, "watch")[0], 403)       # đồng hồ không tự bật
        self.assertEqual(self.call("/api/flow/watch", body, "")[0], 403)
        self.assertEqual(self.call("/api/flows", token="watch")[0], 403)
        self.assertEqual(self.call("/api/flow/watch", body, local=True)[0], 200)     # PentaKuru cùng máy
        self.assertEqual(self.call("/api/flows", local=True)[0], 200)
        self.assertEqual(self.call("/api/flow/watch", {"id": "zz", "on": True}, "phone")[0], 404)

    def test_toggle_keeps_the_task_and_the_flow(self):
        self.on()
        self.call("/api/flow/watch", {"id": "f1", "on": False}, "phone")
        f = {x["id"]: x for x in self.call("/api/flows", token="phone")[1]["flows"]}["f1"]
        self.assertEqual(f["watch"], {"on": False, "task": "Báo giá 20 bao xi măng"})
        with L.flow_db() as c:
            saved = json.loads(c.execute("SELECT data FROM flows WHERE id='f1'").fetchone()["data"])
        self.assertEqual((saved["sheet"], len(saved["steps"])), ("s", 1))

    def test_run_approve_finish(self):
        self.on()
        code, d = self.call("/api/watch/run", {"prompt": self.FLOW})
        self.assertEqual((code, d["task"]["phase"], d["task"]["message"]), (200, "completed", "Đang chạy: Báo giá"))
        self.assertEqual((STARTED[0]["task"], KURU_CMDS), ("Báo giá 20 bao xi măng", []))
        self.assertIsNone(self.state()["event"])
        code, d = self.call("/api/watch/run", {"prompt": self.FLOW})                 # bấm lại khi đang chạy
        self.assertEqual((len(STARTED), d["task"]["message"]), (1, "Đang chạy: Tính giá"))

        RUNS["r1"]["steps"] = [{"name": "Tính giá", "status": "done", "node": "a", "output": "**1.900.000 đ**"},
                               {"name": "Duyệt", "kind": "approve", "status": "ask", "node": "b", "output": ""}]
        e = self.state()["event"]
        self.assertEqual((e["id"], e["phase"], [c["title"] for c in e["choices"]]), ("flow-r1", "choose", ["Duyệt", "Không duyệt"]))
        self.assertEqual(e["choices"][0]["note"], "1.900.000 đ")
        self.call("/api/watch/cancel", {"id": "flow-r1"})                            # vuốt bỏ: flow vẫn chờ
        self.assertEqual((STOPPED, self.state()["event"]["phase"]), ([], "choose"))
        code, d = self.call("/api/watch/choose", {"id": "flow-r1", "index": 0})
        self.assertEqual((code, d["task"]["message"]), (200, "Đã duyệt"))
        self.assertEqual((ANSWERS[0]["node"], ANSWERS[0]["ok"]), ("b", True))
        self.assertEqual(self.call("/api/watch/choose", {"id": "flow-r1", "index": 0})[0], 409)

        RUNS["r1"]["status"] = "done"
        self.finish()
        e = self.state()["event"]
        self.assertEqual((e["id"], e["message"], e["choices"][0]), ("done-r1", "Xong: Báo giá", {"title": "1.900.000 đ", "note": ""}))
        self.call("/api/watch/cancel", {"id": "done-r1"})
        self.assertIsNone(self.state()["event"])                                     # vuốt bỏ rồi thì không hiện lại
        self.call("/api/watch/run", {"prompt": self.FLOW})
        self.assertEqual(len(STARTED), 2)

    def test_ai_flow_over_http(self):
        L.aiflow.ECHO = 0
        run = lambda: self.call("/api/watch/run", {"prompt": "Hôm nay anh muốn làm gì?", "ai": True})
        self.assertNotIn("ai", self.call("/api/watch/state")[1])          # PentaKuru bản cũ hoặc đang tắt
        self.assertEqual(run()[0], 409)
        AI_FLOW[0] = {"on": True, "model": "opus", "name": "Khoa", "you": "anh", "ask": "Làm gì đây anh?", "asks": []}
        try:
            st = self.call("/api/watch/state")[1]
            self.assertEqual((st["ai"], st["prompts"][0]), ({"ask": "Làm gì đây anh?"}, "Mở nhạc"))   # năm câu cũ còn nguyên
            t = run()[1]["task"]
            self.assertEqual((t["phase"], len(t["choices"]), CHATS), ("choose", 5, []))
            self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 0}, "")[0], 403)
            code, d = self.call("/api/watch/choose", {"id": t["id"], "index": 0})
            self.assertEqual((code, d["task"]["id"], d["task"]["message"]), (200, t["id"], "Chọn flow"))
            names = [c["title"] for c in d["task"]["choices"]]
            d = self.call("/api/watch/choose", {"id": t["id"], "index": names.index("Báo giá")})[1]
            self.assertEqual((d["task"]["phase"], d["task"]["id"], len(STARTED)), ("completed", t["id"], 1))
            REPLIES.append("Anh sao rồi?\n[[CHON:Mệt|Vui]]")
            t = run()[1]["task"]
            d = self.call("/api/watch/choose", {"id": t["id"], "index": 3})[1]
            for _ in range(100):
                d = self.call("/api/watch/status", {"id": t["id"]})[1]
                if d["task"]["phase"] != "running":
                    break
                time.sleep(.02)
            self.assertEqual((d["task"]["say"], d["task"]["choices"][0]["title"]), ("Anh sao rồi?", "Mệt"))
            self.assertEqual((CHATS[0]["model"], CHATS[0]["mode"], CHATS[0]["quiet"]), ("opus", "chat", True))      # không công cụ, không vào hồ sơ
            self.assertEqual(self.call("/api/watch/cancel", {"id": t["id"]})[1]["task"]["phase"], "cancelled")
            READY[0] = False
            self.assertEqual(run()[0], 409)
        finally:
            AI_FLOW[0], READY[0] = None, True

    def test_reject_error_and_bad_index(self):
        self.on()
        self.call("/api/watch/run", {"prompt": self.FLOW})
        RUNS["r1"]["steps"] = [{"name": "Duyệt", "status": "ask", "node": "b"}]
        self.assertEqual(self.call("/api/watch/choose", {"id": "flow-r1", "index": 5})[0], 409)
        self.assertEqual(self.call("/api/watch/choose", {"id": "flow-r1", "index": 1})[1]["task"]["message"], "Không duyệt")
        self.assertIs(ANSWERS[0]["ok"], False)
        RUNS["r1"].update(status="done", steps=[{"name": "Tính giá", "status": "error", "output": "x"}])
        e = self.state()["event"]
        self.assertEqual((e["phase"], e["message"]), ("error", "Báo giá lỗi ở bước Tính giá"))

    def test_watch_cannot_touch_runs_from_elsewhere(self):
        run = self.call("/api/flow/start", {"flow": "f1", "task": "việc riêng"}, "phone")[1]
        RUNS[run["id"]]["steps"] = [{"name": "Duyệt", "status": "ask", "node": "b"}]
        self.assertIsNone(self.state()["event"])
        for a in ("choose", "cancel", "status"):
            self.assertEqual(self.call("/api/watch/" + a, {"id": "flow-" + run["id"], "index": 0})[0], 404)
        self.assertEqual((ANSWERS, STOPPED), ([], []))

    def test_other_requests_still_go_to_pentakuru(self):
        self.on()
        self.assertEqual(self.call("/api/watch/run", {"prompt": "Mở nhạc"})[1]["task"]["id"], "k1")
        self.assertEqual((KURU_CMDS[0]["command"], STARTED), ("Mở nhạc", []))

    def test_bridge_down(self):
        self.on()
        old, L.BRIDGE = L.BRIDGE, "http://127.0.0.1:9"
        try:
            self.assertEqual(self.call("/api/watch/run", {"prompt": self.FLOW})[0], 502)
            self.assertIn("Báo giá", self.state()["prompts"])
        finally:
            L.BRIDGE = old

    def test_double_tap_runs_once(self):
        self.on()
        ts = [threading.Thread(target=self.call, args=("/api/watch/run", {"prompt": self.FLOW})) for _ in range(4)]
        [t.start() for t in ts], [t.join() for t in ts]
        self.assertEqual(len(STARTED), 1)


    # ---- năm câu lệnh tự chọn nơi nhận ----
    def slots(self):
        ROUTES.extend([{"name": "Mở nhạc", "to": "kuru", "flow": "", "task": ""},
                       {"name": "Tóm tắt thư", "to": "pentaai", "flow": "", "task": "Tóm tắt thư mới hôm nay"},
                       {"name": "Giá sáng nay", "to": "flow", "flow": "f1", "task": "Báo giá thép"}])   # mã flow của cài đặt cũ

    def wait(self, tid, source="watch"):
        for _ in range(200):
            if L.AI_RUNS[tid]["phase"] != "running":
                return
            time.sleep(0.02)
        self.fail("PentaAI giả không trả lời")

    def test_music_only_user_never_touches_penta_ai(self):
        ROUTES.append({"name": "Mở nhạc", "to": "kuru", "flow": "", "task": ""})
        self.assertEqual(self.state()["prompts"], ["Mở nhạc"])
        self.call("/api/watch/run", {"prompt": "Mở nhạc"})
        self.assertEqual((len(KURU_CMDS), CHATS, STARTED), (1, [], []))

    def test_each_command_goes_to_its_own_place(self):
        self.slots()
        self.on("f1"), self.on("f2")
        self.assertEqual(self.state()["prompts"], ["Mở nhạc", "Tóm tắt thư", "Giá sáng nay", "Báo giá", "Tin sáng"])
        self.call("/api/watch/run", {"prompt": "Mở nhạc"})
        d = self.call("/api/watch/run", {"prompt": "Giá sáng nay"})[1]
        self.assertEqual((d["task"]["phase"], len(d["task"]["choices"])), ("choose", 3))       # luôn hỏi, không chạy flow cố định
        self.assertEqual((len(KURU_CMDS), STARTED), (1, []))
        self.call("/api/watch/choose", {"id": d["task"]["id"], "index": 1})
        self.assertEqual((STARTED[0]["name"], STARTED[0]["task"]), ("Báo giá", "Báo giá thép"))

    def test_penta_ai_answers_with_choices_then_result(self):
        self.slots()
        GATE.clear()
        REPLIES.extend(["Có 2 thư.\n[[CHON:Đọc thư nào?|Anh Nam :: hợp đồng|Kho Bình Tân]]", "Hợp đồng ký thứ Sáu\n\nChi tiết dài"])
        t = self.call("/api/watch/run", {"prompt": "Tóm tắt thư"})[1]["task"]
        self.assertEqual((t["phase"], t["message"]), ("completed", "PentaAI đang làm"))
        self.call("/api/watch/run", {"prompt": "Tóm tắt thư"})                       # bấm lại: không hỏi hai lần
        self.assertIsNone(self.state()["event"])
        GATE.set()
        self.wait(t["id"])
        self.assertEqual(len(CHATS), 1)
        self.assertTrue(CHATS[0]["prompt"].endswith("Tóm tắt thư mới hôm nay"))
        e = self.state()["event"]
        self.assertEqual((e["phase"], e["message"], e["choices"][0]), ("choose", "Đọc thư nào?", {"title": "Anh Nam", "note": "hợp đồng"}))
        for bad in (2, -1, "0", None):
            self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": bad})[0], 409)
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 0})[1]["task"]["message"], "Đã chọn: Anh Nam")
        self.wait(t["id"])
        self.assertEqual((CHATS[1]["session"], CHATS[1]["prompt"].endswith("Tôi chọn: Anh Nam")), ("phien-1", True))
        self.assertEqual(self.state()["event"]["message"], "Hợp đồng ký thứ Sáu")
        self.assertIsNone(self.state()["event"])
        time.sleep(0.05)
        chat = L.get_chat(L.list_chats()[0]["id"])                                    # cả cuộc hỏi đáp nằm trong PentaAI
        self.assertEqual((len(chat["messages"]), chat["title"]), (4, "Đồng hồ: Tóm tắt thư mới hôm nay"))
        self.assertNotIn("[[CHON", json.dumps(chat, ensure_ascii=False))

    def test_flow_offers_its_own_list(self):
        self.on()
        self.call("/api/watch/run", {"prompt": self.FLOW})
        RUNS["r1"]["steps"] = [{"name": "Người chọn", "kind": "choose", "status": "ask", "node": "b", "output": "Gửi giá nào?",
                                "choices": [{"title": "Thép A", "note": "15.200"}, {"title": "Thép B", "note": ""}, {"title": "Thép C", "note": ""}]}]
        e = self.state()["event"]
        self.assertEqual((e["message"], len(e["choices"])), ("Gửi giá nào?", 3))
        self.assertEqual(self.call("/api/watch/choose", {"id": "flow-r1", "index": 3})[0], 409)
        d = self.call("/api/watch/choose", {"id": "flow-r1", "index": 2})[1]
        self.assertEqual((d["task"]["message"], ANSWERS[0]["choice"]), ("Đã chọn: Thép C", 2))

    # ---- câu lệnh đưa danh sách flow ----
    def test_watch_lists_every_flow_and_runs_the_chosen_one(self):
        ROUTES.append({"name": "Chọn flow", "to": "flow", "task": "Việc sáng nay"})
        self.assertEqual(self.state()["prompts"], ["Chọn flow"])
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]
        self.assertEqual((t["phase"], [c["title"] for c in t["choices"]]), ("choose", ["Tin sáng", "Báo giá", "Hỏng"]))
        self.assertEqual([c["note"] for c in t["choices"]], ["", "", "Có bước chưa chọn agent"])
        self.assertEqual((STARTED, KURU_CMDS), ([], []))                                       # chưa chọn thì chưa chạy gì
        for bad in (3, -1, "0", None):
            self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": bad})[0], 409)
        code, d = self.call("/api/watch/choose", {"id": t["id"], "index": 2})
        self.assertEqual((code, "chưa chọn agent" in d["error"]), (400, True))
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 1})[0], 200)
        self.assertEqual((STARTED[0]["name"], STARTED[0]["task"]), ("Báo giá", "Việc sáng nay"))
        d = self.call("/api/watch/status", {"id": t["id"]})[1]["task"]                         # app đồng hồ hỏi tiếp bằng mã cũ
        self.assertEqual((d["phase"], d["message"]), ("completed", "Đang chạy: Tính giá"))
        RUNS["r1"]["steps"] = [{"name": "Duyệt", "kind": "approve", "status": "ask", "node": "b", "output": ""}]
        self.assertEqual(self.call("/api/watch/status", {"id": t["id"]})[1]["task"]["phase"], "completed")
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 0})[0], 409)  # gửi lặp không thành "Duyệt"
        self.assertEqual((ANSWERS, len(STARTED)), ([], 1))
        self.assertEqual(self.state()["event"]["id"], "flow-r1")

    def test_leaving_the_list_runs_nothing(self):
        ROUTES.append({"name": "Chọn flow", "to": "flow", "task": ""})
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]
        self.assertEqual(self.call("/api/watch/cancel", {"id": t["id"]})[1]["task"]["phase"], "cancelled")
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 0})[0], 404)
        self.assertEqual(STARTED, [])
        with L.flow_db() as c:
            c.execute("DELETE FROM flows")
        self.assertEqual(self.call("/api/watch/run", {"prompt": "Chọn flow"})[0], 404)

    def test_pentakuru_tries_the_same_list(self):
        t = self.tool("penta_run", flow="*", task="Thử")["task"]
        self.assertEqual((t["phase"], len(t["choices"])), ("choose", 3))
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 0})[0], 404)  # đồng hồ không đụng việc của máy
        d = self.tool("penta_choose", id=t["id"], index=0)["task"]
        self.assertEqual((d["id"], d["phase"], STARTED[0]["task"]), ("flow-r1", "running", "Thử"))
        self.assertIsNone(self.state()["event"])

    # ---- kết quả ----
    def finish(self, rid="r1"):
        L.runs_tick(set())
        for _ in range(200):
            if "summary" in (L.run_get(rid) or {}):
                return
            time.sleep(0.02)
        self.fail("chưa tóm tắt")

    def done_run(self, output):
        self.on()
        self.call("/api/watch/run", {"prompt": self.FLOW})
        RUNS["r1"].update(status="done", steps=[{"name": "Tính giá", "kind": "agent", "status": "done", "node": "a", "output": output},
                                                {"name": "■ Kết thúc", "kind": "end", "status": "done", "node": "z", "output": "Kết thúc."}])

    def test_long_result_is_summarised_then_opened_on_the_pc(self):
        self.done_run("# Báo giá\n" + "Dòng chi tiết rất dài về đơn hàng xi măng và thép\n" * 9)
        self.assertIsNone(self.state()["event"])                                     # đang tóm tắt thì chưa báo
        self.finish()
        self.assertIn("Dòng chi tiết", SUMS[0]["task"])                              # tóm tắt từ bài của agent, không từ bước Kết thúc
        self.assertEqual(SUMS[0]["steps"][0]["agent"]["tools"], [])
        e = self.state()["event"]
        self.assertEqual([c["title"] for c in e["choices"]], ["1.900.000 đ", "Giao thứ Sáu", "Mở trên máy tính"])
        self.assertEqual(self.state()["event"]["id"], "done-r1")                     # chưa xem thì còn hiện
        self.assertEqual(self.call("/api/watch/choose", {"id": "done-r1", "index": 7})[0], 409)
        for _ in range(2):                                                           # gửi lặp chỉ mở một lần
            self.assertEqual(self.call("/api/watch/choose", {"id": "done-r1", "index": 2})[0], 200)
        t = self.call("/api/watch/status", {"id": "done-r1"})[1]["task"]
        self.assertEqual((t["phase"], t["message"], OPENED), ("completed", "Đã mở trên máy tính", ["r1"]))
        self.assertIsNone(self.state()["event"])
        self.assertEqual([r["id"] for r in NOTIFIED], ["r1"])

    def test_tapping_a_summary_line_only_closes_it(self):
        self.done_run("Hết hàng")
        self.finish()
        self.assertEqual(SUMS, [])                                                   # kết quả ngắn không tốn AI
        d = self.call("/api/watch/choose", {"id": "done-r1", "index": 0})[1]["task"]
        self.assertEqual((d["message"], OPENED, self.state()["event"]), ("Đã xem", [], None))

    def test_summary_falls_back_to_the_first_lines(self):
        self.done_run("Giá thép tăng 200 đồng một ký so với hôm qua ở kho Bình Tân và kho Củ Chi nữa\nHai\nBa\nBốn")
        old, AI_SUMMARY[0] = AI_SUMMARY[0], "không đúng dạng"
        self.addCleanup(AI_SUMMARY.__setitem__, 0, old)
        self.finish()
        c = self.state()["event"]["choices"]
        self.assertEqual((len(c), c[0]["title"]), (4, "Giá thép tăng 200 đồng"))
        self.assertTrue(c[0]["note"].startswith("một ký so"))

    def test_waiting_approval_comes_before_an_old_result(self):
        self.done_run("Hết hàng")
        self.finish()
        self.on("f2", "Tin")
        self.call("/api/watch/run", {"prompt": "Tin sáng"})
        RUNS["r2"]["steps"] = [{"name": "Duyệt", "kind": "approve", "status": "ask", "node": "b", "output": ""}]
        self.assertEqual(self.state()["event"]["id"], "flow-r2")

    def test_progress_is_saved_without_any_screen_open(self):
        run = self.call("/api/flow/start", {"flow": "f1", "task": "việc"}, "phone")[1]["id"]
        RUNS[run].update(status="done", steps=[{"name": "Tính giá", "status": "done", "output": "xong"}])
        L.runs_tick(set())
        self.assertEqual((L.run_get(run)["status"], L.run_get(run)["steps"][0]["output"]), ("done", "xong"))
        run = self.call("/api/flow/start", {"flow": "f1", "task": "việc"}, "phone")[1]["id"]
        RUNS.pop(run)                                                                # cầu nối khởi động lại, mất lần chạy
        L.runs_tick(set())
        self.assertEqual(L.run_get(run)["status"], "stopped")
        self.assertEqual((NOTIFIED, SUMS), ([], []))                                 # việc của điện thoại: điện thoại tự hiện

    def test_other_places_cannot_open_the_result(self):
        self.done_run("Hết hàng")
        self.finish()
        self.assertIn("Không còn", self.tool("penta_choose", id="done-zz", index=0))
        run = self.call("/api/flow/start", {"flow": "f1", "task": "việc riêng"}, "phone")[1]["id"]
        RUNS[run].update(status="done", steps=[])
        L.runs_tick(set())
        self.assertEqual(self.call("/api/watch/choose", {"id": "done-" + run, "index": 0})[0], 404)
        self.assertEqual(OPENED, [])

    # ---- việc ghi sẵn ----
    def tasks(self, fid, *tasks, **watch):
        with L.flow_db() as c:
            f = {**json.loads(c.execute("SELECT data FROM flows WHERE id=?", (fid,)).fetchone()["data"]), "tasks": list(tasks)}
            c.execute("UPDATE flows SET data=? WHERE id=?", (json.dumps(f), fid))

    def test_flow_then_task(self):
        ROUTES.append({"name": "Chọn flow", "to": "flow", "task": ""})
        self.tasks("f1", "Báo giá 20 bao xi măng Hà Tiên", "Báo giá thép")
        self.tasks("f2", "Tin giá thép")
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]
        self.assertEqual([c["note"] for c in t["choices"]], ["Tin giá thép", "2 việc ghi sẵn", "Có bước chưa chọn agent"])
        self.call("/api/watch/choose", {"id": t["id"], "index": 1})
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 1})[0], 409)   # gửi lặp không thành chọn việc
        d = self.call("/api/watch/status", {"id": t["id"]})[1]["task"]
        self.assertEqual((d["phase"], d["message"], d["choices"][0], STARTED),
                         ("choose", "Chọn việc", {"title": "Báo giá 20 bao xi măng", "note": "Hà Tiên"}, []))
        L.PICKS[t["id"]]["at"] = 0
        self.assertEqual(self.call("/api/watch/choose", {"id": t["id"], "index": 2})[0], 409)
        self.call("/api/watch/choose", {"id": t["id"], "index": 1})
        self.assertEqual((STARTED[0]["name"], STARTED[0]["task"]), ("Báo giá", "Báo giá thép"))
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]                     # đang chạy: thấy ngay, bấm vào không chạy thêm
        self.assertEqual(t["choices"][1]["note"], "Đang chạy: Báo giá")
        self.call("/api/watch/choose", {"id": t["id"], "index": 1})
        self.assertEqual(len(STARTED), 1)
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]
        self.call("/api/watch/choose", {"id": t["id"], "index": 0})                             # một việc: chạy luôn
        self.assertEqual(STARTED[1]["task"], "Tin giá thép")

    def test_flow_button_also_asks_which_task(self):
        self.tasks("f1", "Một", "Hai")
        self.call("/api/flow/watch", {"id": "f1", "on": True}, "phone")
        t = self.call("/api/watch/run", {"prompt": self.FLOW})[1]["task"]
        self.assertEqual((t["phase"], len(t["choices"]), STARTED), ("choose", 2, []))
        self.assertEqual(self.call("/api/watch/cancel", {"id": t["id"]})[1]["task"]["phase"], "cancelled")
        self.assertEqual(STARTED, [])

    def test_task_of_the_button_wins_over_saved_tasks(self):
        ROUTES.append({"name": "Chọn flow", "to": "flow", "task": "Việc của nút"})
        self.tasks("f1", "Một", "Hai")
        t = self.call("/api/watch/run", {"prompt": "Chọn flow"})[1]["task"]
        self.call("/api/watch/choose", {"id": t["id"], "index": 1})
        self.assertEqual(STARTED[0]["task"], "Việc của nút")

    def test_phone_edits_only_the_first_task(self):
        self.tasks("f1", "Một", "Hai")
        self.on("f1", "Một mới")
        self.assertEqual(L.flow_get("f1")["tasks"], ["Một mới", "Hai"])
        self.call("/api/flow/watch", {"id": "f1", "on": False}, "phone")
        self.assertEqual(L.flow_get("f1")["tasks"], ["Một mới", "Hai"])

    def test_progress_line(self):
        st = {"name": "Báo giá", "status": "running", "total": 5, "steps": [{"status": "done", "name": "A"}, {"status": "run", "name": "Soạn"}]}
        self.assertEqual(L.flow_task("x", st)["message"], "Bước 2/5: Soạn")
        self.assertEqual(L.flow_task("x", {**st, "total": 0})["message"], "Đang chạy: Soạn")   # flow có nhánh: không đoán số bước

    # ---- cổng MCP ----
    def rpc(self, method, params=None, **k):
        return self.call("/mcp", {"jsonrpc": "2.0", "id": 1, "method": method, "params": params or {}}, **{"local": True, **k})

    def tool(self, name, **a):
        r = self.rpc("tools/call", {"name": name, "arguments": a})[1]["result"]
        return r["content"][0]["text"] if r.get("isError") else r["structuredContent"]

    def test_disconnected_watch_gets_nothing_from_the_pc(self):
        READY[0] = False
        self.addCleanup(READY.__setitem__, 0, True)
        before = len(KURU_CMDS), len(RUNS)
        s = self.state()
        self.assertFalse(s["ready"])
        self.assertNotIn("event", s)
        self.assertEqual(L.watch_run("Báo giá")[0], 409)                             # kể cả câu giao cho flow hoặc PentaAI
        self.assertEqual((len(KURU_CMDS), len(RUNS)), before)

    def test_mcp_runs_a_flow_and_returns_choices(self):
        r = self.rpc("initialize", {"protocolVersion": "2025-06-18"})[1]["result"]
        self.assertEqual((r["protocolVersion"], r["serverInfo"]["name"]), ("2025-06-18", "penta-link"))
        names = [t["name"] for t in self.rpc("tools/list")[1]["result"]["tools"]]
        self.assertIn("penta_choose", names)
        self.assertEqual({f["name"]: bool(f["problem"]) for f in self.tool("penta_flows")["flows"]},
                         {"Báo giá": False, "Tin sáng": False, "Hỏng": True})
        t = self.tool("penta_run", flow="f1", task="Báo giá")["task"]
        self.assertEqual(t["phase"], "running")
        RUNS["r1"]["steps"] = [{"name": "Người chọn", "status": "ask", "node": "b", "output": "Chọn", "choices": [{"title": "A", "note": ""}, {"title": "B", "note": ""}]}]
        self.assertEqual(self.tool("penta_status", id=t["id"])["task"]["choices"][1]["title"], "B")
        self.assertIsNone(self.state()["event"])                                     # việc của PentaKuru không nhảy lên đồng hồ
        self.assertEqual(self.tool("penta_choose", id=t["id"], index=1)["task"]["phase"], "running")
        self.assertIn("Không còn flow", self.tool("penta_run", flow="zz"))
        self.assertIn("Không còn", self.tool("penta_status", id="ai-zz"))

    def test_mcp_is_closed_to_the_watch_and_web_pages(self):
        self.assertEqual(self.rpc("tools/list", local=False, token="watch")[0], 403)
        self.assertEqual(self.rpc("tools/list", local=False, token="")[0], 403)
        q = urllib.request.Request(self.url + "/mcp", b"{}", {"X-PentaOS": "1", "Origin": "https://la.example"})
        with self.assertRaises(urllib.error.HTTPError) as e:
            urllib.request.urlopen(q)
        self.assertEqual(e.exception.code, 403)
        self.assertEqual(self.rpc("la")[1]["error"]["code"], -32601)
        self.assertEqual(self.rpc("tools/call", {"name": "rm"})[1]["error"]["code"], -32602)


if __name__ == "__main__":
    unittest.main(verbosity=1, warnings="ignore")
