#!/usr/bin/env python3
"""Thử bước "Người chọn" của bộ chạy flow trong cầu nối PentaAI, agent giả. Chạy: python3 ~/pentaos-shell/tests/test_flow_choose.py"""
import importlib.machinery
import importlib.util
import os
import sys
import time
import unittest

sys.dont_write_bytecode = True
BIN = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin")
sys.path.insert(0, BIN)
P = os.path.join(BIN, "pentaai-bridge")
loader = importlib.machinery.SourceFileLoader("bridge", P)
B = importlib.util.module_from_spec(importlib.util.spec_from_loader("bridge", loader))
loader.exec_module(B)
B.shutil.which = lambda *a, **k: None            # không bật thông báo thật
SEEN = []
TAG = "Có 2 giá.\n[[CHON:Gửi giá nào?|Thép A :: 15.200|Thép B]]"


def fake(agent, prompt, job=None):
    SEEN.append((agent["name"], prompt))
    return TAG if agent["name"] == "Tìm giá" else "Đã làm: " + agent["name"]


B.run_agent = fake


def ag(i, parent, name, label=""):
    return {"id": i, "parent": parent, "kind": "agent", "agent": {"name": name}, "job": "", "label": label}


class Choose(unittest.TestCase):
    def setUp(self):
        SEEN.clear()

    def until(self, fid, what):
        for _ in range(200):
            st = B.flow_public(fid)
            if what(st):
                return st
            time.sleep(0.02)
        self.fail(str(B.flow_public(fid)))

    def ask(self, fid):
        return self.until(fid, lambda st: st["steps"] and st["steps"][-1]["status"] == "ask")["steps"][-1]

    def test_list_from_the_agent(self):
        fid = B.flow_start({"name": "Giá", "task": "Báo giá", "steps": [
            ag("a", "", "Tìm giá"), {"id": "b", "parent": "a", "kind": "choose"}, ag("c", "b", "Soạn thư")]})
        s = self.ask(fid)
        self.assertEqual((s["output"], s["choices"]), ("Gửi giá nào?", [{"title": "Thép A", "note": "15.200"}, {"title": "Thép B", "note": ""}]))
        self.assertIn("[[CHON:", SEEN[0][1])                       # agent được dặn cách đưa danh sách
        self.assertNotIn("[[CHON", B.flow_public(fid)["steps"][0]["output"])
        for bad in (None, 2, -1, True, "0"):
            self.assertFalse(B.flow_answer(fid, "b", True, choice=bad))
        self.assertTrue(B.flow_answer(fid, "b", None, choice=0))
        self.assertFalse(B.flow_answer(fid, "b", None, choice=1))
        st = self.until(fid, lambda st: st["status"] == "done")
        self.assertEqual(st["steps"][1]["output"], "Đã chọn: Thép A")
        self.assertIn("Người dùng đã chọn: Thép A (15.200)", SEEN[1][1])
        self.assertNotIn("[[CHON", SEEN[1][1])

    def test_branches_are_the_choices(self):
        fid = B.flow_start({"task": "x", "steps": [{"id": "b", "parent": "", "kind": "choose", "job": "Làm gì?"},
                                                     ag("c", "b", "Kho", "Kiểm kho"), ag("d", "b", "Thư", "Soạn thư")]})
        s = self.ask(fid)
        self.assertEqual((s["output"], [c["title"] for c in s["choices"]]), ("Làm gì?", ["Kiểm kho", "Soạn thư"]))
        B.flow_answer(fid, "b", None, choice=1)
        self.until(fid, lambda st: st["status"] == "done")
        self.assertEqual([n for n, _ in SEEN], ["Thư"])

    def test_no_list_is_an_error_not_a_hang(self):
        fid = B.flow_start({"task": "x", "steps": [ag("a", "", "Khác"), {"id": "b", "parent": "a", "kind": "choose"}]})
        self.assertEqual(self.until(fid, lambda st: st["status"] == "done")["steps"][-1]["status"], "error")

    def test_approve_still_works_and_stop_while_choosing(self):
        fid = B.flow_start({"task": "x", "steps": [ag("a", "", "Viết"), {"id": "b", "parent": "a", "kind": "approve"}, ag("c", "b", "Gửi")]})
        self.ask(fid)
        self.assertTrue(B.flow_answer(fid, "b", True))
        self.until(fid, lambda st: st["status"] == "done")
        self.assertEqual(SEEN[-1][0], "Gửi")
        fid = B.flow_start({"task": "x", "steps": [ag("a", "", "Tìm giá"), {"id": "b", "parent": "a", "kind": "choose"}]})
        self.ask(fid)
        B.flow_stop(fid)
        self.until(fid, lambda st: st["status"] == "stopped")

    def test_ai_designer_may_use_the_step(self):
        d = B._design_clean({"steps": [{"id": "n1", "agent": "a1"}, {"id": "n2", "parent": "n1", "kind": "choose", "job": "Chọn"}],
                             "agents": [{"key": "a1", "name": "A"}]}, [], {}, "")
        self.assertEqual(d["steps"][1]["kind"], "choose")


if __name__ == "__main__":
    unittest.main(warnings="ignore")
