#!/usr/bin/env python3
"""Thử bin/aiflow.py: AI giả, kho git tạm. Không gọi AI thật, không đụng dữ liệu thật.
Chạy: python3 ~/pentaos-shell/tests/test_aiflow.py"""
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin"))
import aiflow as A  # noqa: E402

A.ECHO = 0
CONF = A.settings({"on": True, "name": "Khoa"})


def quiz(n, start=0):
    return "```json\n" + json.dumps([{"hoi": f"Câu {start + i}?", "chon": ["đúng", "sai", "khác"], "dung": 0, "giai": "vì thế"}
                                     for i in range(n)], ensure_ascii=False) + "\n```"


class Flow(unittest.TestCase):
    def setUp(self):
        self.asked, self.replies, self.saved, self.stopped, self.opened, self.followed = [], [], [], [], [], []
        self.models = []
        self.gate = threading.Event()
        self.gate.set()
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.f = A.AiFlow(self.ai, self.stopped.append, self.save, self.flows, self.follow, self.opened.append, self.dir.name)

    def ai(self, prompt, session, started, model):
        self.models.append(model)
        self.asked.append((prompt, session))
        started(f"c{len(self.asked)}")
        self.gate.wait(5)
        return (self.replies.pop(0) if self.replies else ""), "phien"

    def save(self, chat, shown, reply, session):
        self.saved.append((chat, shown, reply))
        return "chat1"

    def flows(self):
        return 200, {"task": {"id": "pick-1", "phase": "choose", "message": "Chọn flow", "choices": [{"title": "Báo giá", "note": ""}]}}

    def follow(self, action, tid, index):
        self.followed.append((action, tid, index))
        return 200, {"task": {"id": tid, "phase": "completed", "message": "Đang chạy: Báo giá", "choices": []}}

    def open_menu(self):
        t = self.f.menu(CONF)[1]["task"]
        return t["id"], t

    def settle(self, tid):
        for _ in range(300):
            code, d = self.f.call("status", tid)
            if code != 200 or d["task"]["phase"] != "running":
                return d.get("task", d)
            time.sleep(.01)
        self.fail("đứng mãi ở running")

    def pick(self, tid, title):
        i = [c["title"] for c in self.f.call("status", tid)[1]["task"]["choices"]].index(title)
        self.assertEqual(self.f.call("choose", tid, i)[0], 200)
        return self.settle(tid)

    def test_settings(self):
        self.assertIsNone(A.settings(None))                       # PentaKuru bản cũ
        self.assertIsNone(A.settings({"on": False}))
        self.assertEqual([A.settings({"on": True, "model": m})["model"] for m in ("opus", "la", None)], ["opus", "sonnet", "sonnet"])
        c = A.settings({"on": True, "you": "Chị", "asks": ["", " Nghĩ giúp chị "]})
        self.assertEqual((c["ask"], c["items"][1], c["items"][3]), ("Hôm nay chị muốn làm gì?", ("idea", "Nghĩ giúp chị"), ("talk", "Tâm sự với em")))

    def test_menu_then_flow_list_goes_to_pentaflow(self):
        tid, t = self.open_menu()
        self.assertEqual((t["message"], len(t["choices"]), self.asked), ("PentaAI", 5, []))   # mở menu không tốn lượt AI
        t = self.pick(tid, CONF["items"][0][1])
        self.assertEqual((t["id"], t["message"], self.followed), (tid, "Chọn flow", []))      # hỏi lại vẫn đúng danh sách
        t = self.f.call("choose", tid, 0)[1]["task"]
        self.assertEqual((t["id"], t["phase"], self.followed), (tid, "completed", [("choose", "pick-1", 0)]))

    def test_idea_digs_then_writes_it_down(self):
        self.replies = ["**Mảng** nào?\n[[CHON:App|Nhà|Việc]]", "Cho ai?\n[[CHON:Anh|Khách]]", "Vì sao?\n[[CHON:Nhanh|Rẻ]]",
                        "Tóm tắt ngắn.\n---\n# Bản đầy đủ"]
        tid, _ = self.open_menu()
        t = self.pick(tid, CONF["items"][1][1])
        self.assertEqual((t["say"], [c["title"] for c in t["choices"]]), ("Mảng nào?", ["App", "Nhà", "Việc", A.STOP]))
        self.assertNotIn(A.DONE_IDEA, [c["title"] for c in self.pick(tid, "App")["choices"]])
        self.pick(tid, "Anh")
        t = self.pick(tid, A.DONE_IDEA)
        self.assertEqual((t["message"], t["say"]), ("Ý tưởng của anh", "Tóm tắt ngắn."))
        self.assertIn("# Bản đầy đủ", self.saved[-1][2])
        self.assertEqual((self.saved[1][0], self.asked[1]), ("chat1", ("Tôi chọn: App", "phien")))
        self.assertEqual(self.pick(tid, A.STOP)["message"], "Đã lưu trong PentaAI")

    def test_talk_is_never_saved_and_survives_a_reply_without_choices(self):
        self.replies = ["Em nghe đây."]
        tid, _ = self.open_menu()
        t = self.pick(tid, CONF["items"][3][1])
        self.assertEqual((t["say"], t["choices"][-1]["title"], len(t["choices"]), self.saved), ("Em nghe đây.", A.STOP, 3, []))

    def test_chosen_model_is_used_everywhere(self):
        conf = A.settings({"on": True, "model": "haiku"})
        for i, reply in ((1, "a [[CHON:x|y]]"), (3, "a [[CHON:x|y]]"), (4, quiz(5))):
            self.replies = [reply]
            tid = self.f.menu(conf)[1]["task"]["id"]
            self.f.call("choose", tid, i)
            self.settle(tid)
        self.assertEqual(set(self.models), {"haiku"})

    def test_ai_error_is_reported(self):
        self.replies = ["Lỗi Claude Code: hết hạn"]
        tid, _ = self.open_menu()
        self.assertEqual(self.pick(tid, CONF["items"][3][1])["phase"], "error")
        tid, _ = self.open_menu()                                 # AI trả lời sai dạng thì cũng không treo
        self.replies = ["không phải JSON"]
        self.assertEqual(self.pick(tid, CONF["items"][4][1])["phase"], "error")

    def test_quiz_never_ends_until_stop(self):
        self.replies = [quiz(5), quiz(5, 5), quiz(5, 10)]
        tid, _ = self.open_menu()
        t = self.pick(tid, CONF["items"][4][1])
        for i in range(1, 9):
            self.assertEqual((t["phase"], t["message"].split(" ·")[0], t["choices"][-1]["title"]), ("choose", f"Câu {i}", A.STOP))
            t = self.pick(tid, "đúng" if i % 2 else "sai")
            self.assertTrue(t["say"].startswith("Đúng rồi!" if i % 2 else "Chưa đúng, là đúng."), t["say"])
        self.assertEqual(self.pick(tid, A.STOP)["message"], "Anh đúng 4/8 câu")

    def test_bad_questions_are_dropped(self):
        bad = [{"hoi": "a", "chon": ["x", "x"], "dung": 0}, {"hoi": "b", "chon": ["x", "y"], "dung": 2}, {"hoi": "", "chon": ["x", "y"], "dung": 0},
               {"hoi": "c", "chon": ["x", "y"], "dung": True}, 3, {"hoi": "tốt", "chon": ["x", "y"], "dung": 1, "giai": ""}]
        got = A.read_quiz(json.dumps(bad))
        self.assertEqual([(q["hoi"], q["dung"]) for q in got], [("tốt", "y")])
        self.assertEqual(A.read_quiz("không có"), [])

    def test_cancel_and_new_menu_stop_the_old_thinking(self):
        self.gate.clear()
        self.replies = ["muộn [[CHON:a|b]]", "muộn [[CHON:a|b]]"]
        tid, _ = self.open_menu()
        self.f.call("choose", tid, 3)
        time.sleep(.05)
        self.assertEqual(self.f.call("cancel", tid)[1]["task"]["phase"], "cancelled")
        new, _ = self.open_menu()
        self.gate.set()
        time.sleep(.1)
        self.assertEqual((self.stopped, self.f.call("status", tid)[0], self.f.call("status", new)[1]["task"]["phase"]), (["c1"], 404, "choose"))
        self.assertEqual(self.f.call("choose", new, 9)[0], 409)

    def test_worktrees_are_listed_and_left_alone(self):
        run = lambda *a, cwd=self.dir.name: subprocess.run(["git", "-c", "user.name=a", "-c", "user.email=a@a", *a], cwd=cwd, check=True, capture_output=True)
        repo = os.path.join(self.dir.name, "Dự án", "kho")
        os.makedirs(repo)
        run("init", "-b", "main", cwd=repo)
        run("commit", "--allow-empty", "-m", "a", cwd=repo)
        tid, _ = self.open_menu()
        self.assertIn("không còn worktree", self.pick(tid, CONF["items"][2][1])["message"])
        for name in ("mot", "hai", "ba"):
            run("worktree", "add", "-b", name, os.path.join(self.dir.name, name), cwd=repo)
        open(os.path.join(self.dir.name, "hai", "moi.txt"), "w").close()
        os.rename(os.path.join(self.dir.name, "ba"), os.path.join(self.dir.name, ".ba-doi-cho"))
        tid, _ = self.open_menu()
        t = self.pick(tid, CONF["items"][2][1])
        self.assertEqual({c["title"]: c["note"].split(" · ")[0] for c in t["choices"][:-1]},
                         {"mot": "sạch", "hai": "1 tệp chưa lưu", "ba": "thư mục đã mất, còn sót bản ghi"})
        self.assertEqual(self.pick(tid, "mot")["message"], "Đã mở trên máy tính")
        time.sleep(.05)
        self.assertEqual(self.opened, [os.path.join(self.dir.name, "mot")])
        self.assertTrue(os.path.exists(os.path.join(self.dir.name, "hai", "moi.txt")))


if __name__ == "__main__":
    unittest.main()
