#!/usr/bin/env python3
"""Thử ghi chú của cầu nối PentaAI trong thư mục tạm. Chạy: python3 ~/pentaos-shell/tests/test_notes_bridge.py"""
import ast
import json
import os
import re
import tempfile
import time
import unittest

SRC = open(os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin", "pentaai-bridge"), encoding="utf-8").read()
part = SRC[SRC.index("NOTE_SKIP ="):SRC.index("# ---------- ứng dụng ----------")]
B = {"os": os, "re": re, "json": json, "time": time}
exec(compile(ast.parse(part), "ghi-chu", "exec"), B)


class Notes(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        B["NOTES"] = os.path.join(self.dir.name, "notes")

    def test_subfolders_and_any_file_name(self):
        r = B["save_note"]({"folder": "Dự án/ERP", "body": "# Kế hoạch"})
        self.assertEqual(r["folder"], "Dự án/ERP")
        for f in ("Chung/Họp.md", "Office/x.md", "Chung/a_files/y.md", "Chung/.z.md"):
            p = os.path.join(B["NOTES"], f)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "w").write("nội dung")
        self.assertEqual({(n["folder"], n["title"]) for n in B["list_notes"]()}, {("Dự án/ERP", "Kế hoạch"), ("Chung", "nội dung")})
        B["delete_note"](r)
        self.assertEqual(len(B["list_notes"]()), 1)

    def test_cannot_leave_the_notes_folder(self):
        for folder, nid in (("../../x", "a"), ("/etc", "../../a"), ("..", ".."), ("a/../../b", "c")):
            p = os.path.realpath(B["_note_path"](folder, nid))
            self.assertTrue(p.startswith(os.path.realpath(B["NOTES"]) + os.sep), p)

    def test_edit_elsewhere_is_kept(self):
        a = B["save_note"]({"body": "gốc"})
        same = B["save_note"]({**a, "body": "gốc 2"})
        self.assertFalse(same["kept"])
        with open(B["_note_path"](a["folder"], a["id"]), "w") as f:
            f.write("PentaKuru sửa")
        os.utime(f.name, ns=(1, int(same["rev"]) + 5))
        self.assertTrue(B["save_note"]({**same, "body": "PentaAI sửa"})["kept"])
        self.assertEqual({n["body"] for n in B["list_notes"]()}, {"PentaKuru sửa", "PentaAI sửa"})

    def test_blank_note_has_a_name(self):
        B["save_note"]({"body": ""})
        self.assertEqual(B["list_notes"]()[0]["title"], "Ghi chú mới")


if __name__ == "__main__":
    unittest.main()
