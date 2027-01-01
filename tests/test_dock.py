#!/usr/bin/env python3
"""Thử dock dưới và phần đặt dock PentaKuru ban đầu, trong thư mục nhà tạm. Chạy: python3 ~/pentaos-shell/tests/test_dock.py"""
import json
import os
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET

BIN = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "bin")
CU = r'''{
    "preferences": "(applied_installation:\"\",dock_icons:%s,note:\"\",on_top:true,glow:1.0,size:%s,ai:(provider:OpenAi,api_key:\"%s\",base_url:\"x\",model:\"y\",z:1),integrations:(music:false,clip:false,music_mcp_key:\"khoa nhạc\"))",
}'''
MAC_DINH = "[Note,Search,Ai,Translate]"


class Dock(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.home = d.name
        self.ron = os.path.join(d.name, ".local/share/penteye/app.ron")

    def chay(self, text=None):
        if text is not None:
            os.makedirs(os.path.dirname(self.ron), exist_ok=True)
            open(self.ron, "w").write(text)
        subprocess.run([os.path.join(BIN, "pentakuru-cli-default")], env={**os.environ, "HOME": self.home}, check=True, stdout=subprocess.DEVNULL)
        return open(self.ron).read()

    def test_may_moi(self):
        self.assertIn('"preferences": "(dock_icons:[Video,Music],glow:1.6,size:0.55,integrations:(music:true,clip:true))"', self.chay())

    def test_dock_mac_dinh_doi_mot_lan(self):
        s = self.chay(CU % (MAC_DINH, "1.0", ""))
        for x in ("dock_icons:[Video,Music]", "size:0.55", "glow:1.6", "pentaos-cli", "integrations:(music:true,clip:true,", "khoa nhạc"):
            self.assertIn(x, s)
        # người dùng tự chọn lại đúng kiểu mặc định: giữ
        self.assertIn(MAC_DINH, self.chay(CU % (MAC_DINH, "1.0", "")))

    def test_dock_nguoi_dung_da_sua_thi_giu(self):
        cu = CU % ("[Note,Ai]", "1.0", "khoa")
        self.assertEqual(self.chay(cu), cu)

    def test_khong_dung_toi_khoa_ai(self):
        self.assertIn(r'api_key:\"khoa\"', self.chay(CU % (MAC_DINH, "0.8", "khoa")))

    def test_may_moi_du_5_app(self):
        a = os.path.join(self.home, "s/applications")
        os.makedirs(a)
        for n in ("org.kde.dolphin", "org.kde.konsole", "firefox", "systemsettings", "penta-store", "craft-store"):
            open(f"{a}/{n}.desktop", "w").write("[Desktop Entry]\nName=x\n")
        r = subprocess.run([os.path.join(BIN, "pentaos-top-apps"), "25"], env={**os.environ, "HOME": self.home, "XDG_DATA_DIRS": self.home + "/s"}, capture_output=True, text=True)
        self.assertGreaterEqual(len(json.loads(r.stdout)), 5)

    def test_dock_mac_dinh_co_o_tu_chon(self):
        # máy cài từ trước không ghi mode trong cấu hình: mặc định phải là both mới có các trang ô 1-20
        x = ET.parse(os.path.join(BIN, "../plasmoid/org.pentaos.dock/contents/config/main.xml"))
        mode = next(e for e in x.iter() if e.get("name") == "mode")
        self.assertEqual(next(iter(mode)).text, "both")


if __name__ == "__main__":
    unittest.main()
