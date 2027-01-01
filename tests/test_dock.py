#!/usr/bin/env python3
"""Thử danh sách app của dock dưới, trong thư mục nhà tạm. Chạy: python3 ~/pentaos-shell/tests/test_dock.py"""
import json
import os
import subprocess
import tempfile
import unittest

BIN = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin")

class Dock(unittest.TestCase):
    def test_may_moi_du_5_app(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        home = d.name
        a = os.path.join(home, "s/applications")
        os.makedirs(a)
        for n in ("org.kde.dolphin", "org.kde.konsole", "firefox", "systemsettings", "penta-store", "craft-store"):
            open(f"{a}/{n}.desktop", "w").write("[Desktop Entry]\nName=x\n")
        r = subprocess.run([os.path.join(BIN, "pentaos-top-apps"), "25"], env={**os.environ, "HOME": home, "XDG_DATA_DIRS": home + "/s"}, capture_output=True, text=True)
        self.assertGreaterEqual(len(json.loads(r.stdout)), 5)


if __name__ == "__main__":
    unittest.main()
